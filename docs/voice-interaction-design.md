# Voice Interaction Design for Moss

## 产品定位

Moss 是菜单栏 Agent，用户主动触发交互。语音能力的目标是：

> 用户说话 → Moss 执行 → Moss 说出结果

不需要唤醒词（"Hey Moss"），因为用户已经打开了覆盖层。这使设计大幅简化——只需处理**触发 → 录音 → 识别 → 提交**这条链路，以及**朗读回复**的出口。

---

## 一、语音输出（TTS）

### 技术选型

**`AVSpeechSynthesizer`（AVFoundation）** — 直接使用，无争议。

- macOS 10.14+ 可用，Apple 官方框架
- 支持多语言、多音色，自动按语言选择声音
- macOS 13+ 支持 Neural Voice（Enhanced/Premium 级别），接近真人
- 可随时 `stopSpeaking(at:)`，支持按字边界中断
- `AVSpeechSynthesizerDelegate` 提供逐词回调（可驱动字幕/高亮）
- 中文（`zh-CN`）、英文（`en-US`）均有高质量 Neural 声音

```swift
// 最简实现
let synthesizer = AVSpeechSynthesizer()
let utterance = AVSpeechUtterance(string: text)
utterance.voice = AVSpeechSynthesisVoice(language: "zh-CN")
utterance.rate = 0.5  // 0.0~1.0，默认 0.5
synthesizer.speak(utterance)
```

**不考虑：**
- `NSSpeechSynthesizer` — AppKit 遗留 API，macOS 14.3 已废弃
- `say` shell 命令 — 无法控制播放、无法中断、无回调

### 设计决策

| 问题 | 决策 |
|---|---|
| 何时朗读？ | 仅朗读 Agent 的 `finalMessage`（最后一条回复），跳过工具调用中间步骤 |
| 语言如何选择？ | 检测最近输入文本的主语言，自动选 `zh-CN` 或 `en-US` 声音 |
| 长回复是否朗读？ | 超过 200 字的回复默认不朗读，可在设置里调整阈值 |
| 用户开始新输入时？ | 立即停止当前 TTS（`stopSpeaking(at: .immediate)`） |
| 默认是否开启？ | 默认关闭，用户在设置里主动开启 |

---

## 二、语音输入（STR）

### 技术调研

这是核心难点。macOS 上有以下路径：

#### 方案 A：`SFSpeechRecognizer`（Speech.framework）

Apple 官方语音识别框架，macOS 10.15+。

**工作原理：**
```
麦克风 → AVAudioEngine → SFSpeechAudioBufferRecognitionRequest
       → SFSpeechRecognizer → 实时转录结果 → isFinal 时完成
```

**优势：**
- 100% 原生，无第三方依赖
- 支持实时流式识别（边说边显示）
- `requiresOnDeviceRecognition = true`（macOS 13+）：强制本地推断，无数据离开设备
- 支持中文（`zh-CN`、`zh-TW`、`zh-HK`）、英文等 60+ 语言

**劣势：**
- 中文本地识别质量：在 Apple Silicon Mac + macOS 14+ 上可用，但对短命令（5-15秒）基本够用，长句不如云端准确
- 需要用户授权麦克风 + 语音识别两项权限
- `isFinal` 的触发时机依赖苹果服务端判断（非本地模式下），本地模式下需要自己做静音检测

**关键 API：**
```swift
let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN"))!
let request = SFSpeechAudioBufferRecognitionRequest()
request.requiresOnDeviceRecognition = true  // 强制本地
request.shouldReportPartialResults = true   // 实时显示

let task = recognizer.recognitionTask(with: request) { result, error in
    guard let result else { return }
    transcription = result.bestTranscription.formattedString
    if result.isFinal { /* 完成 */ }
}
```

#### 方案 B：WhisperKit（本地 Whisper 推断）

OpenAI Whisper 的 Swift 实现，使用 Apple Core ML + Metal，**完全本地运行，无 API 调用**。

- 精度：显著优于 `SFSpeechRecognizer`，尤其是中文
- 延迟：Apple Silicon 上约 300-800ms（base 模型）
- 模型大小：tiny（~70MB）、base（~140MB）、small（~480MB）
- 无隐私顾虑：数据不离设备
- 缺点：需要 SPM 依赖、首次需下载模型、**不是** Apple 原生框架

> **用户要求"不借助第三方 API"**。WhisperKit 不是 API（无网络调用），是本地 ML 库。
> 如果理解为"不引入第三方框架"，则必须用方案 A。
> 如果理解为"不调用外部服务"，则方案 B 符合。
> **建议：先用方案 A 验证体验，若中文识别质量不满意，再引入 WhisperKit。**

#### 方案 C：系统 Dictation

macOS Ventura+ 的系统听写（fn fn）内部使用 Whisper，但**无公开 API 可编程触发**，排除。

### 静音检测

`SFSpeechRecognizer` 在本地模式下不会自动触发 `isFinal`。需要应用层实现：

**策略：音频能量 + 定时器双重检测**

```swift
// 1. 监听音频输入节点的 RMS 能量
inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
    let rms = buffer.rmsLevel  // 自定义扩展
    if rms < silenceThreshold {
        silenceDuration += bufferDuration
        if silenceDuration >= 1.2 {  // 1.2 秒静音后认为说完
            finishRecognition()
        }
    } else {
        silenceDuration = 0
    }
    request.append(buffer)
}
```

