# Model 模块架构设计

## 模块职责

Model 模块负责数据模型和视图模型的管理，是连接业务逻辑和 UI 的桥梁。主要职责包括：

1. **Agent 会话管理**: 管理 Agent 会话状态、对话历史
2. **配置管理**: 管理应用配置和设置
3. **状态同步**: 同步 Agent 执行状态到 UI
4. **事件处理**: 消费 AgentOrchestrator 事件并更新 UI
5. **会话持久化**: 管理会话的保存和恢复
6. **系统状态**: 管理紧凑模式的系统状态显示

## 设计理念

### 1. MVVM 模式

使用 MVVM（Model-View-ViewModel）模式，明确职责分离：

```
View (SwiftUI)
  ↓ @Observable
ViewModel (@MainActor @Observable)
  ↓ Actor Calls
Business Logic (Actor)
```

**优势**：
- UI 只负责展示，不包含业务逻辑
- ViewModel 管理状态和转换
- 便于测试和复用

### 2. @Observable + @MainActor

使用 SwiftUI 的 `@Observable` 和 `@MainActor`：

```swift
@MainActor
@Observable
final class AgentSessionModel {
    // 状态属性
    var runState: AgentRunState = .idle
    var currentTurn: ConversationTurn?
    // ...
}
```

**设计理由**：
- `@Observable` 自动支持 SwiftUI 响应式更新
- `@MainActor` 确保 UI 更新在主线程
- 符合 SwiftUI 最佳实践

### 3. 会话恢复策略

智能的会话恢复机制，基于时间阈值：

```swift
if elapsed < 2 minutes {
    // 完全恢复（保持所有上下文）
} else if elapsed < memoryThreshold {
    // 部分恢复（保留最近 3 轮）
} else {
    // 完全重置
}
```

**设计理由**：
- 短时间折叠完全恢复，用户体验好
- 长时间折叠部分恢复，平衡性能和上下文
- 超长时间完全重置，避免过期上下文

## 核心组件

### AgentSessionModel

**职责**: Agent 会话的主视图模型

**关键特性**：
- 基于 `@MainActor` 和 `@Observable` 的响应式状态管理
- 协调 AgentOrchestrator 执行
- 消费 AgentOrchestrator 事件
- 管理会话持久化
- 处理用户审批
- 集成语音合成

**状态管理**:

```mermaid
stateDiagram-v2
    [*] --> Idle: 初始化
    Idle --> Planning: sendPrompt()
    Planning --> Executing: 收到 tool 调用
    Planning --> Completed: 收到最终消息
    Planning --> Failed: LLM 错误
    Executing --> WaitingApproval: 需要审批
    Executing --> Planning: 工具执行完成
    WaitingApproval --> Executing: 批准
    WaitingApproval --> Planning: 拒绝
    Completed --> Idle
    Failed --> Idle
    Idle --> [*]: shutdown()
```

**事件消费流程**:

```mermaid
sequenceDiagram
    participant Orchestrator as AgentOrchestrator
    participant Model as AgentSessionModel
    participant UI as SwiftUI View
    participant Voice as VoiceSynthesisService

    Orchestrator->>Model: onEvent(.stateChanged(.planning))
    Model->>Model: 更新 runState
    Model->>UI: 自动刷新（@Observable）
    
    Orchestrator->>Model: onEvent(.streamingDelta(delta))
    Model->>Model: 更新 streamingResponsePreview
    Model->>Voice: appendStreamingText(delta)
    Model->>UI: 自动刷新
    
    Orchestrator->>Model: onEvent(.approvalRequested(approval))
    Model->>Model: 设置 pendingApproval
    Model->>UI: 自动刷新（显示审批界面）
    
    UI->>Model: approvePendingAction()
    Model->>Model: resolveApprovalContinuation(true)
    Model->>Orchestrator: 审批结果回调
    
    Orchestrator->>Model: onEvent(.completed(message))
    Model->>Model: 更新 currentTurn
    Model->>Model: 保存到 ConversationStore
    Model->>UI: 自动刷新
```

### MossSettingsViewModel

**职责**: 设置管理的视图模型

**关键特性**：
- 管理提供商配置
- 管理应用设置
- 语音预览
- 配置持久化

## 会话管理

### 会话生命周期

```mermaid
flowchart TD
    Start([应用启动]) --> Init[初始化 AgentSessionModel]
    Init --> LoadConfig[加载配置]
    LoadConfig --> CheckClient{客户端可用?}
    CheckClient -->|否| ShowError[显示错误]
    CheckClient -->|是| Idle[空闲状态]
    
    Idle --> UserInput[用户输入目标]
    UserInput --> CreateTurn[创建 ConversationTurn]
    CreateTurn --> StartTask[启动 AgentOrchestrator]
    
    StartTask --> Running[执行中]
    Running --> Complete{完成?}
    Complete -->|是| SaveTurn[保存 ConversationTurn]
    Complete -->|否| Error[错误处理]
    
    SaveTurn --> Archive[归档到 archivedTurns]
    Archive --> Idle
    
    Error --> Idle
    
    Idle --> Collapse[用户折叠 Notch]
    Collapse --> RecordTime[记录折叠时间]
    
    Expand([用户展开 Notch]) --> CheckElapsed{检查经过时间}
    CheckElapsed -->|< 2min| FullResume[完全恢复]
    CheckElapsed -->|< memoryThreshold| PartialResume[部分恢复]
    CheckElapsed -->|> memoryThreshold| FullReset[完全重置]
    
    FullResume --> Idle
    PartialResume --> Idle
    FullReset --> Idle
    
    Idle --> Shutdown([应用关闭])
    Shutdown --> Cleanup[清理资源]
    Cleanup --> TerminateSubprocess[终止子进程]
    TerminateSubprocess --> End([结束])
```

