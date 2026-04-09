# Session Resume Design

## 问题

当前策略：每次展开 overlay = 强制清空所有上下文（`startSession()`）。

极端情况暴露了这个策略的缺陷：

- 用户关闭 overlay，5 秒后又打开 → LLM 完全不记得刚才的对话
- 用户刚完成一个任务，想追问一句 → 必须重新解释背景

但另一极端同样有问题：

- 2 小时前的对话上下文塞进 LLM → 不相关、浪费 token、可能干扰
- 大量 archivedTurns 无限积累 → 上下文窗口爆炸

---

## 设计目标

| 目标                | 说明                                                  |
| ------------------- | ----------------------------------------------------- |
| 短时间重开无缝续接  | 阈值内再次打开，体验上"从未关闭过"                    |
| 超时自动清场        | 久了之后打开，干净开始，不带历史包袱                  |
| 用户可控            | 记忆时长在 Settings 中可调，默认 7 分钟               |
| 不感知 session 边界 | LLM 只看到 conversationContext，不知道有 session 概念 |

---

## 三级策略

以 `sessionMemoryMinutes`（用户可在 Settings 中设置，默认 **7 分钟**）作为最外层边界，内层固定一个"刚刚关闭"阈值（2 分钟），三档行为如下：

```
展开时距上次关闭的时间
        │
        ├── < 2 分钟（固定）──────────────────────► 完全续接
        │                                            conversationContext + archivedTurns 原封不动
        │                                            仅重置运行时状态
        │
        ├── 2 分钟 ~ sessionMemoryMinutes（7 分钟）► 部分续接
        │                                            截取最近 N 轮（默认 3）重组上下文
        │                                            archivedTurns 同步截取（UI 对齐）
        │                                            重置运行时状态
        │
        └── > sessionMemoryMinutes，或首次打开 ───► 完全清场
                                                     等同于当前 startSession() 行为
```

**各档直觉：**

- **< 2 min** — 手滑关了或切了一下 app，不应该丢失任何上下文
- **2~7 min** — 走开一会儿，带着近几轮的"刚才在聊什么"回来，但不带太多噪音
- **> 7 min** — 全新任务，干净开始

`sessionMemoryMinutes` 在 Settings Sessions 节中暴露，用 Slider 或 Stepper 控制，范围建议 1~60 分钟。

---

## 什么始终重置（无论哪个级别）

无论是否续接对话，每次展开都应重置运行时状态：

- `runState` → `.idle`
- `runStateDetail` → `"Idle"`
- `isLoading` → `false`
- `streamingResponsePreview` → `nil`
- `pendingApproval` → `nil`
- `errorMessage` → `nil`
- `voiceSynthesis.stop()` → 清空语音队列

这些是"应用状态"，不是"对话历史"，必须干净。

---

## 上下文截取规则

部分续接时，`conversationContext` 是完整的 message 序列（system / user / assistant / tool）。  
不能简单按消息数量截断，需要按"turn 完整性"截断：

1. 从 `archivedTurns` 取最近 N 个已完成 turn
2. 将这 N 个 turn 对应的 message 重新组装成 `conversationContext`
3. 保证每个 turn 的 user → (tool calls) → assistant 链完整，不截断半途

这样 LLM 拿到的永远是语义完整的历史片段。

---

## 实现位置

### AgentSessionModel

```swift
// 新增属性
private var lastCollapsedAt: Date? = nil
private static let fullResumeThreshold: TimeInterval = 2 * 60   // 固定 2 分钟

// 现有 startSession() 改造为三档
func resumeOrStartSession(memoryMinutes: Int) {
    // 始终重置运行时状态
    runState = .idle
    runStateDetail = "Idle"
    isLoading = false
    streamingResponsePreview = nil
    pendingApproval = nil
    errorMessage = nil
    voiceSynthesis.stop()

    guard let lastCollapsed = lastCollapsedAt else {
        fullReset(); return   // 首次打开
    }

    let elapsed = Date.now.timeIntervalSince(lastCollapsed)
    let memoryThreshold = TimeInterval(memoryMinutes) * 60

    if elapsed < Self.fullResumeThreshold {
        // 档一：完全续接，不动 conversationContext / archivedTurns
        return
    } else if elapsed < memoryThreshold {
        // 档二：部分续接，截取最近 N 轮
        trimContext(keepTurns: resumeContextTurns)
    } else {
        // 档三：完全清场
        fullReset()
    }
}

// 折叠时记录时间（由 NotchController 调用）
func onCollapse() {
    lastCollapsedAt = .now
}
```

### NotchController

```swift
// 展开时
func expandAndFocus() {
    if presentationState != .expanded {
        sessionModel.resumeOrStartSession()   // 替换原来的 startSession()
    }
    // ... 其余展开逻辑
}

// 折叠时
func collapse() {
    sessionModel.onCollapse()
    // ... 其余折叠逻辑
}
```

---

## UI 表现

**方案 A（推荐）：无感知续接**  
短时间内续接时不显示任何提示，用户感受不到 session 边界。和 Siri 在同一 app 会话内的行为一致。

**方案 B：轻量时间戳**  
在 archivedTurns 之间插入一个时间分隔线（"resumed · 3 min ago"），让用户知道"这里有个间隔"，同时历史可见。适合重度使用者。

暂时先用方案 A，复杂度低，体验更流畅。

---

## 边界情况

| 场景                                      | 处理                                             |
| ----------------------------------------- | ------------------------------------------------ |
| app 重启后首次打开                        | `lastCollapsedAt = nil`，走完全清场              |
| 续接时有 `currentTurn` 未完成（异常退出） | 续接时丢弃 `currentTurn`，只保留 `archivedTurns` |
| 用户手动要求"清除记录"                    | 提供 Settings 按钮显式调用 `fullReset()`         |
| context 截取后为空                        | 等同于完全清场                                   |

---

## 配置参数

| 参数                   | 默认值     | 可配置             | 说明                             |
| ---------------------- | ---------- | ------------------ | -------------------------------- |
| `fullResumeThreshold`  | 2 分钟     | 否（固定）         | 短于此时间完全续接，不做任何裁剪 |
| `sessionMemoryMinutes` | **7 分钟** | **是（Settings）** | 短于此时间部分续接；超过则清场   |
| `resumeContextTurns`   | 3          | 否（固定）         | 部分续接时保留的最近 turn 数     |

Settings 中 Sessions 节新增一个控件：

```
记忆时长   [  7 ] 分钟   （1 ~ 60）
```

---

## 与当前架构的兼容性

- **不影响 LLM 感知**：LLM 只看到 `conversationContext`，不知道有 session 概念
- **不影响 archivedTurns 显示**：UI 保持连续，截取后老 turn 在界面上消失，新 session 干净
- **不影响 streaming / TTS**：这些是运行时状态，始终重置
