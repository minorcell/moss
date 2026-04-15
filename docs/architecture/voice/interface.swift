// Voice 模块接口定义
// 本文件使用 Swift 接口风格描述 Voice 模块的公开 API

import Foundation
import Observation

// MARK: - VoiceSynthesisService

/// 语音合成服务，管理文本转语音功能
/// 
/// 职责：
/// - 流式语音合成
/// - 句子分割
/// - 队列管理
/// - Markdown 清理
/// - TTS 符号规范化
/// - 速率控制
/// - 进程管理
/// 
/// 设计决策：
/// - 使用 @Observable 和 @MainActor 支持响应式更新
/// - 流式处理减少感知延迟
/// - 自动句子分割
/// - 队列管理确保顺序播放
/// - Markdown 清理避免朗读符号
@MainActor
@Observable
final class VoiceSynthesisService {
    /// 是否正在播放
    var isSpeaking: Bool
    
    /// 初始化语音合成服务
    /// - Parameters:
    ///   - supervisor: 子进程管理器
    ///   - scope: 子进程作用域
    init(
        supervisor: SubprocessSupervisor = SubprocessSupervisor(),
        scope: SubprocessScope = .voicePlayback
    )
    
    /// 朗读文本
    /// 
    /// 清空队列并朗读指定文本
    /// 
    /// - Parameters:
    ///   - text: 要朗读的文本
    ///   - rate: 播放速率（0.0-2.0）
    func speak(_ text: String, rate: Float = 0.5)
    
    /// 追加流式文本
    /// 
    /// 将文本追加到流式缓冲区，自动提取句子播放
    /// 
    /// - Parameters:
    ///   - delta: 文本增量
    ///   - rate: 播放速率（0.0-2.0）
    func appendStreamingText(_ delta: String, rate: Float)
    
    /// 刷新流式文本
    /// 
    /// 将缓冲区中的剩余文本加入队列
    /// 
    /// - Parameter rate: 播放速率（0.0-2.0）
    func flushStreamingText(rate: Float)
    
    /// 停止播放
    /// 
    /// 停止当前播放并清空队列
    func stop()
    
    // MARK: - 私有方法（内部实现）
    
    /// 提取下一个句子
    nonisolated static func extractNextSentence(from text: String) -> (String, String)?
    
    /// 准备文本用于语音合成（清理 Markdown 并规范化符号）
    nonisolated static func prepareForSpeech(_ text: String) -> String
    
    /// 将文本中的特殊标点符号规范化为语音合成友好的替代形式
    nonisolated static func normalizeSpeechSymbols(in text: String) -> String
    
    /// 清理 Markdown 格式
    private nonisolated static func stripMarkdown(_ text: String) -> String
    
    /// 排空缓冲区中的句子
    private func drainSentences()
    
    /// 如果空闲则播放下一个
    private func playNextIfIdle()
    
    /// 播放下一个句子
    private func playNext()
    
    /// 完成当前播放
    private func finishCurrentPlayback()
}

// MARK: - 数据类型

/// 子进程管理器（从 Process 模块引入）
actor SubprocessSupervisor {
    init()
    func run(_ request: SubprocessRequest) async throws -> CommandResult
    func start(_ request: SubprocessRequest, onTermination: ...) async throws -> SubprocessHandle
    func terminate(handle: SubprocessHandle, policy: ...) async
    func terminate(scope: SubprocessScope, policy: ...) async
    func terminateAll(policy: ...) async
}

/// 子进程请求（从 Process 模块引入）
struct SubprocessRequest: Sendable {
    let executable: String
    let arguments: [String]
    let scope: SubprocessScope
    let captureOutput: Bool
    let createSeparateProcessGroup: Bool
}

/// 子进程作用域（从 Process 模块引入）
enum SubprocessScope: String, Sendable {
    case toolExecution
    case voicePlayback
    case custom(String)
}

/// 子进程句柄（从 Process 模块引入）
struct SubprocessHandle: Sendable {
    let id: UUID
}

/// 命令结果（从 Process 模块引入）
struct CommandResult: Sendable {
    let exitCode: Int
    let stdout: String
    let stderr: String
}

// MARK: - 辅助类型

/// 语音配置
struct VoiceConfiguration {
    /// 最小句子长度（字符）
    static let minimumSentenceLength = 8
    
    /// 默认播放速率
    static let defaultRate: Float = 0.5
    
    /// 最小播放速率
    static let minRate: Float = 0.1
    
    /// 最大播放速率
    static let maxRate: Float = 2.0
}
