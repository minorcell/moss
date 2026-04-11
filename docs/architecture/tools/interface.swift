// Tools 模块接口定义
// 本文件使用 Swift 接口风格描述 Tools 模块的公开 API

import Foundation

// MARK: - ShellTool

/// Shell 工具，执行 Shell 命令
/// 
/// 职责：
/// - 执行任意 Shell 命令
/// - 捕获 stdout 和 stderr
/// - 超时保护
/// 
/// 副作用级别：externalAction（必须审批）
struct ShellTool: AgentTool {
    /// 子进程管理器
    let subprocessSupervisor: SubprocessSupervisor
    
    /// 工具定义
    var definition: AgentToolDefinition {
        AgentToolDefinition(
            name: "shell",
            summary: "执行 Shell 命令",
            sideEffectLevel: .externalAction,
            inputSchema: JSONValue.object([
                "command": .string(description: "要执行的 Shell 命令")
            ])
        )
    }
    
    /// 初始化 Shell 工具
    /// - Parameter subprocessSupervisor: 子进程管理器
    init(subprocessSupervisor: SubprocessSupervisor)
    
    /// 执行工具
    /// - Parameter arguments: 工具参数
    /// - Returns: 执行结果
    /// - Throws: AgentToolError
    func execute(arguments: [String: String]) async throws -> AgentToolExecutionResult
}

// MARK: - AppleScriptTool

/// AppleScript 工具，执行 AppleScript 脚本
/// 
/// 职责：
/// - 支持 AppleScript 和 JXA
/// - 捕获执行结果
/// - 超时保护
/// 
/// 副作用级别：externalAction（必须审批）
struct AppleScriptTool: AgentTool {
    /// 子进程管理器
    let subprocessSupervisor: SubprocessSupervisor
    
    /// 工具定义
    var definition: AgentToolDefinition {
        AgentToolDefinition(
            name: "applescript",
            summary: "执行 AppleScript 脚本",
            sideEffectLevel: .externalAction,
            inputSchema: JSONValue.object([
                "script": .string(description: "AppleScript 脚本内容"),
                "language": .string(description: "脚本语言（AppleScript 或 JavaScript）")
            ])
        )
    }
    
    /// 初始化 AppleScript 工具
    /// - Parameter subprocessSupervisor: 子进程管理器
    init(subprocessSupervisor: SubprocessSupervisor)
    
    /// 执行工具
    /// - Parameter arguments: 工具参数
    /// - Returns: 执行结果
    /// - Throws: AgentToolError
    func execute(arguments: [String: String]) async throws -> AgentToolExecutionResult
}

// MARK: - ShortcutTool

/// 快捷指令工具，触发 macOS 快捷指令
/// 
/// 职责：
/// - 通过快捷指令名称触发
/// - 支持传递输入参数
/// - 捕获执行结果
/// - 超时保护
/// 
/// 副作用级别：externalAction（必须审批）
struct ShortcutTool: AgentTool {
    /// 子进程管理器
    let subprocessSupervisor: SubprocessSupervisor
    
    /// 工具定义
    var definition: AgentToolDefinition {
        AgentToolDefinition(
            name: "shortcut",
            summary: "触发 macOS 快捷指令",
            sideEffectLevel: .externalAction,
            inputSchema: JSONValue.object([
                "name": .string(description: "快捷指令名称"),
                "input": .string(description: "输入参数（可选）")
            ])
        )
    }
    
    /// 初始化快捷指令工具
    /// - Parameter subprocessSupervisor: 子进程管理器
    init(subprocessSupervisor: SubprocessSupervisor)
    
    /// 执行工具
    /// - Parameter arguments: 工具参数
    /// - Returns: 执行结果
    /// - Throws: AgentToolError
    func execute(arguments: [String: String]) async throws -> AgentToolExecutionResult
}

// MARK: - DefaultToolRegistryFactory

/// 默认工具注册表工厂
/// 
/// 职责：
/// - 创建默认工具注册表
/// - 注册所有内置工具
struct DefaultToolRegistryFactory {
    /// 创建默认工具注册表
    /// - Parameter subprocessSupervisor: 子进程管理器
    /// - Returns: 工具注册表
    static func makeDefaultRegistry(
        subprocessSupervisor: SubprocessSupervisor
    ) -> ToolRegistry
}

// MARK: - 协议定义

/// 工具协议（从 Agent 模块引入）
protocol AgentTool: Sendable {
    var definition: AgentToolDefinition { get }
    func execute(arguments: [String: String]) async throws -> AgentToolExecutionResult
}

// MARK: - 数据类型

/// 工具定义（从 Agent 模块引入）
struct AgentToolDefinition: Sendable {
    let name: String
    let summary: String
    let sideEffectLevel: AgentSideEffectLevel
    let inputSchema: JSONValue
}

/// 工具执行结果（从 Agent 模块引入）
struct AgentToolExecutionResult: Sendable {
    let summary: String
    let rawOutput: String?
}

/// 工具错误（从 Agent 模块引入）
enum AgentToolError: LocalizedError {
    case notFound(String)
    case invalidArguments(String)
}

/// 副作用级别（从 Agent 模块引入）
enum AgentSideEffectLevel: String, Codable, Sendable {
    case readOnly
    case localWrite
    case externalAction
}

/// JSON 值类型
struct JSONValue: Sendable {
    static func object(_ properties: [String: JSONValue]) -> JSONValue
    static func string(description: String) -> JSONValue
    static func array(_ items: [JSONValue]) -> JSONValue
    static func bool(_ value: Bool) -> JSONValue
    static func number(_ value: Double) -> JSONValue
    static func null() -> JSONValue
}

// MARK: - 辅助类型

/// 子进程管理器（从 Process 模块引入）
actor SubprocessSupervisor {
    init()
    func run(_ request: SubprocessRequest) async throws -> CommandResult
    func start(_ request: SubprocessRequest, onTermination: ...) async throws -> SubprocessHandle
    func terminate(handle: SubprocessHandle, policy: ...) async
    func terminate(scope: SubprocessScope, policy: ...) async
    func terminateAll(policy: ...) async
}

/// 子进程请求
struct SubprocessRequest: Sendable {
    let executable: String
    let arguments: [String]
    let scope: SubprocessScope
    let captureOutput: Bool
    let createSeparateProcessGroup: Bool
}

/// 子进程作用域
enum SubprocessScope: String, Sendable {
    case toolExecution
    case voicePlayback
    case custom(String)
}

/// 子进程句柄
struct SubprocessHandle: Sendable {
    let id: UUID
}

/// 命令结果
struct CommandResult: Sendable {
    let exitCode: Int
    let stdout: String
    let stderr: String
}

/// 子进程终止策略
enum SubprocessTerminationPolicy: Sendable {
    case immediateKill
    case termThenKill(grace: Duration)
}
