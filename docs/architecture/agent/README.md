# Agent 模块架构设计

## 模块职责

Agent 模块是 Moss 的核心编排层，负责：

1. **ReAct 循环执行**: 实现标准的 ReAct（Reasoning + Acting）循环
2. **状态管理**: 使用状态机管理 Agent 运行状态
3. **工具编排**: 注册工具、执行工具调用、处理工具结果
4. **审批流程**: 根据副作用级别决定是否需要用户审批
5. **事件发布**: 通过事件流与外部通信

## 设计理念

### 1. 标准 ReAct 协议

使用 LLM 原生 tool calling 协议，而非文本协议：

```
标准协议（当前实现）:
  LLM 请求: messages + tools (JSON Schema)
  LLM 响应: assistant message + tool_calls
  工具结果: tool message + tool_call_id + content
  循环: tool_call → execute → tool_result → LLM

非标准协议（避免）:
  LLM 请求: messages + 工具定义文本
  LLM 响应: assistant message + JSON 文本
  工具结果: 文本解析
  循环: 文本解析 → execute → 文本回填 → LLM
```

**优势**：
- 鲁棒性高：不依赖模型严格遵守文本协议
- 可观测性好：tool call 与最终文本分离
- 错误语义清晰：系统级失败 vs 业务级错误

### 2. 状态机驱动

使用状态机管理 Agent 运行，确保状态转换的合法性：

```
idle → planning → executing → waitingApproval → executing → completed
  ↑      ↓           ↓              ↓               ↓
  └──────┴───────────┴──────────────┴───────────────┘
              failed/cancelled
```

### 3. 事件驱动

通过事件流与外部通信，解耦编排器和消费者：

```swift
enum AgentOrchestratorEvent {
    case stateChanged(AgentRunState, detail: String)
    case step(AgentStepRecord)
    case approvalRequested(AgentPendingApproval)
    case approvalResolved(approvalID: UUID, approved: Bool)
    case toolInvocation(...)
    case streamingDelta(String)
    case completed(message: String)
    case failed(message: String)
}
```

## 核心组件

### AgentOrchestrator

**职责**: Agent 任务编排器，管理完整的执行流程

**关键特性**：
- 基于 Actor 的并发安全
- 支持 ReAct 循环（最多 maxSteps 次）
- 超时保护（每步 stepTimeoutSeconds）
- 流式 LLM 响应
- 集成审批策略

**执行流程**:

```mermaid
flowchart TD
    Start([开始]) --> Init[初始化状态机]
    Init --> CheckCancel{检查取消}
    CheckCancel -->|已取消| Cancelled[返回 cancelled]
    CheckCancel -->|未取消| Planning[转换到 planning 状态]
    Planning --> LLMCall[调用 LLM streamAgentStep]
    LLMCall --> StreamDelta{流式增量}
    StreamDelta -->|有增量| EmitDelta[发送 streamingDelta 事件]
    EmitDelta --> StreamDelta
    StreamDelta -->|完成| ParseResponse[解析响应]
    ParseResponse --> HasToolCalls{有工具调用?}
    
    HasToolCalls -->|无| Completed[转换到 completed 状态]
    Completed --> ReturnSuccess[返回 AgentRunOutcome.completed]
    
    HasToolCalls -->|有| LoopTools[遍历工具调用]
    LoopTools --> CheckSideEffect{检查副作用级别}
    CheckSideEffect --> CheckApproval{需要审批?}
    
    CheckApproval -->|是| WaitingApproval[转换到 waitingApproval 状态]
    WaitingApproval --> RequestApproval[发送 approvalRequested 事件]
    RequestApproval --> WaitForUser[等待用户决定]
    WaitForUser --> Approved{批准?}
    
    Approved -->|拒绝| AddRejection[添加拒绝结果到消息历史]
    AddRejection --> NextTool{下一个工具调用?}
    Approved -->|批准| Executing[转换到 executing 状态]
    
    CheckApproval -->|否| Executing
    Executing --> ExecuteTool[通过 ToolRegistry 执行工具]
    ExecuteTool --> ToolSuccess{执行成功?}
    
    ToolSuccess -->|成功| AddResult[添加结果到消息历史]
    AddResult --> NextTool
    ToolSuccess -->|失败| AddError[添加错误到消息历史]
    AddError --> NextTool
    
    NextTool -->|有更多| LoopTools
    NextTool -->|无| CheckMaxSteps{达到最大步数?}
    
    CheckMaxSteps -->|是| MaxStepsReached[返回 failed]
    CheckMaxSteps -->|否| Planning
    
    ReturnSuccess --> End([结束])
    Cancelled --> End
    MaxStepsReached --> End
```

