# moss for macOS - 语音唤醒 PRD（草案 v0.1）

- 文档状态：Draft
- 创建日期：2026-04-04
- 调研范围：macOS 常驻应用的本地语音唤醒（Wake Word）
- 适用版本：moss 当前架构（`NotchController` + `AgentSessionModel`）

## 1. 背景与目标

当前 moss 已支持两种唤起方式：

1. 鼠标 hover/click
2. 长按 `Fn`

用户诉求是“免手动触发”，在双手占用或键鼠不便时，仍能快速呼出刘海面板。

本 PRD 目标：新增语音唤醒能力，让用户说出唤醒词后自动展开 notch 并聚焦输入框。

## 2. 范围定义

### 2.1 In Scope（本期）

1. 常驻监听本地麦克风音频。
2. 命中唤醒词后调用现有 `expandAndFocus()` 流程。
3. 设置页新增“语音唤醒”开关与基础参数。
4. 权限申请、失败兜底、状态提示与日志埋点。
5. 默认不开启，用户显式开启后生效。

### 2.2 Out of Scope（本期不做）

1. 唤醒后直接语音转文本（ASR）。
2. 连续语音对话（barge-in、多轮打断）。
3. 声纹识别（只响应主人声音）。
4. 云端音频上传与训练平台建设。

## 3. 调研结论（技术与合规）

### 3.1 Apple 平台约束

1. 麦克风访问需要 `NSMicrophoneUsageDescription`，macOS 还需要开启 Audio Input entitlement；否则会被系统终止或无法采集。
2. App Review 2.5.14 要求：录音/记录用户活动时，需要明确用户同意，并提供清晰视觉或听觉提示。
3. Speech framework 是通用语音识别能力（SFSpeechRecognizer / live audio），不是“系统级唤醒词 API”。

说明：第 3 点是基于官方文档能力边界的工程推断，结论是“需要我们自行实现 wake-word 检测链路”。

### 3.2 方案对比

| 方案                                    | 优点                                                                    | 风险/缺点                                                                              | 结论                 |
| --------------------------------------- | ----------------------------------------------------------------------- | -------------------------------------------------------------------------------------- | -------------------- |
| A. Picovoice Porcupine（推荐）          | 成熟 wake-word 引擎、支持 macOS、支持自定义唤醒词与多语言、低接入复杂度 | 依赖第三方服务与 AccessKey；引入外部 SDK 需产品/法务确认                               | **P0 首选**          |
| B. openWakeWord                         | 开源透明；可自训练模型；有明确 FAR/FRR评估方法说明                      | 官方以 Python 为主，macOS Swift 集成成本高；预训练模型许可对商用有限制；当前仅英文模型 | 作为研究备选         |
| C. Apple SoundAnalysis + 自训练 Core ML | 纯 Apple 技术栈，本地推理，隐私可控                                     | 需要构建音频数据集、训练/调参/评估链路；从 0 到 1 周期更长                             | 作为中长期降依赖方案 |

## 4. 产品方案（推荐）

### 4.1 用户体验

1. 用户在设置页开启“语音唤醒”。
2. 首次开启触发麦克风授权流程。
3. 授权成功后进入监听态（状态栏/设置页显示 Listening）。
4. 说出唤醒词（默认：`Hey Moss`，中文词待产品确认）后：
   - notch 展开
   - 输入框自动聚焦
   - 播放轻量提示音（可关闭）
5. 命中后进入短暂冷却（默认 2 秒）避免重复触发。

### 4.2 设置项（新增）

1. `Enable Voice Wake-up`（默认 Off）
2. `Wake Phrase`（预置 + 自定义导入）
3. `Sensitivity`（0.0 - 1.0）
4. `Cooldown`（1 - 5 秒）
5. `Play Wake Chime`（默认 On）

## 5. 技术设计（落地到现有代码）

### 5.1 新增模块

1. `WakeWordService`（`@MainActor` 协调器）
   - 生命周期管理：start/stop/restart
   - 与 `NotchController` 通信（触发展开）
2. `AudioCapturePipeline`（AVAudioEngine）
   - `inputNode.installTap(...)` 采集 PCM 帧
   - 帧切分、降采样（按引擎要求）
3. `WakeWordEngine` 协议
   - `PorcupineWakeWordEngine`（P0 实现）
   - 为后续替换 Apple 自训练模型保留接口
