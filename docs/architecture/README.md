# Moss 架构设计文档

## 设计理念

Moss 是一个基于 macOS Dynamic Notch 的 AI 助手应用，核心设计理念如下：

### 1. 最小侵入性
- 使用 Dynamic Notch 作为主要界面，不占用桌面空间
- 菜单栏状态项作为辅助入口
- 应用运行在后台，按需展开

### 2. 标准 ReAct 循环
- 使用 LLM 原生 tool calling（tools schema + tool_call/tool_result 消息）
- 避免依赖文本协议解析 JSON
- 提高工具调用的鲁棒性和可观测性

### 3. 安全优先
- 工具调用需要用户审批
- 基于副作用级别的审批策略
- 超时和步数限制防止无限循环

### 4. 流式体验
- LLM 响应流式输出
- 语音合成流式播放
- 实时反馈 AI 思考过程

### 5. 会话持久化
- 对话历史持久化存储
- 支持会话恢复
- 智能上下文裁剪

## 核心架构模式

### 1. MVVM + Actor 模式

```
┌─────────────────────────────────────────────────────────┐
│                      UI Layer (SwiftUI)                  │
│  ExpandedNotchView, CompactLeadingView, SettingsViews   │
└────────────────────┬────────────────────────────────────┘
                     │ @Observable
┌────────────────────▼────────────────────────────────────┐
│              Model Layer (@MainActor @Observable)       │
│         AgentSessionModel, MossSettingsViewModel        │
└────────────────────┬────────────────────────────────────┘
                     │ Actor Calls
┌────────────────────▼────────────────────────────────────┐
│               Business Logic Layer (Actor)              │
│    AgentOrchestrator, ToolRegistry, LLMClient, etc.     │
└─────────────────────────────────────────────────────────┘
```

**设计理由**：
- SwiftUI 的 `@Observable` 配合 `@MainActor` 确保 UI 更新在主线程
- Actor 确保业务逻辑的并发安全
- 明确的职责分离：UI 负责展示，Model 负责状态管理，Business Logic 负责执行

### 2. 状态机模式

Agent 执行使用状态机管理状态转换：

```
idle → planning → executing → waitingApproval → executing → completed
  ↑      ↓           ↓              ↓               ↓
  └──────┴───────────┴──────────────┴───────────────┘
              failed/cancelled
```

**设计理由**：
- 明确的状态转换规则，便于调试和监控
- 防止非法状态转换
- 状态可序列化，支持持久化

### 3. 事件驱动架构

AgentOrchestrator 通过事件流与外部通信：

```swift
enum AgentOrchestratorEvent {
    case stateChanged(AgentRunState, detail: String)
    case step(AgentStepRecord)
    case approvalRequested(AgentPendingApproval)
    case toolInvocation(...)
    case streamingDelta(String)
    case completed(message: String)
    case failed(message: String)
}
```

**设计理由**：
- 解耦编排器和消费者
- 支持多个消费者（UI、日志、持久化）
- 便于测试和监控

## 关键设计决策

### 决策 1：使用 Actor 而非锁

**问题**：如何确保并发安全？

**选择**：使用 Swift Actor

**理由**：
- Actor 提供编译时并发安全保证
- 避免手动管理锁的复杂性
- 通过 Actor 隔离减少显式锁管理复杂度
- 符合 Swift 6 并发模型

**影响**：
- AgentOrchestrator、ToolRegistry、LLMClient 都是 Actor
- 跨 Actor 调用自动序列化
- UI 层通过 `@MainActor` 确保主线程执行

### 决策 2：流式 LLM 响应

**问题**：如何提供更好的用户体验？

**选择**：优先使用流式 API

**理由**：
- 实时反馈 AI 思考过程
- 减少感知延迟
- 支持语音流式合成
- 更自然的对话体验

**影响**：
- LLMClient 实现流式响应处理
- UI 显示流式文本预览
- VoiceSynthesisService 支持流式播放

