// Model 模块接口定义
// 本文件使用 Swift 接口风格描述 Model 模块的公开 API

import Foundation
import Observation

// MARK: - AgentSessionModel

/// Agent 会话视图模型，管理 Agent 会话状态和执行
/// 
/// 职责：
/// - 管理 Agent 会话状态
/// - 协调 AgentOrchestrator 执行
/// - 消费 AgentOrchestrator 事件并更新 UI
/// - 管理会话持久化和恢复
/// - 处理用户审批
/// - 集成语音合成
/// 
/// 设计决策：
/// - 使用 @MainActor 确保 UI 更新在主线程
/// - 使用 @Observable 支持 SwiftUI 响应式更新
/// - 事件驱动架构，消费 AgentOrchestratorEvent
/// - 智能会话恢复策略
@MainActor
@Observable
final class AgentSessionModel {
    // MARK: - 状态属性
    
    /// 用户输入的提示词
    var prompt: String
    
    /// 错误消息
    var errorMessage: String?
    
    /// 是否正在加载
    var isLoading: Bool
    
    /// 焦点请求令牌，用于请求输入框焦点
    var focusRequestToken: UUID
    
    /// 提供商名称
    var providerName: String
    
    /// 模型名称
    var modelName: String
    
    /// 最后活动时间
    var lastActivityAt: Date?
    
    /// Agent 运行状态
    var runState: AgentRunState
    
    /// 运行状态详情
    var runStateDetail: String
    
    /// 当前对话轮次
    var currentTurn: ConversationTurn?
    
    /// 已归档的对话轮次
    var archivedTurns: [ConversationTurn]
    
    /// 待审批的工具调用
    var pendingApproval: AgentPendingApproval?
    
    /// 流式响应预览
    var streamingResponsePreview: String?
    
    // MARK: - 紧凑模式状态
    
    /// 紧凑模式系统状态选项
    var compactStatusOption: CompactSystemStatusOption
    
    /// 紧凑模式侧边宽度
    var compactSideWidth: CGFloat
    
    /// 紧凑模式状态符号名称
    var compactStatusSymbolName: String
    
    /// 紧凑模式状态符号变量值
    var compactStatusSymbolVariableValue: Double?
    
    /// 紧凑模式是否在充电
    var compactStatusIsCharging: Bool
    
    /// 紧凑模式状态值文本
    var compactStatusValueText: String
    
    /// 紧凑模式状态无障碍标签
    var compactStatusAccessibilityLabel: String
    
    /// 紧凑模式是否显示 Logo
    var compactShowLeadingLogo: Bool
    
    /// 紧凑模式是否显示状态图标
    var compactShowStatusIcon: Bool
    
    // MARK: - 键盘触发配置
    
    /// 键盘触发模式
    var keyboardTriggerMode: KeyboardTriggerMode
    
    /// 键盘触发时机
    var keyboardTriggerTiming: KeyboardTriggerTiming
    
    // MARK: - 初始化
    
    /// 初始化 Agent 会话模型
    /// - Parameters:
    ///   - client: LLM 客户端
    ///   - store: 对话存储
    ///   - subprocessSupervisor: 子进程管理器
    ///   - toolRegistry: 工具注册表
    init(
        client: LLMClient? = LLMClient.makeDefault(),
        store: ConversationStore? = ConversationStore.shared,
        subprocessSupervisor: SubprocessSupervisor = SubprocessSupervisor(),
        toolRegistry: ToolRegistry? = nil
    )
    
    // MARK: - 计算属性
    
    /// 去除空白的提示词
    var trimmedPrompt: String
    
    /// 是否已配置客户端
    var hasConfiguredClient: Bool
    
    /// 是否可以提交目标
    var canSubmitGoal: Bool
    
    /// 状态标题
    var statusTitle: String
    
    /// 状态图标名称
    var statusIconName: String
    
    /// 提供商摘要
    var providerSummary: String
    
    /// 顶部栏左侧摘要
    var topRailLeadingSummary: String
    
    /// 顶部栏右侧摘要
    var topRailTrailingSummary: String
    
