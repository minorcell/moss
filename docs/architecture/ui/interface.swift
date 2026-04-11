// UI 模块接口定义
// 本文件使用 Swift 接口风格描述 UI 模块的公开 API

import SwiftUI
import Observation

// MARK: - ExpandedNotchView

/// 展开的 Notch 视图
/// 
/// 职责：
/// - 对话历史展示
/// - 实时响应预览
/// - 输入框
/// - 工具调用审批
/// - 状态显示
struct ExpandedNotchView: View {
    @Bindable var model: AgentSessionModel
    
    var body: some View {
        // 展开的 Notch 界面
    }
}

// MARK: - CompactLeadingView

/// 紧凑 Notch 左侧视图
/// 
/// 职责：
/// - Logo 显示
/// - 状态图标
struct CompactLeadingView: View {
    @Bindable var model: AgentSessionModel
    
    var body: some View {
        // 紧凑模式左侧界面
    }
}

// MARK: - CompactTrailingView

/// 紧凑 Notch 右侧视图
/// 
/// 职责：
/// - 运行状态
/// - 系统状态（电池/CPU/内存）
/// - 时间显示
struct CompactTrailingView: View {
    @Bindable var model: AgentSessionModel
    
    var body: some View {
        // 紧凑模式右侧界面
    }
}

// MARK: - Settings Views

/// 主设置视图
struct MossSettingsView: View {
    @Bindable var viewModel: MossSettingsViewModel
    
    var body: some View {
        // 主设置界面
    }
}

/// 提供商设置视图
struct ProviderSettingsView: View {
    @Bindable var viewModel: MossSettingsViewModel
    
    var body: some View {
        // 提供商配置界面
    }
}

/// 通用设置视图
struct GeneralSettingsView: View {
    @Bindable var viewModel: MossSettingsViewModel
    
    var body: some View {
        // 通用设置界面
    }
}

/// 语音设置视图
struct VoiceSettingsView: View {
    @Bindable var viewModel: MossSettingsViewModel
    
    var body: some View {
        // 语音设置界面
    }
}

/// 键盘触发设置视图
struct KeyboardSettingsView: View {
    @Bindable var viewModel: MossSettingsViewModel
    
    var body: some View {
        // 键盘触发设置界面
    }
}

// MARK: - 对话视图

/// 对话历史视图
struct ConversationHistoryView: View {
    let messages: [AgentTurnMessage]
    
    var body: some View {
        // 对话历史界面
    }
}

/// Agent 轮次视图
struct AgentTurnView: View {
    let message: AgentTurnMessage
    
    var body: some View {
        // 单个对话轮次界面
    }
}

/// Agent 行视图
struct AgentLineView: View {
    let line: AgentTurnLine
    
    var body: some View {
        // 单行内容界面
    }
}

// MARK: - 审批视图

/// 审批视图
struct ApprovalView: View {
    let pendingApproval: AgentPendingApproval
    let onApprove: () -> Void
    let onReject: () -> Void
    
    var body: some View {
        // 工具调用审批界面
    }
}

// MARK: - 状态视图

/// 状态视图
struct StatusView: View {
    let runState: AgentRunState
    let detail: String
    
    var body: some View {
        // 运行状态界面
    }
}

// MARK: - 输入视图

/// 输入视图
struct InputView: View {
    @Binding var prompt: String
    let onSubmit: () -> Void
    let isProcessing: Bool
    
    var body: some View {
        // 输入框界面
    }
}

// MARK: - 数据类型

/// Agent 会话模型（从 Model 模块引入）
@MainActor
@Observable
final class AgentSessionModel {
    var prompt: String
    var errorMessage: String?
    var isLoading: Bool
    var runState: AgentRunState
    var currentTurn: ConversationTurn?
    var archivedTurns: [ConversationTurn]
    var pendingApproval: AgentPendingApproval?
    var streamingResponsePreview: String?
    
    var compactStatusOption: CompactSystemStatusOption
    var compactSideWidth: CGFloat
    var compactStatusSymbolName: String
    var compactStatusValueText: String
    var compactShowLeadingLogo: Bool
    var compactShowStatusIcon: Bool
    
    func sendPrompt() async
    func approvePendingAction()
    func rejectPendingAction()
    func cancelTaskRun()
}

/// 设置视图模型（从 Model 模块引入）
@MainActor
@Observable
final class MossSettingsViewModel {
    var providers: [Provider]
    var currentProvider: Provider?
    var settings: MossSettings
    var voiceSpeakEnabled: Bool
    var voiceSpeakRate: Double
    var voiceIdentifier: String
    var isPreviewingVoice: Bool
    
    func addProvider(_ provider: Provider) async throws
    func updateProvider(_ provider: Provider) async throws
    func deleteProvider(_ provider: Provider) async throws
    func setCurrentProvider(_ provider: Provider) async throws
    func updateSettings(_ settings: MossSettings) async throws
    func previewVoice(_ text: String) async
    func stopVoice()
}

/// Agent 轮次消息（从 Model 模块引入）
struct AgentTurnMessage: Identifiable, Sendable {
    let id: UUID
    let userText: String
    let assistantLines: [AgentTurnLine]
}

/// Agent 轮次行（从 Model 模块引入）
struct AgentTurnLine: Identifiable, Sendable {
    let id: String
    let kind: AgentLineKind
    let text: String
}

/// Agent 行类型（从 Model 模块引入）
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

/// Agent 步骤状态（从 Agent 模块引入）
enum AgentStepStatus: String, Codable, Sendable {
    case pending
    case running
    case completed
    case failed
    case blocked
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

/// 紧凑系统状态选项（从 Model 模块引入）
enum CompactSystemStatusOption: String, Codable, Sendable {
    case battery
    case cpu
    case memory
    case network
    case time
    case custom
}

/// Moss 设置（从 Model 模块引入）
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

/// 键盘触发模式（从 Model 模块引入）
enum KeyboardTriggerMode: String, Codable, Sendable {
    case disabled
    case functionKey
    case optionKey
}

/// 键盘触发时机（从 Model 模块引入）
enum KeyboardTriggerTiming: String, Codable, Sendable {
    case default
    case short
    case long
}

/// Agent 审批策略（从 Agent 模块引入）
enum AgentApprovalPolicy: String, Codable, Sendable {
    case requireForAnySideEffect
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

// MARK: - 辅助类型

/// Dynamic Notch（从 DynamicNotchKit 引入）
struct DynamicNotch {
    var isExpanded: Bool
    var content: AnyView?
    
    func expand()
    func collapse()
}
