# moss 语音交互设计（macOS，优先无第三方）

## 1. 背景与目标

你希望 moss 像 Siri 一样支持完整语音链路：

1. 语音唤醒（例如“hi moss” / “moss”）
2. 唤醒后直接语音对话（用户说话即发给 moss）
3. moss 语音播报回复

本设计目标是：**优先使用 Apple 原生能力，不引入第三方**，并给出可落地的工程方案与分阶段实施路径。

---

## 2. 关键结论（先说结论）

### 2.1 macOS 是否有提供接口

有，但能力是分层的：

1. **语音识别（STT）**：`Speech.framework`（`SFSpeechRecognizer` + `SFSpeechAudioBufferRecognitionRequest`）
2. **语音播报（TTS）**：`AVFAudio`（`AVSpeechSynthesizer` + `AVSpeechUtterance`）
3. **简单命令词识别**：`AppKit`（`NSSpeechRecognizer`，可配置 `commands`）
4. **流式声音分类**：`SoundAnalysis`（`SNAudioStreamAnalyzer` + `SNClassifySoundRequest`，可接 Core ML）

但没有“给第三方应用直接开放的 Siri 级系统唤醒词 API（像 `Hey Siri` 那样由系统统一托管）”。  
因此自定义“hi moss”需要应用自己实现唤醒词检测链路。

### 2.2 同类产品通常如何做

业界普遍是三段式：

1. **本地唤醒词检测（Always-listening / KWS）**
2. **ASR（语音转文本）**
3. **NLU/LLM + TTS**

差异主要在第 1 段（唤醒词）是系统级还是应用级、是自研模型还是第三方引擎。

---

## 3. 能力边界与实现选项（无第三方优先）

### 3.1 选项对比

| 方案 | 唤醒实现 | 第三方 | 准确率/误唤醒 | 功耗 | 工程复杂度 | 结论 |
|---|---|---|---|---|---|---|
| A | `SFSpeechRecognizer` 持续识别 + 关键词匹配 | 否 | 中（受环境/口音影响） | 中-高 | 中 | **最快可上线** |
| B | `NSSpeechRecognizer` 命令词（`commands`） | 否 | 中-低（能力较老、控制粒度有限） | 低-中 | 低 | 适合 PoC，不建议最终方案 |
| C | `SoundAnalysis + CoreML` 自定义 KWS 模型 | 否 | 中-高（取决于数据和训练） | 低-中 | 高 | **无三方下的长期最优** |
| D | 专业 wake-word 引擎（Picovoice/Sensory 等） | 是 | 高 | 低 | 中 | 精度最好，但不符合当前“尽量不三方” |

### 3.2 推荐策略（按你偏好）

1. **P0/P1：先用 A 落地（纯 Apple）**  
   先把“可用”做出来：能唤醒、能说、能播报。
2. **P2：升级到 C（仍纯 Apple）**  
   用 `SoundAnalysis + CoreML` 做更稳的关键词检测，降低误唤醒与功耗。
3. 保留 D 作为兜底，不默认启用。

---

## 4. 对 moss 的架构落位

基于现有代码（`NotchController`、`AgentSessionModel`、`FunctionKeyLongPressDetector`）建议新增 `Sources/Voice/` 模块：

```text
Sources/Voice/
  VoiceInteractionCoordinator.swift   # 语音状态机与流程编排
  WakeWordDetector.swift              # 唤醒检测协议
  SpeechWakeWordDetector.swift        # A: SFSpeech 关键词检测
  SoundAnalysisWakeWordDetector.swift # C: SoundAnalysis+CoreML（后续）
  VoiceTranscriber.swift              # 唤醒后语音转文本
  VoiceSynthesizer.swift              # TTS 播报
  VoicePipelineError.swift            # 语音链路错误
```

并在 `AgentSessionModel` 增加语音相关状态（示例）：

1. `isVoiceWakeEnabled`
2. `isListeningForWakeWord`
3. `isRecordingUserSpeech`
4. `isSpeakingReply`
5. `lastTranscribedText`
6. `voiceErrorMessage`

---

## 5. 语音状态机设计

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> WakeListening: 启用语音唤醒
    WakeListening --> Capturing: 检测到 "moss"
    Capturing --> Transcribing: 用户停止说话/静音超时
    Transcribing --> Sending: 拿到文本
    Sending --> Speaking: LLM 回复完成
    Speaking --> WakeListening: 播报结束
    WakeListening --> Idle: 关闭语音功能
