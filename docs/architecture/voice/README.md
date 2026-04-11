# Voice 模块架构设计

## 模块职责

Voice 模块负责文本转语音（TTS）功能，为 Moss 提供语音合成能力。主要职责包括：

1. **流式语音合成**: 支持流式文本输入和播放
2. **句子分割**: 自动识别句子边界
3. **队列管理**: 管理语音播放队列
4. **Markdown 清理**: 清理 Markdown 格式
5. **速率控制**: 支持播放速率调整
6. **进程管理**: 通过 SubprocessSupervisor 管理播放进程

## 设计理念

### 1. 流式优先

支持流式文本输入和播放：

**优势**：
- 减少感知延迟
- 实时反馈
- 更自然的对话体验

### 2. 句子分割

自动识别句子边界，按句子播放：

**优势**：
- 更自然的停顿
- 支持中英文混合
- 避免句子被截断

### 3. 队列管理

使用队列管理待播放文本：

**优势**：
- 确保顺序播放
- 避免重叠
- 支持取消和清空

### 4. Markdown 清理

自动清理 Markdown 格式：

**优势**：
- 避免朗读 Markdown 符号
- 更自然的语音输出
- 支持常见 Markdown 语法

## 核心组件

### VoiceSynthesisService

**职责**: 语音合成服务，管理语音播放

**关键特性**：
- 基于 `@Observable` 和 `@MainActor` 的响应式状态
- 支持流式文本输入
- 自动句子分割
- 队列管理
- Markdown 清理
- 速率控制

**架构设计**:

```mermaid
stateDiagram-v2
    [*] --> Idle: 初始化
    Idle --> Playing: speak() 或 appendStreamingText()
    Playing --> Playing: 播放下一句
    Playing --> Idle: stop() 或队列为空
    Idle --> [*]
```

**流式处理流程**:

```mermaid
sequenceDiagram
    participant Model as AgentSessionModel
    participant Voice as VoiceSynthesisService
    participant Buffer as streamingBuffer
    participant Queue as speechQueue
    participant Supervisor as SubprocessSupervisor
    participant Say as /usr/bin/say

    Model->>Voice: appendStreamingText(delta)
    Voice->>Buffer: 累积文本
    Voice->>Voice: drainSentences()
    
    loop 句子提取
        Voice->>Voice: 提取完整句子
        Voice->>Queue: enqueue(sentence)
        Voice->>Voice: playNextIfIdle()
    end
    
    Voice->>Supervisor: start(/usr/bin/say)
    Supervisor->>Say: 启动进程
    Say-->>Supervisor: 进程终止
    Supervisor->>Voice: onTermination
    Voice->>Voice: finishCurrentPlayback
    Voice->>Voice: playNextIfIdle()
```

### 句子分割算法

使用正则表达式识别句子边界：

```swift
static func extractNextSentence(from text: String) -> (String, String)? {
    // 边界：中文结束标记，或英文 [.!?] 前面有空白/结束，或换行
    guard let match = text.firstMatch(of: /[。！？\n]|[.!?](?=\s|$)/) else { 
        return nil 
    }
    
    let sentence = String(text[..<match.range.upperBound])
    let remainder = String(text[match.range.upperBound...])
    
    guard sentence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false else {
        return nil
    }
    
    return (sentence, remainder)
}
```

**支持的语言**：
- 中文：。！？
- 英文：. ! ?
- 换行符：\n

### Markdown 清理

自动清理常见 Markdown 语法：

