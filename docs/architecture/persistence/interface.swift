// Persistence 模块接口定义
// 本文件使用 Swift 接口风格描述 Persistence 模块的公开 API

import Foundation
import SQLite3

// MARK: - SQLitePersistence

/// SQLite 持久化操作，提供底层数据库操作
/// 
/// 职责：
/// - 封装 sqlite3 C API
/// - 提供 CRUD 操作
/// - 事务管理
/// - Schema 迁移
/// - 错误处理
/// 
/// 设计决策：
/// - 使用 sqlite3 C API，无外部依赖
/// - WAL 模式提高并发性能
/// - 自动迁移支持
/// - 事务保证数据一致性
enum SQLitePersistence {
    /// 使用数据库执行操作
    /// - Parameter operation: 数据库操作闭包
    /// - Returns: 操作结果
    /// - Throws: SQLitePersistenceError
    static func withDatabase<T>(_ operation: (OpaquePointer) throws -> T) throws -> T
    
    /// 确保数据库就绪
    /// - Throws: SQLitePersistenceError
    static func ensureReady() throws
    
    /// 执行 SQL 语句
    /// - Parameters:
    ///   - db: 数据库句柄
    ///   - sql: SQL 语句
    /// - Throws: SQLitePersistenceError
    static func execute(db: OpaquePointer, sql: String) throws
    
    /// 开始事务
    /// - Parameter db: 数据库句柄
    /// - Throws: SQLitePersistenceError
    static func beginTransaction(db: OpaquePointer) throws
    
    /// 提交事务
    /// - Parameter db: 数据库句柄
    /// - Throws: SQLitePersistenceError
    static func commitTransaction(db: OpaquePointer) throws
    
    /// 回滚事务
    /// - Parameter db: 数据库句柄
    static func rollbackTransaction(db: OpaquePointer) throws
    
    /// 准备 SQL 语句
    /// - Parameters:
    ///   - db: 数据库句柄
    ///   - sql: SQL 语句
    /// - Returns: 准备好的语句句柄
    /// - Throws: SQLitePersistenceError
    static func prepare(db: OpaquePointer, sql: String) throws -> OpaquePointer
    
    /// 执行语句直到完成
    /// - Parameters:
    ///   - statement: 语句句柄
    ///   - db: 数据库句柄
    /// - Throws: SQLitePersistenceError
    static func stepDone(statement: OpaquePointer, db: OpaquePointer) throws
    
    /// 绑定文本参数
    /// - Parameters:
    ///   - value: 文本值
    ///   - index: 参数索引（从 1 开始）
    ///   - statement: 语句句柄
    ///   - db: 数据库句柄
    /// - Throws: SQLitePersistenceError
    static func bindText(_ value: String, at index: Int32, to statement: OpaquePointer, db: OpaquePointer) throws
    
    /// 绑定可选文本参数
    /// - Parameters:
    ///   - value: 可选文本值
    ///   - index: 参数索引（从 1 开始）
    ///   - statement: 语句句柄
    ///   - db: 数据库句柄
    /// - Throws: SQLitePersistenceError
    static func bindOptionalText(_ value: String?, at index: Int32, to statement: OpaquePointer, db: OpaquePointer) throws
    
    /// 绑定整数参数
    /// - Parameters:
    ///   - value: 整数值
    ///   - index: 参数索引（从 1 开始）
    ///   - statement: 语句句柄
    ///   - db: 数据库句柄
    /// - Throws: SQLitePersistenceError
    static func bindInt(_ value: Int, at index: Int32, to statement: OpaquePointer, db: OpaquePointer) throws
    
    /// 绑定可选整数参数
    /// - Parameters:
    ///   - value: 可选整数值
    ///   - index: 参数索引（从 1 开始）
    ///   - statement: 语句句柄
    ///   - db: 数据库句柄
    /// - Throws: SQLitePersistenceError
    static func bindOptionalInt(_ value: Int?, at index: Int32, to statement: OpaquePointer, db: OpaquePointer) throws
    
    /// 绑定浮点数参数
    /// - Parameters:
    ///   - value: 浮点数值
    ///   - index: 参数索引（从 1 开始）
    ///   - statement: 语句句柄
    ///   - db: 数据库句柄
    /// - Throws: SQLitePersistenceError
    static func bindDouble(_ value: Double, at index: Int32, to statement: OpaquePointer, db: OpaquePointer) throws
    
    /// 读取可选文本列
    /// - Parameters:
    ///   - statement: 语句句柄
    ///   - index: 列索引（从 0 开始）
    /// - Returns: 可选文本值
    static func optionalText(from statement: OpaquePointer, at index: Int32) -> String?
    
    /// 读取必需文本列
    /// - Parameters:
    ///   - statement: 语句句柄
    ///   - index: 列索引（从 0 开始）
    /// - Returns: 文本值
    static func requiredText(from statement: OpaquePointer, at index: Int32, db: OpaquePointer) throws -> String
    
    /// 获取数据库错误消息
    /// - Parameter db: 数据库句柄
    /// - Returns: 错误消息
    static func databaseErrorMessage(_ db: OpaquePointer?) -> String
}