    /// 活动目标摘要
    var activeGoalSummary: String
    
    /// 对话轮次消息
    var turnMessages: [AgentTurnMessage]
    
    /// 当前对话轮次任务 ID
    var currentTurnTaskID: UUID?
    
    /// 当前用户轮次文本
    var currentUserTurnText: String?
    
    /// 助手轮次行
    var assistantTurnLines: [AgentTurnLine]
    
    /// 紧凑模式运行时值文本
    var compactRuntimeValueText: String
    
    /// 紧凑模式运行时无障碍标签
    var compactRuntimeAccessibilityLabel: String
    
    /// 是否轮次进行中
    var isTurnInProgress: Bool
    
    // MARK: - 公开方法
    
    /// 请求输入焦点
    func requestInputFocus()
    
    /// 重新加载配置
    func reloadConfiguration()
    
    /// 关闭会话
    func shutdown()
    
    /// 折叠时调用
    func onCollapse(at date: Date = .now)
    
    /// 恢复或启动会话
    func resumeOrStartSession(memoryMinutes: Int? = nil, now: Date = .now)
    
    /// 发送提示词
    func sendPrompt() async
    
    /// 取消任务运行
    func cancelTaskRun()
    
    /// 恢复任务运行
    func resumeTaskRun()
    
    /// 重试任务运行
    func retryTaskRun()
    
    /// 批准待处理动作
    func approvePendingAction()
    
    /// 拒绝待处理动作
    func rejectPendingAction()
    
    // MARK: - 私有方法（内部实现）
    
    /// 从提示词启动任务
    private func startTaskFromPrompt() async
    
    /// 消费编排器事件
    private func consume(event: AgentOrchestratorEvent, taskID: UUID)
    
    /// 完成任务
    private func finishTask(taskID: UUID, userGoal: String, outcome: AgentRunOutcome)
    
    /// 等待审批决定
    private func waitForApprovalDecision() async -> Bool
    
    /// 解析审批 continuation
    private func resolveApprovalContinuation(with approved: Bool)
    
    /// 归档当前轮次（如需要）
    private func archiveCurrentTurnIfNeeded()
    
    /// 为恢复规范化当前轮次
    private func normalizeCurrentTurnForResume()
    
    /// 裁剪上下文
    private func trimContext(keepTurns: Int)
    
    /// 完全重置
    private func fullReset()
    
    /// 重置运行时状态
    private func resetRuntimeState()
    
    /// 确保活动会话 ID
    @discardableResult
    private func ensureActiveSessionID() -> UUID
}

// MARK: - MossSettingsViewModel

/// 设置视图模型，管理应用配置和设置
/// 
/// 职责：
/// - 管理提供商配置
/// - 管理应用设置
/// - 语音预览
/// - 配置持久化
@MainActor
@Observable
final class MossSettingsViewModel {
    // MARK: - 状态属性
    
    /// 提供商列表
    var providers: [Provider]
    
    /// 当前提供商
    var currentProvider: Provider?
    
    /// 应用设置
    var settings: MossSettings
    
    /// 语音是否启用
    var voiceSpeakEnabled: Bool
    
    /// 语音速率
    var voiceSpeakRate: Double
    
    /// 语音标识符
    var voiceIdentifier: String
    
    /// 语音音调
    var voicePitch: Double
    
    /// 语音音量
    var voiceVolume: Double
    
    /// 会话记忆分钟数
    var sessionMemoryMinutes: Int
    
    /// 是否正在预览语音
    var isPreviewingVoice: Bool
    
    /// 错误消息
    var errorMessage: String?
    
    // MARK: - 初始化
    
    /// 初始化设置视图模型
    /// - Parameters:
    ///   - subprocessSupervisor: 子进程管理器
    ///   - onConfigurationChanged: 配置更改回调
    init(
        subprocessSupervisor: SubprocessSupervisor = SubprocessSupervisor(),
        onConfigurationChanged: @escaping () -> Void
    )
    
    // MARK: - 公开方法
    