```swift
private static func stripMarkdown(_ text: String) -> String {
    var result = text
    // 粗体和斜体: ***x***, **x**, *x*, ___x___, __x__, _x_
    result = result.replacing(/\*{1,3}([^*]+)\*{1,3}/) { $0.output.1 }
    result = result.replacing(/_{1,3}([^_]+)_{1,3}/) { $0.output.1 }
    // 行内代码
    result = result.replacing(/`([^`]*)`/) { $0.output.1 }
    // 标题
    result = result.replacing(/^#{1,6}\s+/.anchorsMatchLineEndings()) { _ in "" }
    // 列表标记
    result = result.replacing(/^\s*[-*+]\s+/.anchorsMatchLineEndings()) { _ in "" }
    result = result.replacing(/^\s*\d+\.\s+/.anchorsMatchLineEndings()) { _ in "" }
    return result
}
```

## 关键设计决策

### 决策 1：流式处理

**问题**: 如何减少感知延迟？

**选择**: 支持流式文本输入

**理由**：
- 实时反馈
- 减少等待时间
- 更自然的对话体验

**影响**：
- 实现 `appendStreamingText` 方法
- 使用缓冲区累积文本
- 实时提取句子播放

### 决策 2：句子分割

**问题**: 如何避免句子被截断？

**选择**: 自动识别句子边界

**理由**：
- 更自然的停顿
- 支持中英文混合
- 避免句子被截断

**影响**：
- 实现句子提取算法
- 支持中英文标点
- 短句子合并策略

### 决策 3：队列管理

**问题**: 如何管理多个待播放文本？

**选择**: 使用队列

**理由**：
- 确保顺序播放
- 避免重叠
- 支持取消和清空

**影响**：
- 实现队列管理
- 自动播放下一句
- 支持队列清空

### 决策 4：Markdown 清理

**问题**: 如何避免朗读 Markdown 符号？

**选择**: 自动清理 Markdown 格式

**理由**：
- 更自然的语音输出
- 支持常见 Markdown 语法
- 提升用户体验

**影响**：
- 实现 Markdown 清理函数
- 支持常见语法
- 在播放前清理

### 决策 5：短句子合并

**问题**: 如何避免频繁的短句子播放？

**选择**: 合并短句子

**理由**：
- 减少播放中断
- 更流畅的体验
- 避免频繁的进程启动

**影响**：
- 实现短句子检测
- 合并到下一个句子
- 可配置最小长度

## 数据流

### 流式播放流程

```mermaid
sequenceDiagram
    participant Orchestrator as AgentOrchestrator
    participant Model as AgentSessionModel
    participant Voice as VoiceSynthesisService
    participant Buffer as streamingBuffer
    participant Queue as speechQueue
    participant Supervisor as SubprocessSupervisor
    participant Say as /usr/bin/say

    loop 流式响应
        Orchestrator->>Model: onEvent(.streamingDelta(delta))
        Model->>Voice: appendStreamingText(delta, rate)
        Voice->>Buffer: 累积到 streamingBuffer
        Voice->>Voice: drainSentences()
        
        loop 提取句子
            Voice->>Voice: extractNextSentence()
            alt 有完整句子
                alt 句子长度 >= 最小长度
                    Voice->>Queue: enqueue(sentence)
                    Voice->>Voice: playNextIfIdle()
                else 句子太短
                    Voice->>Buffer: 保留在缓冲区
                end
            else 无完整句子
                break
            end
        end
    end
    
    Model->>Voice: flushStreamingText(rate)
    Voice->>Queue: enqueue(剩余文本)
    Voice->>Voice: playNextIfIdle()
    
    loop 播放队列
        Voice->>Queue: removeFirst()
        Voice->>Voice: prepare(text)
        Voice->>Supervisor: start(/usr/bin/say)
        Supervisor->>Say: 启动进程
        Say-->>Supervisor: 进程终止
        Supervisor->>Voice: onTermination
        Voice->>Voice: playNextIfIdle()
    end
```

## 扩展点

### 添加新的 Markdown 清理规则

在 `stripMarkdown` 方法中添加新的替换规则。

### 自定义句子分割算法

修改 `extractNextSentence` 方法以支持不同的语言或规则。

### 添加新的语音引擎

扩展 VoiceSynthesisService 以支持其他 TTS 引擎（如 AVSpeechSynthesizer）。

### 自定义短句子策略

修改短句子合并逻辑或调整最小长度。

## 依赖关系

- **Process 模块**: 使用 SubprocessSupervisor 管理播放进程

## 性能考虑

1. **队列管理**: 避免队列过长导致延迟
2. **进程复用**: 可考虑复用 say 进程
3. **缓冲区大小**: 控制缓冲区大小

## 安全考虑

1. **输入验证**: 验证输入文本
2. **速率限制**: 限制播放速率范围
3. **进程管理**: 确保进程正确终止