4. `VoiceWakeConfiguration`
   - 持久化到 `~/.moss/storage.sqlite3`
   - 由 `MossSettingsViewModel` 读写

### 5.2 与现有流程接入

1. 在 `NotchController.start()` 中初始化/拉起 `WakeWordService`（仅当配置开启）。
2. 检测命中后调用现有 `handleExpandAndFocus()`，不改动聊天发送链路。
3. 在 `AppDelegate` 退出流程中统一 `stop()`，释放音频资源。

### 5.3 状态机

`disabled -> requestingPermission -> listening -> triggered(cooldown) -> listening`

异常分支：

- `permissionDenied`
- `engineError`
- `audioDeviceUnavailable`

## 6. 隐私与合规需求

1. 仅在用户显式开启后监听。
2. 唤醒检测默认本地处理，不上传原始音频。
3. 不落盘连续原始音频数据。
4. UI 必须持续显示“正在监听”状态（满足可感知性）。
5. 隐私文案需明确用途：仅用于本地唤醒 moss。

## 7. 指标与验收标准

### 7.1 体验指标（目标）

1. 唤醒到展开 P95 延迟 ≤ 500ms。
2. 误唤醒率（FAR）≤ 0.3 次/小时（办公环境）。
3. 漏唤醒率（FRR）≤ 8%（1 米内正常语速）。
4. 常驻监听 CPU 平均占用 ≤ 8%（M1 基线）。
5. 监听态内存增量 ≤ 120MB。

### 7.2 功能验收

1. 开关关闭时不访问麦克风。
2. 权限拒绝后给出可恢复引导（前往系统设置）。
3. 命中唤醒词后 100% 能触发展开动作（在引擎正常时）。
4. `Fn`、点击、语音三种唤起方式可并存且互不冲突。

## 8. 研发计划

### P0（1-1.5 周）

1. 完成引擎接入 Spike（Porcupine）。
2. 跑通“监听 -> 唤醒 -> notch 展开”最小闭环。
3. 增加权限申请与基本错误处理。

### P1（1 周）

1. 完成设置页与 TOML 配置落盘。
2. 增加冷却、防抖、提示音与状态展示。
3. 完成基础埋点与稳定性修复。

### P2（1 周）

1. FAR/FRR 参数调优与灰度。
2. 低功耗优化、异常恢复优化。
3. 发布准备（文案、隐私说明、回归测试）。

## 9. 风险与缓解

1. 第三方依赖风险（供应商、密钥、计费）。
   - 缓解：引擎抽象层 + 本地模型备选路线。
2. 误唤醒影响体验。
   - 缓解：敏感度调节、VAD/后验确认、冷却窗口。
3. 合规风险（监听感知不足）。
   - 缓解：默认关闭 + 明确指示 + 文案审查。
4. 资源占用风险（常驻 CPU）。
   - 缓解：帧率控制、后台降频、性能基线压测。

## 10. 待决策问题

1. 默认唤醒词是否支持中英文双词并行。
2. 是否允许用户自定义唤醒词（涉及模型管理与体验一致性）。
3. 是否在锁屏/息屏阶段继续监听。
4. 是否允许“唤醒后立即进入语音输入”作为下阶段需求。

## 11. 参考资料

1. Apple - Requesting authorization to capture and save media  
   https://developer.apple.com/documentation/avfoundation/requesting-authorization-to-capture-and-save-media
2. Apple - Recognizing speech in live audio  
   https://developer.apple.com/documentation/speech/recognizing-speech-in-live-audio
3. Apple - SoundAnalysis `SNClassifySoundRequest.init(mlModel:)`  
   https://developer.apple.com/documentation/soundanalysis/snclassifysoundrequest/init(mlmodel:)
4. Apple - App Review Guidelines（2.5.14）  
   https://developer.apple.com/app-store/review/guidelines/
5. Picovoice - Porcupine Introduction  
   https://picovoice.ai/docs/porcupine/
6. Picovoice - Porcupine macOS Quick Start  
   https://picovoice.ai/docs/quick-start/porcupine-macos/
7. GitHub - Picovoice/porcupine  
   https://github.com/Picovoice/porcupine
8. GitHub - dscripka/openWakeWord  
   https://github.com/dscripka/openWakeWord