### AgentStateMachine

**职责**: 管理 Agent 运行状态转换

**状态定义**：
- `idle`: 空闲状态
- `planning`: 规划中（调用 LLM）
- `executing`: 执行工具中
- `waitingApproval`: 等待用户审批
- `completed`: 任务完成
- `failed`: 任务失败
- `cancelled`: 任务取消

**状态转换规则**：

```swift
private func canTransition(to target: AgentRunState) -> Bool {
    switch (state, target) {
    case (.idle, .planning),
         (.planning, .executing),
         (.planning, .completed),
         (.planning, .failed),
         (.planning, .cancelled),
         (.executing, .planning),
         (.executing, .waitingApproval),
         (.executing, .completed),
         (.executing, .failed),
         (.executing, .cancelled),
         (.waitingApproval, .executing),
         (.waitingApproval, .failed),
         (.waitingApproval, .cancelled),
         (.failed, .planning),
         (.cancelled, .planning),
         (.completed, .planning):
        return true
    default:
        return false
    }
}
```

### ToolRegistry

**职责**: 注册和管理可用工具，执行工具调用

**关键特性**：
- 基于 Actor 的并发安全
- 支持工具注册和查询
- 提供副作用级别查询
- 统一的工具执行接口

**工具执行流程**:

```mermaid
sequenceDiagram
    participant Orchestrator as AgentOrchestrator
    participant Registry as ToolRegistry
    participant Tool as AgentTool 实现
    participant Subprocess as SubprocessSupervisor

    Orchestrator->>Registry: execute(call: AgentToolCall)
    Registry->>Registry: 查找工具
    alt 工具不存在
        Registry-->>Orchestrator: throw AgentToolError.notFound
    else 工具存在
        Registry->>Tool: execute(arguments)
        Tool->>Subprocess: 执行命令
        Subprocess-->>Tool: CommandResult
        Tool-->>Registry: AgentToolExecutionResult
        Registry-->>Orchestrator: AgentToolExecutionResult
    end
```

## 关键设计决策

### 决策 1：使用 Actor 而非锁

**问题**: 如何确保并发安全？

**选择**: 使用 Swift Actor

**理由**：
- Actor 提供编译时并发安全保证
- 避免手动管理锁的复杂性
- 通过 Actor 隔离减少显式锁管理复杂度
- 符合 Swift 6 并发模型

**影响**：
- AgentOrchestrator 和 ToolRegistry 都是 Actor
- 跨 Actor 调用自动序列化
- 无需担心数据竞争

### 决策 2：标准 tool calling 协议

**问题**: 如何实现工具调用？

**选择**: 使用 LLM 原生 tool calling

**理由**：
- 标准协议，鲁棒性高
- 不依赖文本解析 JSON
- 工具调用和文本分离，可观测性好
- 支持多个工具调用

**影响**：
- LLMClient 使用 Chat Completions API 的 tools 参数
- AgentOrchestrator 处理 tool_call/tool_result 消息
- 工具定义使用 JSON Schema

### 决策 3：基于副作用的审批策略

**问题**: 如何平衡安全性和便利性？

**选择**: 基于副作用级别的审批

**理由**：
- 只读操作无需审批（如读取文件）
- 本地写入可能需要审批（如写入文件）
- 外部操作必须审批（如执行命令、发送网络请求）
- 策略可配置

**影响**：
- AgentToolDefinition 包含 sideEffectLevel
- AgentApprovalGuard 根据策略决定是否需要审批
- 用户可配置审批策略

### 决策 4：超时和步数限制

**问题**: 如何防止无限循环？

**选择**: 配置超时和最大步数

**理由**：
- 防止 LLM 陷入循环
- 保护系统资源
- 提供可配置的保护机制

**影响**：
- AgentRuntimeConfiguration 包含 maxSteps 和 stepTimeoutSeconds
- 每步都有超时保护
- 达到最大步数自动终止

### 决策 5：事件驱动架构

**问题**: 如何解耦编排器和消费者？

**选择**: 通过事件流通信

**理由**：
- 支持多个消费者（UI、日志、持久化）
- 便于测试和监控
- 解耦编排器和 UI

**影响**：
- AgentOrchestrator 发送事件
- AgentSessionModel 消费事件并更新 UI
- 便于添加新的事件消费者

