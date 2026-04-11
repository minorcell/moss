// Agent 模块接口定义
// 本文件使用 Swift 接口风格描述 Agent 模块的公开 API

import Foundation

// MARK: - AgentOrchestrator

/// Agent 任务编排器，负责管理 Agent 的完整执行流程
/// 
/// 职责：
/// - 实现 ReAct 循环（Reasoning + Acting）
/// - 协调 LLM 调用和工具执行
/// - 处理用户审批流程
/// - 生成执行事件流
/// 
/// 设计决策：
/// - 使用 Actor 确保并发安全
/// - 支持流式 LLM 响应
/// - 可配置的超时和步数限制
/// - 集成审批策略
actor AgentOrchestrator {
    /// 事件回调类型
    typealias EventSink = @Sendable (AgentOrchestratorEvent) async -> Void
    
    /// 审批请求回调类型
    typealias ApprovalRequester = @Sendable (AgentPendingApproval) async -> Bool
    
    /// 初始化 Agent 编排器
    /// - Parameters:
    ///   - client: LLM 客户端，必须实现 AgentStepCompleting 协议
    ///   - systemPrompt: 系统提示词，定义 Agent 的行为和约束
    ///   - toolRegistry: 工具注册表，提供可用工具
    ///   - configuration: 运行时配置，包括最大步数、超时、审批策略
    init(
        client: any AgentStepCompleting,
        systemPrompt: String,
        toolRegistry: ToolRegistry,
        configuration: AgentRuntimeConfiguration
    )
    
    /// 运行 Agent 任务
    /// 
    /// 执行 ReAct 循环，直到完成、失败、取消或达到最大步数
    /// 
    /// - Parameters:
    ///   - taskID: 任务唯一标识
    ///   - goal: 任务目标，用户输入的自然语言描述
    ///   - conversationContext: 对话上下文，历史消息
    ///   - onEvent: 事件回调，实时通知执行状态
    ///   - requestApproval: 审批请求回调，同步等待用户决定
    /// - Returns: 任务执行结果
    func runTask(
        taskID: UUID,
        goal: String,
        conversationContext: [ChatCompletionsMessageRequest],
        onEvent: @escaping EventSink,
        requestApproval: ApprovalRequester
    ) async -> AgentRunOutcome
}

// MARK: - AgentStateMachine

/// Agent 状态机，管理运行状态转换
/// 
/// 职责：
/// - 维护当前运行状态
/// - 确保状态转换的合法性
/// - 提供状态重置功能
/// 
/// 设计决策：
/// - 使用状态机模式，明确状态转换规则
/// - 防止非法状态转换
/// - 状态可序列化，支持持久化
struct AgentStateMachine: Sendable {
    /// 当前状态
    private(set) var state: AgentRunState
    
    /// 初始化状态机
    /// - Parameter state: 初始状态，默认为 idle
    init(state: AgentRunState = .idle)
    
    /// 转换到目标状态
    /// 
    /// 检查状态转换是否合法，如果合法则执行转换
    /// 
    /// - Parameter target: 目标状态
    /// - Returns: 转换是否成功
    mutating func transition(to target: AgentRunState) -> Bool
    
    /// 重置状态机到 idle
    mutating func reset()
}

// MARK: - ToolRegistry

/// 工具注册表，管理可用工具
/// 
/// 职责：
/// - 注册和管理可用工具
/// - 提供工具定义查询
/// - 查询工具副作用级别
/// - 执行工具调用
/// 
/// 设计决策：
/// - 使用 Actor 确保并发安全
/// - 支持动态注册工具
/// - 统一的工具执行接口
actor ToolRegistry {
    /// 初始化工具注册表
    /// - Parameter tools: 初始工具列表
    init(tools: [any AgentTool] = [])
    
    /// 注册新工具
    /// 
    /// 如果工具名称已存在，将覆盖之前的工具
    /// 
    /// - Parameter tool: 要注册的工具
    func register(_ tool: any AgentTool)
    
    /// 获取所有工具定义
    /// 
    /// 返回所有已注册工具的定义，按名称排序
    /// 
    /// - Returns: 工具定义列表
    func allDefinitions() -> [AgentToolDefinition]
    
    /// 查询工具的副作用级别
    /// 
    /// - Parameter toolName: 工具名称
    /// - Returns: 副作用级别，如果工具不存在返回 nil
    func sideEffectLevel(for toolName: String) -> AgentSideEffectLevel?
    
    /// 执行工具调用
    /// 
    /// 根据工具名称查找工具，执行调用
    /// 
    /// - Parameter call: 工具调用
    /// - Returns: 工具执行结果
    /// - Throws: AgentToolError（工具不存在、参数无效等）
    func execute(call: AgentToolCall) async throws -> AgentToolExecutionResult
}