### 决策 3：标准 tool calling 协议

**问题**：如何实现工具调用？

**选择**：使用 LLM 原生 tool calling

**理由**：
- 标准协议，鲁棒性高
- 不依赖文本解析
- 工具调用和文本分离，可观测性好
- 支持多个工具调用

**影响**：
- LLMClient 使用 Chat Completions API 的 tools 参数
- AgentOrchestrator 处理 tool_call/tool_result 消息
- 工具定义使用 JSON Schema

### 决策 4：基于副作用的审批策略

**问题**：如何平衡安全性和便利性？

**选择**：基于副作用级别的审批

**理由**：
- 只读操作无需审批
- 本地写入可能需要审批
- 外部操作必须审批
- 策略可配置

**影响**：
- AgentToolDefinition 包含 sideEffectLevel
- AgentApprovalGuard 根据策略决定是否需要审批
- 用户可配置审批策略

### 决策 5：SQLite 持久化

**问题**：如何存储配置和对话历史？

**选择**：SQLite

**理由**：
- 原生支持，无需外部依赖
- 支持 WAL 模式，并发性能好
- 事务支持，数据一致性
- 易于迁移和备份

**影响**：
- SQLitePersistence 提供底层操作
- SQLiteConfigurationStore 存储配置
- ConversationStore 存储对话历史

## 技术栈

### 核心技术
- **语言**: Swift 6.2+
- **平台**: macOS 14.0+
- **UI 框架**: SwiftUI
- **并发模型**: Swift Concurrency (async/await, Actor)
- **数据持久化**: SQLite3

### 第三方依赖
- **DynamicNotchKit**: macOS Dynamic Notch 集成

## 模块职责

### Agent 模块
- **职责**: Agent 任务编排、状态管理、工具执行
- **核心组件**: AgentOrchestrator, AgentStateMachine, ToolRegistry
- **依赖**: LLM 模块、Tools 模块

### LLM 模块
- **职责**: LLM API 通信、流式响应处理
- **核心组件**: LLMClient, LLMConfiguration
- **依赖**: Persistence 模块

### Model 模块
- **职责**: 数据模型、视图模型
- **核心组件**: AgentSessionModel, MossSettingsViewModel
- **依赖**: Agent 模块、LLM 模块、Tools 模块、Persistence 模块
- **说明**: 本文档按逻辑职责分层；源码目录中 `MossSettingsViewModel` 位于 `Sources/Settings/`

### Tools 模块
- **职责**: 工具实现
- **核心组件**: ShellTool, AppleScriptTool, ShortcutTool
- **依赖**: Process 模块

### Process 模块
- **职责**: 子进程管理
- **核心组件**: SubprocessSupervisor
- **依赖**: 无

### Voice 模块
- **职责**: 语音合成
- **核心组件**: VoiceSynthesisService
- **依赖**: Process 模块

### Persistence 模块
- **职责**: 数据持久化
- **核心组件**: SQLitePersistence, SQLiteConfigurationStore, ConversationStore
- **依赖**: 无

### UI 模块
- **职责**: 用户界面
- **核心组件**: ExpandedNotchView, CompactLeadingView, SettingsViews
- **依赖**: Model 模块

### Input 模块
- **职责**: 输入处理
- **核心组件**: FunctionKeyLongPressDetector, NotchInteractionMonitor
- **依赖**: 无

### App 模块
- **职责**: 应用生命周期
- **核心组件**: AppDelegate, NotchController, StatusBarController
- **依赖**: 所有模块

## 数据流向

### 任务执行流程