## 数据流

### ReAct 循环数据流

```mermaid
sequenceDiagram
    participant Model as AgentSessionModel
    participant Orchestrator as AgentOrchestrator
    participant LLM as LLMClient
    participant Tool as ToolRegistry

    Model->>Orchestrator: runTask(goal, context, onEvent, requestApproval)
    
    loop ReAct 循环（最多 maxSteps 次）
        Orchestrator->>Orchestrator: stateMachine.transition(to: .planning)
        Orchestrator->>Model: onEvent(.stateChanged(.planning))
        
        Orchestrator->>LLM: streamAgentStep(messages, tools, onDelta)
        
        loop 流式响应
            LLM-->>Orchestrator: 文本增量
            Orchestrator->>Model: onEvent(.streamingDelta(delta))
        end
        
        LLM-->>Orchestrator: AgentLLMCompletion(assistantText, toolCalls)
        
        alt 有工具调用
            loop 每个工具调用
                Orchestrator->>Tool: sideEffectLevel(for: toolName)
                Tool-->>Orchestrator: sideEffectLevel
                
                alt 需要审批
                    Orchestrator->>Orchestrator: stateMachine.transition(to: .waitingApproval)
                    Orchestrator->>Model: onEvent(.approvalRequested(approval))
                    Model->>Orchestrator: requestApproval(approval) -> Bool
                    
                    alt 拒绝
                        Orchestrator->>Orchestrator: 添加拒绝消息到 history
                    end
                end
                
                alt 批准或无需审批
                    Orchestrator->>Orchestrator: stateMachine.transition(to: .executing)
                    Orchestrator->>Tool: execute(call: toolCall)
                    Tool-->>Orchestrator: AgentToolExecutionResult
                    Orchestrator->>Orchestrator: 添加 tool_result 消息到 history
                end
            end
        else 无工具调用
            Orchestrator->>Orchestrator: stateMachine.transition(to: .completed)
            Orchestrator->>Model: onEvent(.completed(message: finalMessage))
        end
    end
    
    Orchestrator-->>Model: AgentRunOutcome
```

## 错误处理

### 错误分类

1. **系统级错误**: 不可恢复，立即终止任务
   - LLMClientError.nonSuccessfulHTTPStatus
   - AgentOrchestratorError.timeout
   - LLMClientError.decodingFailure

2. **业务级错误**: 可恢复，回填 tool_result
   - AgentToolError.notFound
   - AgentToolError.invalidArguments
   - 工具执行失败

### 错误处理策略

```swift
// 系统级错误：立即终止
catch {
    let message = "Agent loop error: \(error.localizedDescription)"
    await onEvent(.failed(message: message))
    return AgentRunOutcome(state: .failed, finalMessage: nil, errorMessage: message)
}

// 业务级错误：回填 tool_result 让 LLM 自修复
do {
    let result = try await toolRegistry.execute(call: call)
    messageHistory.append(toolResultMessage)
} catch {
    let guidance = "Tool \(call.name) failed: \(error.localizedDescription)"
    messageHistory.append(toolResultMessage(guidance))
}
```

## 扩展点

### 添加新工具

1. 实现 `AgentTool` 协议
2. 定义工具的副作用级别
3. 在 `ToolRegistry` 中注册
4. 更新系统提示词（如果需要）

### 自定义审批策略

扩展 `AgentApprovalPolicy` 枚举：

```swift
enum AgentApprovalPolicy: String, Codable, Sendable {
    case requireForAnySideEffect
    case requireForExternalActionOnly
    case requireForWriteAndAbove
    // 添加新策略
}
```

### 自定义状态转换

修改 `AgentStateMachine.canTransition` 方法以支持新的状态转换规则。

### 添加新的事件类型

扩展 `AgentOrchestratorEvent` 枚举，添加新的事件类型。

## 依赖关系

- **LLM 模块**: 提供 AgentStepCompleting 实现（LLMClient）
- **Tools 模块**: 提供工具实现
- **Model 模块**: 消费事件，更新 UI

## 性能考虑

1. **流式响应**: 减少感知延迟
2. **Actor 序列化**: 避免锁竞争
3. **超时保护**: 防止长时间阻塞
4. **步数限制**: 防止无限循环

## 安全考虑

1. **审批策略**: 基于副作用级别
2. **超时保护**: 防止长时间运行
3. **步数限制**: 防止资源耗尽
4. **输入验证**: 工具参数验证