    /// 添加提供商
    func addProvider(_ provider: Provider) async throws
    
    /// 更新提供商
    func updateProvider(_ provider: Provider) async throws
    
    /// 删除提供商
    func deleteProvider(_ provider: Provider) async throws
    
    /// 设置当前提供商
    func setCurrentProvider(_ provider: Provider) async throws
    
    /// 更新设置
    func updateSettings(_ settings: MossSettings) async throws
    
    /// 预览语音
    func previewVoice(_ text: String) async
    
    /// 停止语音预览
    func stopVoice()
    
    /// 停止语音
    func stopVoice()
    
    /// 重新加载配置
    func reloadConfiguration() async
    
    // MARK: - 私有方法（内部实现）
    
    /// 加载配置
    private func loadConfiguration() async
    
    /// 保存配置
    private func saveConfiguration() async throws
}

// MARK: - 数据类型

/// Agent 轮次消息
struct AgentTurnMessage: Identifiable, Sendable {
    let id: UUID
    let userText: String
    let assistantLines: [AgentTurnLine]
}

/// Agent 轮次行
struct AgentTurnLine: Identifiable, Sendable {
    let id: String
    let kind: AgentLineKind
    let text: String
}

/// Agent 行类型
enum AgentLineKind: Sendable {
    case reasoning
    case tool(name: String, status: AgentStepStatus)
    case failure
    case final
}

/// Agent 运行状态（从 Agent 模块引入）
enum AgentRunState: String, Codable, Sendable {
    case idle
    case planning
    case executing
    case waitingApproval
    case completed
    case failed
    case cancelled
}

/// 对话轮次（从 Agent 模块引入）
struct ConversationTurn: Identifiable, Sendable {
    let id: UUID
    let sessionID: UUID
    let goal: String
    let startedAt: Date
    var completedAt: Date?
    var runState: AgentRunState
    var finalMessage: String?
    var failureMessage: String?
    var steps: [AgentStepRecord]
}

/// Agent 步骤记录（从 Agent 模块引入）
struct AgentStepRecord: Identifiable, Codable, Sendable {
    let id: UUID
    let index: Int
    let kind: AgentStepKind
    let status: AgentStepStatus
    let title: String
    let detail: String
    let createdAt: Date
}

/// Agent 步骤类型（从 Agent 模块引入）
enum AgentStepKind: String, Codable, Sendable {
    case planning
    case reasoning
    case toolCall
    case toolResult
    case status
    case final
}

/// Agent 步骤状态（从 Agent 模块引入）
enum AgentStepStatus: String, Codable, Sendable {
    case pending
    case running
    case completed
    case failed
    case blocked
}

/// 待审批的工具调用（从 Agent 模块引入）
struct AgentPendingApproval: Identifiable, Sendable {
    let id: UUID
    let taskID: UUID
    let call: AgentToolCall
    let sideEffectLevel: AgentSideEffectLevel
    let summary: String
    let requestedAt: Date
}

/// Agent 工具调用（从 Agent 模块引入）
struct AgentToolCall: Sendable {
    let id: String
    let name: String
    let arguments: [String: String]
    let argumentsJSON: String
}

/// Agent 副作用级别（从 Agent 模块引入）
enum AgentSideEffectLevel: String, Codable, Sendable {
    case readOnly
    case localWrite
    case externalAction
}

/// Agent 运行结果（从 Agent 模块引入）
struct AgentRunOutcome: Sendable {
    let state: AgentRunState
    let finalMessage: String?
    let errorMessage: String?
}

/// Agent 编排器事件（从 Agent 模块引入）
enum AgentOrchestratorEvent: Sendable {
    case stateChanged(AgentRunState, detail: String)
    case step(AgentStepRecord)
    case approvalRequested(AgentPendingApproval)
    case approvalResolved(approvalID: UUID, approved: Bool)
    case toolInvocation(...)
    case streamingDelta(String)
    case completed(message: String)
    case failed(message: String)
}

/// 紧凑系统状态选项
enum CompactSystemStatusOption: String, Codable, Sendable {
    case battery
    case cpu
    case memory
    case network
    case time
    case custom
    