```mermaid
sequenceDiagram
    participant User as 用户
    participant UI as UI 层
    participant Model as AgentSessionModel
    participant Orchestrator as AgentOrchestrator
    participant LLM as LLMClient
    participant Tool as ToolRegistry
    participant Persistence as ConversationStore

    User->>UI: 输入目标
    UI->>Model: sendPrompt()
    Model->>Persistence: 保存 ConversationTurn
    Model->>Orchestrator: runTask(goal, context)
    
    loop ReAct 循环
        Orchestrator->>Orchestrator: 转换到 planning
        Orchestrator->>LLM: streamAgentStep()
        LLM-->>Orchestrator: 流式响应
        Orchestrator-->>Model: streamingDelta 事件
        Model-->>UI: 更新流式预览
        
        alt 有工具调用
            Orchestrator->>Tool: sideEffectLevel()
            Tool-->>Orchestrator: 副作用级别
            
            alt 需要审批
                Orchestrator-->>Model: approvalRequested
                Model-->>UI: 显示审批请求
                User->>UI: 批准/拒绝
                UI->>Model: approve/reject
                Model-->>Orchestrator: 审批结果
            end
            
            alt 批准
                Orchestrator->>Tool: execute(call)
                Tool-->>Orchestrator: 执行结果
                Orchestrator->>LLM: 添加 tool_result
            end
        end
    end
    
    Orchestrator-->>Model: AgentRunOutcome
    Model->>Persistence: 保存 ConversationTurn
    Model-->>UI: 更新最终状态
```

### 配置更新流程

```mermaid
sequenceDiagram
    participant User as 用户
    participant Settings as SettingsWindowController
    participant ViewModel as MossSettingsViewModel
    participant Store as SQLiteConfigurationStore
    participant Model as AgentSessionModel
    participant LLM as LLMClient

    User->>Settings: 修改配置
    Settings->>ViewModel: 更新配置
    ViewModel->>Store: 保存配置
    ViewModel->>Model: reloadConfiguration()
    Model->>LLM: 重新初始化
    Model-->>Settings: 配置已更新
```

## 并发模型

### Actor 层级

```
@MainActor
├── AgentSessionModel
├── MossSettingsViewModel
└── VoiceSynthesisService

Actor
├── AgentOrchestrator
├── ToolRegistry
├── LLMClient
└── SubprocessSupervisor
```

### 并发策略

1. **UI 更新**: 必须在 `@MainActor` 上执行
2. **业务逻辑**: 使用 Actor 隔离，自动序列化
3. **子进程**: SubprocessSupervisor 管理，使用回调通知
4. **流式响应**: 通过 async callback 传递增量

## 错误处理

### 错误分类

1. **系统级错误**: 不可恢复，立即终止任务
   - LLMClientError.nonSuccessfulHTTPStatus
   - AgentOrchestratorError.timeout
   - SQLite 错误

2. **业务级错误**: 可恢复，回填 tool_result
   - AgentToolError.notFound
   - AgentToolError.invalidArguments
   - 工具执行失败

### 错误传播

```
工具执行失败
  ↓
AgentToolError
  ↓
tool_result 消息回填给 LLM
  ↓
LLM 自修复或重试
  ↓
达到最大步数 → AgentRunOutcome.failed
```

## 扩展性

### 添加新工具

1. 实现 `AgentTool` 协议
2. 在 `ToolRegistry` 中注册
3. 定义副作用级别
4. 更新系统提示词

### 添加新的 LLM 提供商

1. 在 SQLiteConfigurationStore 中添加提供商配置
2. 确保提供商 API 兼容 OpenAI 格式
3. 如需特殊处理，扩展 LLMClient

### 自定义审批策略

扩展 `AgentApprovalPolicy` 枚举，添加新的策略选项。

## 子模块文档

各子模块的详细设计文档位于对应的子目录中：

- [Agent 模块](./agent/) - Agent 编排和状态管理
- [LLM 模块](./llm/) - LLM API 客户端
- [Model 模块](./model/) - 数据模型和视图模型
- [Tools 模块](./tools/) - 工具实现
- [Persistence 模块](./persistence/) - 数据持久化
- [Process 模块](./process/) - 子进程管理
- [Voice 模块](./voice/) - 语音合成
- [UI 模块](./ui/) - 用户界面组件