// MARK: - AgentTool

/// 工具协议，定义工具的标准接口
/// 
/// 所有工具必须实现此协议，包括 ShellTool、AppleScriptTool、ShortcutTool 等
/// 
/// 设计决策：
/// - 协议而非抽象类，支持值类型
/// - 使用 Sendable 确保线程安全
/// - 定义统一执行接口
protocol AgentTool: Sendable {
    /// 工具定义，包含名称、描述、副作用级别和输入模式
    var definition: AgentToolDefinition { get }
    
    /// 执行工具
    /// 
    /// - Parameter arguments: 工具参数，键值对形式
    /// - Returns: 执行结果
    /// - Throws: 执行错误
    func execute(arguments: [String: String]) async throws -> AgentToolExecutionResult
}

// MARK: - AgentStepCompleting

/// LLM 步骤完成协议，定义 LLM 客户端需要实现的接口
/// 
/// 设计决策：
/// - 协议而非具体实现，支持多种 LLM 提供商
/// - 支持流式和非流式两种模式
/// - 使用 Sendable 确保线程安全
protocol AgentStepCompleting: Sendable {
    /// 完成 Agent 步骤（非流式）
    /// 
    /// 一次性获取完整的 LLM 响应
    /// 
    /// - Parameters:
    ///   - messages: 消息历史
    ///   - tools: 可用工具定义
    /// - Returns: LLM 完成结果
    /// - Throws: LLM 错误
    func completeAgentStep(
        messages: [ChatCompletionsMessageRequest],
        tools: [AgentToolDefinition]
    ) async throws -> AgentLLMCompletion
    
    /// 流式完成 Agent 步骤
    /// 
    /// 流式获取 LLM 响应，通过回调实时返回增量
    /// 
    /// - Parameters:
    ///   - messages: 消息历史
    ///   - tools: 可用工具定义
    ///   - onDelta: 流式增量回调
    /// - Returns: LLM 完成结果
    /// - Throws: LLM 错误
    func streamAgentStep(
        messages: [ChatCompletionsMessageRequest],
        tools: [AgentToolDefinition],
        onDelta: @Sendable @escaping (String) async -> Void
    ) async throws -> AgentLLMCompletion
}

// MARK: - 数据类型

/// Agent 运行状态
enum AgentRunState: String, Codable, Sendable {
    case idle                  // 空闲
    case planning              // 规划中（调用 LLM）
    case executing             // 执行工具中
    case waitingApproval       // 等待用户审批
    case completed             // 任务完成
    case failed                // 任务失败
    case cancelled             // 任务取消
}

/// Agent 步骤类型
enum AgentStepKind: String, Codable, Sendable {
    case planning              // 规划步骤
    case reasoning             // 推理步骤（LLM 输出的文本）
    case toolCall              // 工具调用
    case toolResult            // 工具结果
    case status                // 状态更新
    case final                 // 最终结果
}

/// Agent 步骤状态
enum AgentStepStatus: String, Codable, Sendable {
    case pending               // 待处理
    case running               // 运行中
    case completed             // 已完成
    case failed                // 失败
    case blocked               // 阻塞
}

/// 工具副作用级别
/// 
/// 定义工具执行对系统的影响程度，用于审批策略
enum AgentSideEffectLevel: String, Codable, Sendable {
    case readOnly              // 只读操作（如读取文件）
    case localWrite            // 本地写入（如写入文件）
    case externalAction        // 外部操作（如执行命令、发送网络请求）
}

/// 审批策略
/// 
/// 定义何时需要用户审批
enum AgentApprovalPolicy: String, Codable, Sendable {
    case requireForAnySideEffect  // 任何副作用都需要审批
    
    /// 显示名称
    var displayName: String {
        switch self {
        case .requireForAnySideEffect:
            return "Require Approval For Side Effects"
        }
    }
}

/// Agent 步骤记录
/// 
/// 记录执行过程中的每个步骤，用于 UI 展示和调试
struct AgentStepRecord: Identifiable, Codable, Sendable {
    let id: UUID
    let index: Int                    // 步骤序号
    let kind: AgentStepKind           // 步骤类型
    let status: AgentStepStatus       // 步骤状态
    let title: String                 // 步骤标题
    let detail: String                // 步骤详情
    let createdAt: Date               // 创建时间
}

