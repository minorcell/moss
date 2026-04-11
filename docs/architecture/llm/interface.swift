// LLM 模块接口定义
// 本文件使用 Swift 接口风格描述 LLM 模块的公开 API

import Foundation

// MARK: - LLMClient

/// LLM API 客户端，负责与大语言模型 API 进行通信
/// 
/// 职责：
/// - 管理 LLM API 连接和认证
/// - 发送请求到 LLM 服务
/// - 处理流式响应
/// - 解析和转换 API 响应
/// - 支持工具调用
/// 
/// 设计决策：
/// - 使用 Actor 确保并发安全
/// - 支持流式和非流式两种模式
/// - 自动降级：Chat Completions 失败时尝试 Responses API
/// - 工具调用支持
/// - 超时处理
actor LLMClient {
    /// LLM 配置
    private let configuration: LLMConfiguration
    
    /// URLSession 实例
    private let session: URLSession
    
    /// 初始化 LLM 客户端
    /// - Parameters:
    ///   - configuration: LLM 配置
    ///   - session: URLSession 实例，默认使用 shared
    init(
        configuration: LLMConfiguration,
        session: URLSession = .shared
    )
    
    /// 创建默认 LLM 客户端
    /// 
    /// 从环境变量和配置存储加载配置，自动初始化客户端
    /// 
    /// - Parameters:
    ///   - environment: 环境变量字典
    ///   - configurationStore: 配置存储
    /// - Returns: LLM 客户端实例，配置加载失败返回 nil
    static func makeDefault(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        configurationStore: SQLiteConfigurationStore = .init()
    ) -> LLMClient?
    
    /// 流式回复（仅文本，无工具调用）
    /// 
    /// 用于简单的文本生成场景
    /// 
    /// - Parameters:
    ///   - messages: 消息历史
    ///   - onDelta: 流式增量回调
    /// - Throws: LLMClientError
    func streamReply(
        messages: [ChatCompletionsMessageRequest],
        onDelta: @Sendable @escaping (String) async -> Void
    ) async throws
    
    /// 完成 Agent 步骤（非流式）
    /// 
    /// 实现 AgentStepCompleting 协议，一次性获取完整响应
    /// 
    /// - Parameters:
    ///   - messages: 消息历史
    ///   - tools: 可用工具定义
    /// - Returns: LLM 完成结果
    /// - Throws: LLMClientError
    func completeAgentStep(
        messages: [ChatCompletionsMessageRequest],
        tools: [AgentToolDefinition]
    ) async throws -> AgentLLMCompletion
    
    /// 流式完成 Agent 步骤
    /// 
    /// 实现 AgentStepCompleting 协议，流式获取响应
    /// 
    /// - Parameters:
    ///   - messages: 消息历史
    ///   - tools: 可用工具定义
    ///   - onDelta: 流式增量回调
    /// - Returns: LLM 完成结果
    /// - Throws: LLMClientError
    func streamAgentStep(
        messages: [ChatCompletionsMessageRequest],
        tools: [AgentToolDefinition],
        onDelta: @Sendable @escaping (String) async -> Void
    ) async throws -> AgentLLMCompletion
}

// MARK: - LLMConfiguration

/// LLM 配置，包含提供商信息和认证信息
/// 
/// 职责：
/// - 存储 LLM 提供商配置
/// - 从环境变量和配置存储加载
/// 
/// 设计决策：
/// - 配置来源：SQLiteConfigurationStore + 环境变量
/// - API 密钥从环境变量读取，不硬编码
struct LLMConfiguration: Sendable {
    /// 提供商 ID
    let providerID: String
    
    /// 提供商名称
    let providerName: String
    
    /// 环境变量 API 密钥名称
    let envAPIKey: String
    
    /// API 基础 URL
    let baseURL: URL
    
    /// 模型 ID
    let model: String
    
    /// API 密钥
    let apiKey: String
    
    /// 加载配置
    /// 
    /// 从 SQLiteConfigurationStore 加载提供商信息，
    /// 从环境变量读取 API 密钥
    /// 
    /// - Parameters:
    ///   - environment: 环境变量字典
    ///   - configurationStore: 配置存储
    /// - Returns: LLM 配置，加载失败返回 nil
    static func load(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        configurationStore: SQLiteConfigurationStore = .init()
    ) -> LLMConfiguration?
}

// MARK: - 数据类型

/// Chat Completions 请求
struct ChatCompletionsRequest: Encodable, Sendable {
    let model: String
    let messages: [ChatCompletionsMessageRequest]
    let tools: [ChatCompletionsToolDefinitionRequest]?
    let stream: Bool?
}

/// Chat Completions 消息请求
struct ChatCompletionsMessageRequest: Encodable, Sendable {
    let role: String
    let content: String?
    let name: String?
    let toolCallID: String?
    let toolCalls: [ChatCompletionsToolCallRequest]?
}

/// Chat Completions 工具定义请求
struct ChatCompletionsToolDefinitionRequest: Encodable, Sendable {
    let type: String
    let function: ChatCompletionsFunctionDefinitionRequest
}

/// Chat Completions 函数定义请求
struct ChatCompletionsFunctionDefinitionRequest: Encodable, Sendable {
    let name: String
    let description: String
    let parameters: JSONValue
}