    static let defaultOption: CompactSystemStatusOption
}

/// 键盘触发模式
enum KeyboardTriggerMode: String, Codable, Sendable {
    case disabled
    case functionKey
    case optionKey
    
    static let defaultOption: KeyboardTriggerMode
}

/// 键盘触发时机
enum KeyboardTriggerTiming: String, Codable, Sendable {
    case default
    case short
    case long
    
    var triggerDuration: Duration
    
    static let defaultOption: KeyboardTriggerTiming
}

/// Moss 设置
struct MossSettings: Codable, Sendable {
    var compactStatus: CompactSystemStatusOption
    var compactSideWidth: Double
    var compactShowLeadingLogo: Bool
    var compactShowStatusIcon: Bool
    var keyboardTriggerMode: KeyboardTriggerMode
    var keyboardTriggerTiming: KeyboardTriggerTiming
    var agentMaxSteps: Int
    var agentStepTimeoutSeconds: Int
    var agentApprovalPolicy: AgentApprovalPolicy
    var voiceSpeakEnabled: Bool
    var voiceSpeakRate: Double
    var voiceIdentifier: String
    var voicePitch: Double
    var voiceVolume: Double
    var sessionMemoryMinutes: Int
}

/// Agent 审批策略（从 Agent 模块引入）
enum AgentApprovalPolicy: String, Codable, Sendable {
    case requireForAnySideEffect
}

// MARK: - 辅助类型

/// LLM 客户端（从 LLM 模块引入）
actor LLMClient {
    init(configuration: LLMConfiguration, session: URLSession = .shared)
    static func makeDefault(...) -> LLMClient?
}

/// LLM 配置（从 LLM 模块引入）
struct LLMConfiguration: Sendable {
    let providerID: String
    let providerName: String
    let envAPIKey: String
    let baseURL: URL
    let model: String
    let apiKey: String
}

/// 工具注册表（从 Agent 模块引入）
actor ToolRegistry {
    init(tools: [any AgentTool] = [])
    func register(_ tool: any AgentTool)
    func allDefinitions() -> [AgentToolDefinition]
    func sideEffectLevel(for toolName: String) -> AgentSideEffectLevel?
    func execute(call: AgentToolCall) async throws -> AgentToolExecutionResult
}

/// 子进程管理器（从 Process 模块引入）
actor SubprocessSupervisor {
    init()
    func run(_ request: SubprocessRequest) async throws -> CommandResult
    func start(_ request: SubprocessRequest, onTermination: ...) async throws -> SubprocessHandle
    func terminate(handle: SubprocessHandle, policy: ...) async
    func terminate(scope: SubprocessScope, policy: ...) async
    func terminateAll(policy: ...) async
}

/// 语音合成服务（从 Voice 模块引入）
@Observable
@MainActor
final class VoiceSynthesisService {
    init(supervisor: SubprocessSupervisor, scope: SubprocessScope)
    func speak(_ text: String, rate: Float = 0.5)
    func appendStreamingText(_ delta: String, rate: Float)
    func flushStreamingText(rate: Float)
    func stop()
}

/// 对话存储（从 Persistence 模块引入）
class ConversationStore {
    static let shared: ConversationStore
    func saveTurn(_ turn: ConversationTurn) async throws
    func loadTurns(...) async throws -> [ConversationTurn]
}

/// SQLite 配置存储（从 Persistence 模块引入）
class SQLiteConfigurationStore {
    init()
    func loadOrCreate() throws -> MossConfiguration
    func save(_ configuration: MossConfiguration) throws
}

/// Moss 配置（从 Persistence 模块引入）
struct MossConfiguration: Codable {
    var providers: [Provider]
    var settings: MossSettings
    var currentProviderID: String?
    
    var currentProvider: Provider?
}

/// 提供商（从 Persistence 模块引入）
struct Provider: Identifiable, Codable {
    let id: String
    let name: String
    let baseURL: String
    let envAPIKey: String
    let modelID: String
    var isCurrent: Bool
}
