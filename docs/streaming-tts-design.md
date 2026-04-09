# 流式 TTS 设计文档

## 当前问题

LLM 完整输出后才触发一次 `say` 调用，长回答必须等待全文生成完才开口，体验割裂。

---

## 目标

LLM 流式输出过程中，**按句子粒度**逐句朗读，"边生成边说话"，减少首字开口延迟。

---

## 核心挑战

### 1. 分句逻辑

需要从流式 delta 中识别"句子已结束"的时机。

**中英文句子结束标记：**

| 语言 | 标记 |
|------|------|
| 中文 | `。` `！` `？` `…` |
| 英文 | `. ` `! ` `? `（必须跟空格或行尾，避免误判数字小数点/缩写） |
| 通用 | `\n`（换行也可视为句子结束） |

**难点（可接受误判）：**
- `Mr.` / `Dr.` 等缩写后接空格 → 会被误切，但朗读效果可接受
- `3.14` 等数字小数点 → 英文中大多数情况数字后接数字，可用 lookahead 排除
- `...` 省略号 → 统一折叠为一个停顿

### 2. 队列化朗读

`say` 是系统进程，不支持内部排队。当前实现每次调用 `speak()` 会先 `stop()` 再启动新进程。必须引入**句子队列**，上一句读完自动读下一句。

### 3. 流结束时的残余文本

流结束时缓冲区中可能还有未以标点结尾的文本（如 `"感谢使用"` 没有句号），需要 **flush** 强制朗读。

---

## 设计方案

### VoiceSynthesisService 新增接口

```swift
// 流式追加文本（来自 streamingDelta 事件）
func appendStreamingText(_ delta: String)

// 流结束时强制朗读剩余缓冲
func flushStreamingText()

// 原有接口保持不变（用于非流式场景，一次性朗读完整文本）
func speak(_ text: String, rate: Float)
func stop()
```

### 内部结构

```
┌─────────────────────────────────────────────────────┐
│ VoiceSynthesisService                               │
│                                                     │
│  streamingBuffer: String   ← delta 追加到这里        │
│  speechQueue: [String]     ← 完整句子排在这里         │
│  currentProcess: Process?  ← 当前朗读进程            │
│                                                     │
│  appendStreamingText(delta):                        │
│    buffer += delta                                  │
│    sentences = extractCompleteSentences(buffer)     │
│    enqueue(sentences)                               │
│    buffer = remainder                               │
│                                                     │
│  flushStreamingText():                              │
│    if buffer.isNotEmpty → enqueue(buffer); buffer=""│
│                                                     │
│  Process termination handler:                       │
│    if queue.isEmpty → isSpeaking = false            │
│    else → startNext()                               │
└─────────────────────────────────────────────────────┘
```

### 分句算法（伪代码）

```swift
func extractCompleteSentences(_ text: String) -> (sentences: [String], remainder: String) {
    // 匹配：中文句末标点，或英文句末标点后跟空白/行尾
    let pattern = /[。！？…]|[.!?](?=\s|$)/
    // 从左到右找到最后一个匹配位置
    // 切分为 sentences（含标点）+ remainder（剩余）
}
```

---

## 调用时机（AgentSessionModel）

```
streamingDelta 事件  →  voiceSynthesis.appendStreamingText(delta)
completed 事件       →  voiceSynthesis.flushStreamingText()
startSession()       →  voiceSynthesis.stop()（清空队列）
```

> 注意：`completed` 时已有完整文本，`flushStreamingText()` 只是确保尾句不丢失。
> 不需要再调用 `speak(fullText)` — 流式路径完全接管。

---

## 不需要改动的地方

- `speak(_ text:)` 保留，用于 Settings 的 Test Voice 预览（非流式场景）
- `stop()` 保留，`startSession()` 时清空一切
- 朗读速率 `voiceSpeakRate` 逻辑不变，队列内每句都沿用同一速率

---

## 风险与取舍

| 风险 | 说明 | 决策 |
|------|------|------|
| 英文缩写误切 | `Mr. Smith` 变成两句 | 接受，不影响理解 |
| 数字小数点误切 | `3.14 米` 极少出现在口语回答中 | 接受 |
| 队列积压 | 模型极快时队列过长，说完了模型已回答多轮 | `stop()` 在新 session 时清空即可 |
| `say` 进程延迟 | 进程启动有 ~50ms 开销 | 可接受，句子间自然停顿 |