// MARK: - SQLiteConfigurationStore

/// SQLite 配置存储，管理配置持久化
/// 
/// 职责：
/// - 加载和保存配置
/// - 管理提供商列表
/// - 管理应用设置
/// - 事务保证
class SQLiteConfigurationStore {
    /// 初始化配置存储
    init()
    
    /// 加载或创建配置
    /// - Returns: Moss 配置
    /// - Throws: SQLitePersistenceError
    func loadOrCreate() throws -> MossConfiguration
    
    /// 保存配置
    /// - Parameter configuration: Moss 配置
    /// - Throws: SQLitePersistenceError
    func save(_ configuration: MossConfiguration) throws
    
    /// 添加提供商
    /// - Parameter provider: 提供商
    /// - Throws: SQLitePersistenceError
    func addProvider(_ provider: Provider) throws
    
    /// 更新提供商
    /// - Parameter provider: 提供商
    /// - Throws: SQLitePersistenceError
    func updateProvider(_ provider: Provider) throws
    
    /// 删除提供商
    /// - Parameter provider: 提供商
    /// - Throws: SQLitePersistenceError
    func deleteProvider(_ provider: Provider) throws
    
    /// 设置当前提供商
    /// - Parameter provider: 提供商
    /// - Throws: SQLitePersistenceError
    func setCurrentProvider(_ provider: Provider) throws
    
    /// 加载设置
    /// - Returns: Moss 设置
    /// - Throws: SQLitePersistenceError
    func loadSettings() throws -> MossSettings
    
    /// 保存设置
    /// - Parameter settings: Moss 设置
    /// - Throws: SQLitePersistenceError
    func saveSettings(_ settings: MossSettings) throws
}

// MARK: - ConversationStore

/// 会话日志，管理对话历史持久化
/// 
/// 职责：
/// - 保存对话轮次
/// - 加载对话轮次
/// - 按会话查询
/// - 按时间排序
class ConversationStore {
    /// 共享实例
    static let shared: ConversationStore
    
    /// 初始化会话日志
    private init()
    
    /// 保存对话轮次
    /// - Parameter turn: 对话轮次
    /// - Throws: SQLitePersistenceError
    func saveTurn(_ turn: ConversationTurn) async throws
    
    /// 加载对话轮次
    /// - Parameters:
    ///   - limit: 限制数量
    ///   - offset: 偏移量
    /// - Returns: 对话轮次列表
    /// - Throws: SQLitePersistenceError
    func loadTurns(limit: Int? = nil, offset: Int = 0) async throws -> [ConversationTurn]
    
    /// 按会话加载对话轮次
    /// - Parameter sessionID: 会话 ID
    /// - Returns: 对话轮次列表
    /// - Throws: SQLitePersistenceError
    func loadTurnsBySession(sessionID: UUID) async throws -> [ConversationTurn]
    
    /// 删除对话轮次
    /// - Parameter id: 轮次 ID
    /// - Throws: SQLitePersistenceError
    func deleteTurn(id: UUID) async throws
    
    /// 删除会话
    /// - Parameter sessionID: 会话 ID
    /// - Throws: SQLitePersistenceError
    func deleteSession(sessionID: UUID) async throws
    
    /// 加载会话列表
    /// - Parameters:
    ///   - limit: 限制数量
    /// - Returns: 会话列表
    /// - Throws: SQLitePersistenceError
    func loadSessions(limit: Int? = nil) async throws -> [Session]
}

// MARK: - 数据类型

/// Moss 配置
struct MossConfiguration: Codable {
    var providers: [Provider]
    var settings: MossSettings
    var currentProviderID: String?
    
    /// 当前提供商
    var currentProvider: Provider? {
        guard let currentProviderID else { return nil }
        return providers.first { $0.id == currentProviderID }
    }
}

/// 提供商
struct Provider: Identifiable, Codable {
    let id: String
    let name: String
    let baseURL: String
    let envAPIKey: String
    let modelID: String
    var isCurrent: Bool
}

/// Moss 设置
struct MossSettings: Codable {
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
    var updatedAt: Date
}

/// 会话
struct Session: Identifiable, Codable {
    let id: UUID
    let startedAt: Date
    let lastActivityAt: Date
}

/// 对话轮次（从 Agent 模块引入）
struct ConversationTurn: Identifiable, Codable, Sendable {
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

/// 紧凑系统状态选项（从 Model 模块引入）
enum CompactSystemStatusOption: String, Codable, Sendable {
    case battery
    case cpu
    case memory
    case network
    case time
    case custom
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

// MARK: - 错误类型

/// SQLite 持久化错误
enum SQLitePersistenceError: LocalizedError {
    case openDatabase(String)
    case execute(String)
    case prepare(String)
    case step(String)
    case bind(String)
    
    var errorDescription: String?
}

// MARK: - 路径工具

/// Moss 路径工具
enum MossPaths {
    /// 根目录
    static var rootDirectory: URL
    
    /// 数据库文件
    static var databaseFile: URL
}