**阈值参考：** -50 dBFS 以下视为静音，连续 1.2 秒触发完成。

---

## 三、架构设计

### 模块划分

```
Sources/Voice/
├── VoiceInputService.swift       // 麦克风 + STR 全生命周期
├── VoiceSynthesisService.swift   // TTS 封装
└── VoicePermissionChecker.swift  // 权限状态检查与请求
```

### `VoiceInputService`

```swift
@Observable
@MainActor
final class VoiceInputService {
    enum State {
        case idle
        case requestingPermission
        case listening(partialText: String)
        case processing
        case failed(String)
    }

    var state: State = .idle
    var onTranscriptionFinalized: ((String) -> Void)?

    // 内部
    private var audioEngine: AVAudioEngine?
    private var recognitionTask: SFSpeechRecognitionTask?

    func startListening(locale: Locale = .current) async { ... }
    func stopListening() { ... }
    func cancelListening() { ... }
}
```

### `VoiceSynthesisService`

```swift
@Observable
@MainActor
final class VoiceSynthesisService {
    var isSpeaking: Bool = false
    var isEnabled: Bool = false     // 用户设置

    func speak(_ text: String, language: String = "zh-CN") { ... }
    func stop() { ... }

    private let synthesizer = AVSpeechSynthesizer()
}
```

### 集成到 `AgentSessionModel`

```swift
// AgentSessionModel 持有两个 service
var voiceInput = VoiceInputService()
var voiceSynthesis = VoiceSynthesisService()

// 语音输入完成 → 触发 Agent
voiceInput.onTranscriptionFinalized = { [weak self] text in
    self?.prompt = text
    self?.submitGoal()
}

// Agent 完成 → 朗读回复（如果开启）
// 在 handleFinalResponse() 里：
if voiceSynthesis.isEnabled, let text = finalMessage, text.count <= 200 {
    voiceSynthesis.speak(text, language: detectedLanguage)
}
```

### 状态流转

```
idle
 │ 用户点击 Mic / 按下快捷键
 ▼
listening (partialText 实时更新到 input 框)
 │ 静音 1.2s / 用户点击 Stop
 ▼
processing (recognitionTask 完成)
 │ onTranscriptionFinalized 回调
 ▼
→ AgentSessionModel.submitGoal()

Agent 完成后：
→ VoiceSynthesisService.speak(finalMessage)
→ isSpeaking = true → 完成 → isSpeaking = false
```

---

## 四、权限要求

在 `App/Info.plist`（或 `MossApp.entitlements`）添加：

```xml
<key>NSSpeechRecognitionUsageDescription</key>
<string>Moss 需要语音识别权限来处理你的语音指令。识别在本设备本地完成，不上传数据。</string>

<key>NSMicrophoneUsageDescription</key>
<string>Moss 需要麦克风权限来捕捉你的语音指令。</string>
```

`VoicePermissionChecker` 在首次使用语音功能时依次请求这两项权限，任一被拒绝则降级到文字输入并展示提示。

---

## 五、UI 设计

### 输入区改动

```
[ Describe a task for Moss...  ] [🎤] [↑ Run]
                                  ↑
                              新增 Mic 按钮
```

**Mic 按钮状态：**
- 闲置：麦克风图标，低透明度
- 监听中：脉冲动画 + 波形，高亮
- 处理中：spinner

**实时转录：**
监听中，`partialText` 实时填入 input 框（可直接编辑修正），`isFinal` 后锁定并提交。

### 设置新增

```
语音 (Voice)
├── [toggle] 朗读回复         默认：关
├── [slider] 语速              0.3x ~ 1.0x
├── [picker] 语音              系统默认 / Siri / ...
└── [toggle] 本地识别          默认：开（需 macOS 13+）
```

---

## 六、实施路径

### Phase 1 — 语音输出（1-2天）

1. 新建 `Sources/Voice/VoiceSynthesisService.swift`
2. 在 `AgentSessionModel` 中集成，agent 完成后调用 `speak()`
3. Settings 增加语音开关、语速

### Phase 2 — 语音输入（3-5天）

1. 新建 `VoiceInputService.swift`，封装 `SFSpeechRecognizer` + `AVAudioEngine`
2. 实现静音检测（RMS 能量阈值 + 定时器）
3. 权限请求流程（`VoicePermissionChecker`）
4. UI：Mic 按钮、脉冲动画、实时转录显示
5. 集成到 `AgentSessionModel`

### Phase 3 — 打磨（1-2天）

- TTS 与 STT 互斥（开始录音时停止朗读）
- 错误处理：无权限、识别失败、AVAudioEngine 冲突
- 语言自动检测（根据系统语言 / 上一条输入语言）
- 设置中的声音预览

---

## 七、风险与决策点

| 风险 | 影响 | 应对 |
|---|---|---|
| 中文本地识别质量不足 | 用户体验差 | 先上线，收集反馈；若不满意引入 WhisperKit（本地，无 API） |
| `isFinal` 在本地模式下不触发 | 识别永不结束 | 用静音检测代替 `isFinal`，不依赖它 |
| `AVAudioEngine` 与其他音频冲突 | 录音失败 | 捕捉 `AVAudioSession` 中断通知，优雅降级 |
| 用户拒绝麦克风/语音识别权限 | 功能不可用 | 显示引导设置，不影响文字交互 |
| macOS 12 及以下 `requiresOnDeviceRecognition` 不可用 | 数据上云 | 检测系统版本，低版本禁用本地模式选项，提示用户 |