/// 对话轮次（任务记录）
/// 
/// 记录一次完整的对话轮次，包括用户目标、执行步骤和结果
struct ConversationTurn: Identifiable, Sendable {
    let id: UUID
    let sessionID: UUID               // 所属会话 ID
    let goal: String                  // 用户目标
    let startedAt: Date               // 开始时间
    var completedAt: Date?            // 完成时间
    var runState: AgentRunState       // 运行状态
    var finalMessage: String?         // 最终消息
    var failureMessage: String?       // 失败消息
    var steps: [AgentStepRecord]      // 执行步骤
}

/// 工具定义
/// 
/// 描述工具的元数据，用于 LLM 理解工具功能
struct AgentToolDefinition: Sendable {
    let name: String                  // 工具名称
    let summary: String                // 工具描述
    let sideEffectLevel: AgentSideEffectLevel  // 副作用级别
    let inputSchema: JSONValue        // 输入参数模式（JSON Schema）
}

/// 工具调用
/// 
/// 表示一次具体的工具调用请求
struct AgentToolCall: Sendable {
    let id: String                    // 调用 ID
    let name: String                  // 工具名称
    let arguments: [String: String]   // 参数（键值对）
    let argumentsJSON: String         // 参数 JSON 字符串
    
    /// 参数摘要，用于 UI 展示
    var argumentsSummary: String
}

/// 工具执行结果
/// 
/// 工具执行后的返回结果
struct AgentToolExecutionResult: Sendable {
    let summary: String               // 结果摘要
    let rawOutput: String?             // 原始输出
}

/// 待审批的工具调用
/// 
/// 当工具调用需要用户审批时，创建此结构并传递给 UI
struct AgentPendingApproval: Identifiable, Sendable {
    let id: UUID
    let taskID: UUID                  // 所属任务 ID
    let call: AgentToolCall           // 工具调用
    let sideEffectLevel: AgentSideEffectLevel  // 副作用级别
    let summary: String               // 审批摘要
    let requestedAt: Date             // 请求时间
}

/// Agent 运行结果
/// 
/// 任务执行完成后的最终结果
struct AgentRunOutcome: Sendable {
    let state: AgentRunState          // 最终状态
    let finalMessage: String?         // 最终消息
    let errorMessage: String?         // 错误消息
}

/// Agent 运行时配置
/// 
/// 配置 Agent 的运行参数
struct AgentRuntimeConfiguration: Sendable {
    let maxSteps: Int                // 最大步数
    let stepTimeoutSeconds: Int       // 每步超时秒数
    let approvalPolicy: AgentApprovalPolicy  // 审批策略
    
    static let `default`: AgentRuntimeConfiguration
    
    /// 限制后的最大步数（1-16）
    var clampedMaxSteps: Int
    
    /// 限制后的超时秒数（10-300）
    var clampedStepTimeoutSeconds: Int
}

/// Agent 编排器事件
/// 
/// 编排器通过事件流与外部通信
enum AgentOrchestratorEvent: Sendable {
    case stateChanged(AgentRunState, detail: String)
    case step(AgentStepRecord)
    case approvalRequested(AgentPendingApproval)
    case approvalResolved(approvalID: UUID, approved: Bool)
    case toolInvocation(
        call: AgentToolCall,
        sideEffectLevel: AgentSideEffectLevel,
        success: Bool,
        resultText: String?,
        errorText: String?,
        latencyMS: Int?
    )
    case streamingDelta(String)
    case completed(message: String)
    case failed(message: String)
}

/// LLM 完成结果
/// 
/// LLM 返回的完成结果
struct AgentLLMCompletion: Sendable {
    let assistantText: String?        // 助手文本
    let toolCalls: [AgentToolCall]   // 工具调用列表
}

/// 工具错误
/// 
/// 工具执行过程中的错误
enum AgentToolError: LocalizedError {
    case notFound(String)             // 工具不存在
    case invalidArguments(String)     // 参数无效
}

// MARK: - 辅助类型

/// JSON 值类型
/// 
/// 用于表示 JSON Schema 和工具参数
struct JSONValue: Sendable {
    // 定义在实现中
}

/// Chat Completions 消息请求
/// 
/// 用于与 LLM API 通信的消息格式
struct ChatCompletionsMessageRequest: Encodable, Sendable {
    let role: String
    let content: String?
    let name: String?
    let toolCallID: String?
    let toolCalls: [ChatCompletionsToolCallRequest]?
}
