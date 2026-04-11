// Process 模块接口定义
// 本文件使用 Swift 接口风格描述 Process 模块的公开 API

import Foundation
import Darwin

// MARK: - SubprocessSupervisor

/// 子进程管理器，负责子进程的生命周期管理
/// 
/// 职责：
/// - 启动和管理子进程
/// - 捕获 stdout 和 stderr
/// - 进程终止管理
/// - 进程组管理
/// - 超时保护
/// - 回调通知
/// 
/// 设计决策：
/// - 使用 Actor 确保并发安全
/// - 使用 SubprocessScope 区分不同类型的进程
/// - 支持优雅终止策略
/// - 支持同步和异步启动
actor SubprocessSupervisor {
    /// 同步运行子进程
    /// 
    /// 启动子进程并等待其完成，返回执行结果
    /// 
    /// - Parameter request: 子进程请求
    /// - Returns: 命令执行结果
    /// - Throws: 进程启动错误
    func run(_ request: SubprocessRequest) async throws -> CommandResult
    
    /// 异步启动子进程
    /// 
    /// 启动子进程并立即返回句柄，进程终止时通过回调通知
    /// 
    /// - Parameters:
    ///   - request: 子进程请求
    ///   - onTermination: 终止回调
    /// - Returns: 子进程句柄
    /// - Throws: 进程启动错误
    func start(
        _ request: SubprocessRequest,
        onTermination: (@Sendable (CommandResult) async -> Void)? = nil
    ) async throws -> SubprocessHandle
    
    /// 终止子进程
    /// 
    /// 根据句柄终止特定的子进程
    /// 
    /// - Parameters:
    ///   - handle: 子进程句柄
    ///   - policy: 终止策略
    func terminate(
        handle: SubprocessHandle,
        policy: SubprocessTerminationPolicy = .immediateKill
    ) async
    
    /// 按作用域终止子进程
    /// 
    /// 终止指定作用域的所有子进程
    /// 
    /// - Parameters:
    ///   - scope: 进程作用域
    ///   - policy: 终止策略
    func terminate(
        scope: SubprocessScope,
        policy: SubprocessTerminationPolicy = .immediateKill
    ) async
    
    /// 终止所有子进程
    /// 
    /// 终止所有正在运行的子进程
    /// 
    /// - Parameter policy: 终止策略
    func terminateAll(
        policy: SubprocessTerminationPolicy = .termThenKill(grace: .milliseconds(250))
    ) async
    
    /// 获取运行中的进程快照
    /// 
    /// 返回当前所有运行中进程的快照
    /// 
    /// - Returns: 运行进程快照列表
    func runningSnapshot() -> [RunningProcessSnapshot]
}

// MARK: - SubprocessRequest

/// 子进程请求，描述子进程的配置
struct SubprocessRequest: Sendable {
    /// 可执行文件路径
    let executable: String
    
    /// 命令行参数
    let arguments: [String]
    
    /// 进程作用域
    let scope: SubprocessScope
    
    /// 是否捕获输出
    let captureOutput: Bool
    
    /// 是否创建独立进程组
    let createSeparateProcessGroup: Bool
    
    /// 初始化子进程请求
    /// - Parameters:
    ///   - executable: 可执行文件路径
    ///   - arguments: 命令行参数
    ///   - scope: 进程作用域
    ///   - captureOutput: 是否捕获输出
    ///   - createSeparateProcessGroup: 是否创建独立进程组
    init(
        executable: String,
        arguments: [String],
        scope: SubprocessScope,
        captureOutput: Bool = true,
        createSeparateProcessGroup: Bool = false
    )
}

// MARK: - SubprocessHandle

/// 子进程句柄，用于标识和控制子进程
struct SubprocessHandle: Sendable {
    /// 唯一标识符
    let id: UUID
    
    /// 初始化子进程句柄
    /// - Parameter id: 唯一标识符
    init(id: UUID = UUID())
}

// MARK: - SubprocessScope

/// 子进程作用域，用于分类管理进程
enum SubprocessScope: String, Sendable {
    /// 工具执行
    case toolExecution
    
    /// 语音播放
    case voicePlayback
    
    /// 自定义作用域
    case custom(String)
}

// MARK: - SubprocessTerminationPolicy

/// 子进程终止策略
enum SubprocessTerminationPolicy: Sendable {
    /// 立即强制终止（SIGKILL）
    case immediateKill
    
    /// 先优雅终止后强制终止（SIGTERM -> 宽限期 -> SIGKILL）
    case termThenKill(grace: Duration)
}

// MARK: - CommandResult

/// 命令执行结果
struct CommandResult: Sendable {
    /// 退出码
    let exitCode: Int
    
    /// 标准输出
    let stdout: String
    
    /// 标准错误
    let stderr: String
    
    /// 初始化命令执行结果
    /// - Parameters:
    ///   - exitCode: 退出码
    ///   - stdout: 标准输出
    ///   - stderr: 标准错误
    init(exitCode: Int, stdout: String, stderr: String)
}

// MARK: - RunningProcessSnapshot

/// 运行进程快照
struct RunningProcessSnapshot: Identifiable, Sendable {
    /// 子进程句柄
    let handle: SubprocessHandle
    
    /// 进程标识符
    let processIdentifier: Int32
    
    /// 进程作用域
    let scope: SubprocessScope
    
    /// 可执行文件
    let executable: String
    
    /// 命令行参数
    let arguments: [String]
    
    /// 启动时间
    let startedAt: Date
}

// MARK: - 辅助类型

/// 命令运行协议（可选）
protocol CommandRunning {
    var executable: String { get }
    var arguments: [String] { get }
}

/// 命令结果协议（可选）
protocol CommandResultProtocol {
    var exitCode: Int { get }
    var stdout: String { get }
    var stderr: String { get }
}
