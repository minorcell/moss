# 子进程统一管理设计（v1）

## 背景

当前有两条子进程启动链路：

- `VoiceSynthesisService` 直接 `Process()` 启动 `/usr/bin/say`
- `ProcessCommandRunner` 给 `ShellTool` / `AppleScriptTool` / `ShortcutTool` 启动系统命令

问题是它们没有统一注册和统一清理。主程序退出时，仍可能遗留正在执行的子进程（例如仍在说话）。

## 架构选择

`fit: MVVM + actor 基础设施层`

- 现有工程是 SwiftUI + `@Observable` + actor 的并发模型，保持不变成本最低。
- 这次改动是“副作用边界重构”，不需要引入新架构，只要把进程生命周期集中到一个 actor。

## 目标

- 所有子进程都只能通过一个统一模块启动（含 `say`、shell、shortcut、osascript）。
- 支持按“作用域”终止（例如当前 agent 任务、语音播放、全局退出）。
- 支持应用退出时可靠回收所有受管子进程。
- 支持任务取消时自动终止对应子进程，避免孤儿进程。

## 非目标

- 不管理非 moss 启动的外部进程。
- 不保证清理由外部工具再次派生并主动脱离会话的守护进程。

## 模块设计

新增 `Sources/Process/`：

1. `SubprocessSupervisor`（actor，唯一入口）
2. `SubprocessRequest`（启动参数）
3. `SubprocessHandle`（可终止句柄）
4. `SubprocessScope`（作用域标签）
5. `SubprocessTerminationPolicy`（终止策略）

### 核心类型（草案）

```swift
import Foundation

enum SubprocessScope: Hashable, Sendable {
    case voicePlayback
    case settingsPreviewVoice
    case agentTask(UUID)
    case tooling
    case appLifecycle
}

struct SubprocessRequest: Sendable {
    var executable: String
    var arguments: [String]
    var scope: SubprocessScope
    var captureOutput: Bool = true
    var createSeparateProcessGroup: Bool = true
}

struct SubprocessHandle: Hashable, Sendable {
    let id: UUID
}

enum SubprocessTerminationPolicy: Sendable {
    case termThenKill(grace: Duration)
    case immediateKill
}
```

### `SubprocessSupervisor` API（草案）

```swift
actor SubprocessSupervisor {
    func run(_ request: SubprocessRequest) async throws -> CommandResult
    func start(
        _ request: SubprocessRequest,
        onTermination: (@Sendable (CommandResult) async -> Void)?
    ) async throws -> SubprocessHandle
    func terminate(handle: SubprocessHandle, policy: SubprocessTerminationPolicy) async
    func terminate(scope: SubprocessScope, policy: SubprocessTerminationPolicy) async
    func terminateAll(policy: SubprocessTerminationPolicy) async
    func runningSnapshot() -> [RunningProcessSnapshot]
}
```

## 生命周期与职责

### 启动

- `AppDelegate` 创建一个全局共享 `SubprocessSupervisor`（组合根）。
- 通过依赖注入传给：
  - `ProcessCommandRunner`
  - `VoiceSynthesisService`（会话语音 + 设置页预览语音）
  - `DefaultToolRegistryFactory`

### 运行

- 所有命令都通过 `SubprocessSupervisor` 注册为“受管进程”。
- Supervisor 记录：`id / pid / scope / 启动时间 / 请求信息`。

### 取消

- `run(...)` 通过 `withTaskCancellationHandler` 绑定调用方取消。
- 当调用方 `Task` 被取消，Supervisor 终止对应 handle。

### 退出

- Quit 流程先执行 `await supervisor.terminateAll(...)`，再触发 `NSApp.terminate(nil)`。
- `applicationWillTerminate` 再做一次兜底 `terminateAll`（幂等）。

## 终止策略

默认策略：`SIGTERM -> grace -> SIGKILL`

1. 先尝试温和终止，给命令留清理时间。
2. 超时仍存活则强制 kill。

为提高“父进程 + 子孙进程”清理成功率，默认采用独立 process group（`createSeparateProcessGroup`），按 group 终止而不是仅终止单 pid。

## 现有模块接线改造

### `ProcessCommandRunner`

- 由“直接 new Process”改为调用 `SubprocessSupervisor.run(...)`。
- `CommandRunning` 协议可扩展可选元数据（scope），默认 `.tooling`。

### `VoiceSynthesisService`

- 移除内部 `currentProcess: Process?`，改存 `SubprocessHandle?`。
- `startProcess` 改为 `supervisor.start(...)`，scope 使用 `.voicePlayback` 或 `.settingsPreviewVoice`。
- `stop()` 调用 `terminate(handle:)` / `terminate(scope:)`。

### `AgentSessionModel`

- `shutdown()` 与 `cancelTaskRun()` 时，补充终止 `.agentTask(taskID)` 相关进程。
- `voiceSynthesis` 通过注入 supervisor 构造。

### `MossSettingsViewModel`

- `previewSynthesis` 同样注入同一个 supervisor，避免设置页语音成为漏网进程。

## 关键行为约束

- 任意地方禁止直接调用 `Process.run()`；统一走 supervisor。
- `run_shell` 禁止“后台脱管”模式（如 `&`、`nohup`、`disown`）或至少降级提示，否则无法保证生命周期一致性。
- `runningSnapshot()` 仅用于调试与测试，不暴露到业务层。

## 并发与错误语义

- `run` 若因调用方取消而终止，向上抛 `CancellationError`。
- `run` 若进程自身非零退出，仍返回 `CommandResult`（由上层工具决定是否当作失败）。
- `terminate*` 幂等：重复终止同一 handle 不报错。

## 测试策略

### 单元测试

- `SubprocessSupervisorTests`
  - `run` 能获得 stdout/stderr
  - 取消 `Task` 时会终止 `sleep` 进程
  - `terminate(scope:)` 只杀对应 scope
  - `terminateAll` 后 `runningSnapshot` 为空

### 集成测试

- `AgentSessionModel`：
  - 启动长命令后调用 `shutdown()`，验证进程被回收
- `VoiceSynthesisService`：
  - `stop()` 会终止当前朗读进程
- `AppDelegate` 退出流程：
  - 先清理 supervisor，再触发 terminate

## 迁移步骤（建议顺序）

1. 新增 `SubprocessSupervisor` 与基础类型（不改现有调用点）。
2. 改造 `ProcessCommandRunner` 接入 supervisor。
3. 改造 `VoiceSynthesisService` 接入 supervisor。
4. 在 `AppDelegate` 设立组合根，统一注入到 `AgentSessionModel` / `MossSettingsViewModel` / ToolRegistry。
5. 调整退出时序，确保“先清理，后退出”。
6. 补齐测试并删除直接 `Process` 调用残留。

## 验收标准

- 手动验证：执行 `say`、`run_shell("say ...")`、`run_shell("sleep 30")` 后立刻退出 app，声音和命令立即停止。
- 自动验证：所有新增测试通过，且不出现挂起测试。

## MVVM 评审清单（本功能适配版）

- View 不直接触发系统命令，仍通过 ViewModel/Service 边界。
- 所有进程相关依赖通过构造注入，不新增全局单例耦合。
- 所有 async 启动路径都有取消策略。
- 退出流程不依赖“对象释放即回收”，而是显式终止。
- 单元测试覆盖成功、失败、取消三类路径。