```

关键约束：

1. `Speaking` 期间如果用户再次触发唤醒，可中断播报进入 `Capturing`
2. 错误（权限拒绝/识别失败）回退到 `WakeListening` 或 `Idle`
3. 与现有 `Fn` 长按入口并存，`Fn` 可作为强制兜底入口

---

## 6. 时序（核心交互）

1. 用户说“moss”
2. `WakeWordDetector` 命中
3. `NotchController.expandAndFocus()` 展开
4. `VoiceTranscriber` 开始收音转写
5. 文本写入 `AgentSessionModel.prompt`
6. 调用现有 `sendPrompt()`
7. 收到 assistant 文本后交给 `VoiceSynthesizer`
8. 播报完成，返回 `WakeListening`

---

## 7. 隐私、权限与系统限制

### 7.1 Info.plist 权限

至少需要：

1. `NSMicrophoneUsageDescription`
2. `NSSpeechRecognitionUsageDescription`

### 7.2 识别模式

`SFSpeechRecognitionRequest.requiresOnDeviceRecognition = true` 可尽量走端侧识别；  
但仅在设备/语言支持时生效（需检查 `supportsOnDeviceRecognition`）。

### 7.3 数据策略

默认建议：

1. 不持久化原始音频
2. 只保存必要文本日志（沿用现有 `SessionJournal`）
3. 设置页提供“仅设备端识别（若可用）”开关

---

## 8. 分阶段落地计划（建议）

### P0（1~2 天）：先打通“说和听”

1. 新增 `VoiceSynthesizer`，把 assistant 最终文本播报出来
2. 新增“按住说话/点击说话”入口（不做常驻唤醒）
3. 复用 `sendPrompt()` 完成语音输入->文本->LLM 流程

交付标准：无唤醒词，但语音对话可用，链路稳定。

### P1（2~4 天）：纯 Apple 版本唤醒

1. 上 `SpeechWakeWordDetector`（持续识别+关键词匹配）
2. 命中后自动展开 Notch 并进入语音输入
3. 增加误唤醒抑制：冷却时间、最短词长、置信门槛（可配置）

交付标准：`moss`/`hi moss` 可唤醒，可接受一定误唤醒。

### P2（1~2 周）：高质量无三方唤醒

1. 上 `SoundAnalysisWakeWordDetector`
2. 用自定义 Core ML 关键词模型替代纯 ASR 关键词匹配
3. 做 A/B 指标（误唤醒率、漏唤醒率、CPU、内存）

交付标准：功耗与稳定性达到“可常开”水平。

---

## 9. 风险与规避

1. **持续识别耗电高**：P1 先上线可用，P2 切 KWS 模型降低成本
2. **误唤醒**：加入冷却窗口、双条件触发（关键词 + VAD）
3. **语言混杂导致漏检**：支持中英关键词别名（如“moss”“莫斯”）
4. **权限拒绝**：回退到现有 `Fn` 长按和文本输入

---

## 10. 最终建议

在“尽量不接第三方”的前提下，建议路线是：

1. **先做纯 Apple 可用版（P0/P1）**
2. **再做纯 Apple 稳定版（P2，SoundAnalysis + CoreML）**
3. 若 P2 指标仍不达标，再评估第三方 wake-word 引擎

这条路线能保证你先快速验证体验，再逐步提升到可长期常驻的质量。

---

## 11. 参考资料

### Apple / SDK 接口

1. Speech framework: `SFSpeechRecognizer`, `SFSpeechRecognitionRequest`, `SFSpeechAudioBufferRecognitionRequest`  
   [https://developer.apple.com/documentation/speech](https://developer.apple.com/documentation/speech)
2. AVFAudio speech synthesis: `AVSpeechSynthesizer`  
   [https://developer.apple.com/documentation/avfaudio/avspeechsynthesizer](https://developer.apple.com/documentation/avfaudio/avspeechsynthesizer)
3. AppKit: `NSSpeechRecognizer`  
   [https://developer.apple.com/documentation/appkit/nsspeechrecognizer](https://developer.apple.com/documentation/appkit/nsspeechrecognizer)
4. SoundAnalysis: `SNAudioStreamAnalyzer`, `SNClassifySoundRequest`  
   [https://developer.apple.com/documentation/soundanalysis](https://developer.apple.com/documentation/soundanalysis)

### 同类产品技术路径

1. ChatGPT Voice（手动点击进入语音模式）  
   [https://help.openai.com/en/articles/8400625-voice-mode](https://help.openai.com/en/articles/8400625-voice-mode)
2. Alexa Auto SDK（`WAKEWORD` / `TAP_TO_TALK` / `HOLD_TO_TALK`）  
   [https://alexa.github.io/alexa-auto-sdk/docs/aasb/alexa/SpeechRecognizer/](https://alexa.github.io/alexa-auto-sdk/docs/aasb/alexa/SpeechRecognizer/)
3. Google Assistant（官方披露端侧语音处理）  
   [https://blog.google/products-and-platforms/products/assistant/next-generation-google-assistant-io/](https://blog.google/products-and-platforms/products/assistant/next-generation-google-assistant-io/)
4. Picovoice Porcupine（应用级 wake-word 引擎示例）  
   [https://picovoice.ai/docs/porcupine/](https://picovoice.ai/docs/porcupine/)