/// Chat Completions 工具调用请求
struct ChatCompletionsToolCallRequest: Encodable, Sendable {
    let id: String
    let type: String
    let function: ChatCompletionsFunctionCallRequest
}

/// Chat Completions 函数调用请求
struct ChatCompletionsFunctionCallRequest: Encodable, Sendable {
    let name: String
    let arguments: String
}

/// Chat Completions 响应
struct ChatCompletionsResponse: Decodable, Sendable {
    let choices: [ChatCompletionsChoice]
    
    /// 提取文本
    var extractedText: String?
}

/// Chat Completions 选择
struct ChatCompletionsChoice: Decodable, Sendable {
    let message: ChatCompletionsMessage
    let finishReason: String?
}

/// Chat Completions 消息
struct ChatCompletionsMessage: Decodable, Sendable {
    let role: String?
    let content: ChatCompletionsContent?
    let toolCalls: [ChatCompletionsToolCall]?
}

/// Chat Completions 工具调用
struct ChatCompletionsToolCall: Decodable, Sendable {
    let id: String?
    let type: String?
    let function: ChatCompletionsFunctionCall
}

/// Chat Completions 函数调用
struct ChatCompletionsFunctionCall: Decodable, Sendable {
    let name: String
    let arguments: String
}

/// Chat Completions 内容
enum ChatCompletionsContent: Decodable, Sendable {
    case plainText(String)
    case richText([ChatCompletionsContentPart])
    
    /// 提取文本值
    var textValue: String?
}

/// Chat Completions 内容部分
struct ChatCompletionsContentPart: Decodable, Sendable {
    let type: String?
    let text: String?
}

/// Chat Completions 流式数据块
struct ChatCompletionsStreamChunk: Decodable, Sendable {
    let choices: [ChatCompletionsStreamChoice]
}

/// Chat Completions 流式选择
struct ChatCompletionsStreamChoice: Decodable, Sendable {
    let delta: ChatCompletionsStreamDelta
}

/// Chat Completions 流式增量
struct ChatCompletionsStreamDelta: Decodable, Sendable {
    let content: ChatCompletionsDeltaContent?
    let toolCalls: [ChatCompletionsStreamToolCallDelta]?
}

/// Chat Completions 流式工具调用增量
struct ChatCompletionsStreamToolCallDelta: Decodable, Sendable {
    let index: Int
    let id: String?
    let function: ChatCompletionsStreamFunctionDelta?
}

/// Chat Completions 流式函数增量
struct ChatCompletionsStreamFunctionDelta: Decodable, Sendable {
    let name: String?
    let arguments: String?
}

/// Chat Completions 流式内容增量
enum ChatCompletionsDeltaContent: Decodable, Sendable {
    case plainText(String)
    case richText([ChatCompletionsContentPart])
    
    /// 提取文本值
    var textValue: String?
}

/// Responses API 请求
struct ResponsesAPIRequest: Encodable, Sendable {
    let model: String
    let input: String
    let stream: Bool?
}

/// Responses API 流式事件
struct ResponsesStreamEvent: Decodable, Sendable {
    let type: String?
    let delta: String?
    let text: String?
    let status: String?
    let outputText: String?
    let toolName: String?
    let arguments: String?
    let result: String?
    let response: ResponsesAPIResponse?
}

/// Responses API 响应
struct ResponsesAPIResponse: Decodable, Sendable {
    // 定义在实现中
}

/// LLM 客户端错误
enum LLMClientError: LocalizedError {
    case invalidResponse                    // 无效的响应格式
    case nonSuccessfulHTTPStatus(Int, String) // HTTP 错误状态
    case emptyModelResponse                  // 空响应
    case decodingFailure(String)             // 解码失败
    
    var errorDescription: String?
}

// MARK: - 辅助类型

/// JSON 值类型
/// 
/// 用于表示 JSON Schema 和工具参数
struct JSONValue: Sendable {
    // 定义在实现中
}

/// Agent 工具定义（从 Agent 模块引入）
struct AgentToolDefinition: Sendable {
    let name: String
    let summary: String
    let sideEffectLevel: AgentSideEffectLevel
    let inputSchema: JSONValue
}

/// Agent 副作用级别（从 Agent 模块引入）
enum AgentSideEffectLevel: String, Codable, Sendable {
    case readOnly
    case localWrite
    case externalAction
}

/// Agent LLM 完成结果（从 Agent 模块引入）
struct AgentLLMCompletion: Sendable {
    let assistantText: String?
    let toolCalls: [AgentToolCall]
}

/// Agent 工具调用（从 Agent 模块引入）
struct AgentToolCall: Sendable {
    let id: String
    let name: String
    let arguments: [String: String]
    let argumentsJSON: String
}

/// SQLite 配置存储（从 Persistence 模块引入）
class SQLiteConfigurationStore {
    init()
    func loadOrCreate() throws -> MossConfiguration
}

/// Moss 配置（从 Persistence 模块引入）
struct MossConfiguration {
    var currentProvider: Provider?
}

/// 提供商（从 Persistence 模块引入）
struct Provider {
    let id: String
    let name: String
    let baseURL: String
    let envAPIKey: String
    let modelID: String
}