### 会话恢复策略

**完全恢复**（elapsed < 2 分钟）：
- 保持所有对话上下文
- 保持当前会话 ID
- 保持 archivedTurns

**部分恢复**（2 分钟 < elapsed < memoryThreshold）：
- 保留最近 3 轮对话
- 重建对话上下文
- 保持当前会话 ID

**完全重置**（elapsed > memoryThreshold）：
- 清空对话上下文
- 清空 archivedTurns
- 生成新会话 ID

## 关键设计决策

### 决策 1：@Observable + @MainActor

**问题**: 如何管理 UI 状态？

**选择**: 使用 `@Observable` 和 `@MainActor`

**理由**：
- `@Observable` 自动支持 SwiftUI 响应式更新
- `@MainActor` 确保 UI 更新在主线程
- 符合 SwiftUI 最佳实践
- 性能优于 `@Published` + `ObservableObject`

**影响**：
- AgentSessionModel 标记为 `@MainActor` 和 `@Observable`
- UI 使用 `@Bindable` 绑定
- 状态更新自动触发 UI 刷新

### 决策 2：事件驱动架构

**问题**: 如何同步 Agent 执行状态到 UI？

**选择**: 通过事件流通信

**理由**：
- 解耦编排器和 ViewModel
- 支持多个消费者（UI、日志、持久化）
- 便于测试和监控

**影响**：
- AgentSessionModel 实现 EventSink
- 消费 AgentOrchestratorEvent
- 更新内部状态

### 决策 3：智能会话恢复

**问题**: 如何处理 Notch 折叠后的会话恢复？

**选择**: 基于时间阈值的智能恢复

**理由**：
- 短时间折叠完全恢复，用户体验好
- 长时间折叠部分恢复，平衡性能和上下文
- 超长时间完全重置，避免过期上下文

**影响**：
- 实现 `resumeOrStartSession` 方法
- 基于时间阈值选择恢复策略
- 智能裁剪对话上下文

### 决策 4：审批同步等待

**问题**: 如何处理用户审批？

**选择**: 使用 `CheckedContinuation` 同步等待

**理由**：
- 简化异步流程
- 避免回调地狱
- 符合 Swift Concurrency 最佳实践

**影响**：
- 使用 `withCheckedContinuation` 创建 continuation
- 审批时保存 continuation
- 用户决定时 resume continuation

### 决策 5：流式语音合成

**问题**: 如何实现流式语音播放？

**选择**: 集成 VoiceSynthesisService

**理由**：
- 流式播放减少延迟
- 自动句子分割
- 队列管理

**影响**：
- AgentSessionModel 集成 VoiceSynthesisService
- streamingDelta 事件触发语音合成
- 支持启用/禁用语音

## 数据流

### 任务执行数据流

```mermaid
sequenceDiagram
    participant UI as SwiftUI View
    participant Model as AgentSessionModel
    participant Orchestrator as AgentOrchestrator
    participant LLM as LLMClient
    participant Tool as ToolRegistry
    participant Persistence as ConversationStore
    participant Voice as VoiceSynthesisService

    UI->>Model: sendPrompt()
    Model->>Model: 创建 ConversationTurn
    Model->>Persistence: saveTurn(turn)
    Model->>Orchestrator: runTask(goal, context, onEvent, requestApproval)
    
    loop ReAct 循环
        Orchestrator->>LLM: streamAgentStep()
        LLM-->>Orchestrator: 流式响应
        Orchestrator->>Model: onEvent(.streamingDelta(delta))
        Model->>Voice: appendStreamingText(delta)
        Model->>UI: 自动刷新（streamingResponsePreview）
        
        alt 需要审批
            Orchestrator->>Model: onEvent(.approvalRequested(approval))
            Model->>UI: 自动刷新（pendingApproval）
            UI->>Model: approvePendingAction()
            Model->>Orchestrator: 审批结果
        end
        
        alt 工具调用
            Orchestrator->>Tool: execute(call)
            Tool-->>Orchestrator: 结果
            Orchestrator->>Model: onEvent(.toolInvocation(...))
        end
    end
    
    Orchestrator->>Model: AgentRunOutcome
    Model->>Model: 更新 currentTurn
    Model->>Persistence: saveTurn(turn)
    Model->>UI: 自动刷新
```

## 扩展点

### 添加新的状态属性

在 AgentSessionModel 中添加新的 `@Observable` 属性，UI 会自动响应。

### 自定义会话恢复策略

修改 `resumeOrStartSession` 方法中的时间阈值和恢复逻辑。

### 添加新的事件处理

在 `consume(event:)` 方法中添加新的事件处理逻辑。

## 依赖关系

- **Agent 模块**: 使用 AgentOrchestrator、ToolRegistry
- **LLM 模块**: 使用 LLMClient
- **Tools 模块**: 使用工具实现
- **Persistence 模块**: 使用 ConversationStore、SQLiteConfigurationStore
- **Process 模块**: 使用 SubprocessSupervisor
- **Voice 模块**: 使用 VoiceSynthesisService

## 性能考虑

1. **@Observable**: 自动优化 UI 更新，避免不必要的重绘
2. **会话裁剪**: 限制对话历史长度，控制内存使用
3. **流式处理**: 实时反馈，减少感知延迟
4. **异步执行**: Agent 执行在后台，不阻塞 UI

## 安全考虑

1. **配置验证**: 启动时验证配置完整性
2. **API 密钥**: 从环境变量读取，不硬编码
3. **审批机制**: 工具调用需要用户审批
4. **超时保护**: Agent 执行有超时限制
