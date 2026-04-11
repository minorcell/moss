# Tools 模块架构设计

## 模块职责

Tools 模块负责实现具体的工具，供 Agent 调用以执行各种操作。主要职责包括：

1. **工具实现**: 实现 AgentTool 协议，提供具体功能
2. **Shell 命令执行**: 通过 ShellTool 执行系统命令
3. **AppleScript 执行**: 通过 AppleScriptTool 执行 AppleScript 脚本
4. **快捷指令触发**: 通过 ShortcutTool 触发 macOS 快捷指令
5. **副作用级别定义**: 为每个工具定义副作用级别
6. **参数验证**: 验证工具参数的有效性

## 设计理念

### 1. 协议驱动

使用 `AgentTool` 协议定义工具接口，实现标准化：

```swift
protocol AgentTool: Sendable {
    var definition: AgentToolDefinition { get }
    func execute(arguments: [String: String]) async throws -> AgentToolExecutionResult
}
```

**优势**：
- 统一的工具接口
- 易于扩展新工具
- 便于测试和模拟

### 2. 副作用级别

为每个工具定义副作用级别，用于审批策略：

```swift
enum AgentSideEffectLevel: String, Codable, Sendable {
    case readOnly              // 只读操作，无需审批
    case localWrite            // 本地写入，可能需要审批
    case externalAction        // 外部操作，必须审批
}
```

**设计理由**：
- 只读操作安全，无需审批
- 本地写入影响本地数据，可能需要审批
- 外部操作影响外部系统，必须审批

### 3. 子进程隔离

所有工具执行都通过 SubprocessSupervisor 管理：

**优势**：
- 统一的子进程管理
- 超时保护
- 优雅终止
- 进程组管理

### 4. 参数验证

工具执行前验证参数有效性：

**优势**：
- 提前发现错误
- 提供清晰的错误消息
- 防止无效执行

## 核心组件

### ShellTool

**职责**: 执行 Shell 命令

**关键特性**：
- 支持任意 Shell 命令
- 捕获 stdout 和 stderr
- 超时保护
- 副作用级别：externalAction

**执行流程**:

```mermaid
sequenceDiagram
    participant Registry as ToolRegistry
    participant ShellTool as ShellTool
    participant Supervisor as SubprocessSupervisor
    participant ShellProcess as /bin/sh

    Registry->>ShellTool: execute(arguments)
    ShellTool->>ShellTool: 验证参数
    ShellTool->>ShellTool: 构建命令
    ShellTool->>Supervisor: run(SubprocessRequest)
    Supervisor->>ShellProcess: 启动 /bin/sh -c
    ShellProcess-->>Supervisor: CommandResult
    Supervisor-->>ShellTool: CommandResult
    ShellTool->>ShellTool: 格式化结果
    ShellTool-->>Registry: AgentToolExecutionResult
```

**参数**:
- `command`: 要执行的 Shell 命令

**副作用级别**: externalAction（必须审批）

### AppleScriptTool

**职责**: 执行 AppleScript 脚本

**关键特性**：
- 支持 AppleScript 和 JXA
- 捕获执行结果
- 超时保护
- 副作用级别：externalAction

**执行流程**:

```mermaid
sequenceDiagram
    participant Registry as ToolRegistry
    participant AppleScript as AppleScriptTool
    participant Supervisor as SubprocessSupervisor
    participant osascript as /usr/bin/osascript

    Registry->>AppleScript: execute(arguments)
    AppleScript->>AppleScript: 验证参数
    AppleScript->>AppleScript: 构建 osascript 命令
    AppleScript->>Supervisor: run(SubprocessRequest)
    Supervisor->>osascript: 启动 osascript
    osascript-->>Supervisor: CommandResult
    Supervisor-->>AppleScript: CommandResult
    AppleScript->>AppleScript: 解析结果
    AppleScript-->>Registry: AgentToolExecutionResult
```

**参数**:
- `script`: AppleScript 脚本内容
- `language`: 脚本语言（AppleScript 或 JavaScript）

**副作用级别**: externalAction（必须审批）

### ShortcutTool

**职责**: 触发 macOS 快捷指令

**关键特性**：
- 通过快捷指令名称触发
- 支持传递输入参数
- 捕获执行结果
- 超时保护
- 副作用级别：externalAction

**执行流程**:

```mermaid
sequenceDiagram
    participant Registry as ToolRegistry
    participant Shortcut as ShortcutTool
    participant Supervisor as SubprocessSupervisor
    participant shortcuts as /usr/bin/shortcuts

    Registry->>Shortcut: execute(arguments)
    Shortcut->>Shortcut: 验证参数
    Shortcut->>Shortcut: 构建 shortcuts 命令
    Shortcut->>Supervisor: run(SubprocessRequest)
    Supervisor->>shortcuts: 启动 shortcuts run
    shortcuts-->>Supervisor: CommandResult
    Supervisor-->>Shortcut: CommandResult
    Shortcut->>Shortcut: 解析结果
    Shortcut-->>Registry: AgentToolExecutionResult
```

**参数**:
- `name`: 快捷指令名称
- `input`: 输入参数（可选）

**副作用级别**: externalAction（必须审批）

## 工具注册

### DefaultToolRegistryFactory

**职责**: 创建默认工具注册表

**实现**:

```swift
struct DefaultToolRegistryFactory {
    static func makeDefaultRegistry(
        subprocessSupervisor: SubprocessSupervisor
    ) -> ToolRegistry {
        let registry = ToolRegistry()
        
        registry.register(ShellTool(subprocessSupervisor: subprocessSupervisor))
        registry.register(AppleScriptTool(subprocessSupervisor: subprocessSupervisor))
        registry.register(ShortcutTool(subprocessSupervisor: subprocessSupervisor))
        
        return registry
    }
}
```

## 关键设计决策

### 决策 1：协议驱动

**问题**: 如何定义工具接口？

**选择**: 使用 AgentTool 协议

**理由**：
- 统一的工具接口
- 易于扩展新工具
- 便于测试和模拟

**影响**：
- 所有工具实现 AgentTool 协议
- ToolRegistry 通过协议调用工具
- 易于添加新工具

### 决策 2：副作用级别

**问题**: 如何区分工具的安全级别？

**选择**: 基于副作用级别的分类

**理由**：
- 只读操作安全，无需审批
- 本地写入影响本地数据，可能需要审批
- 外部操作影响外部系统，必须审批

**影响**：
- 每个工具定义副作用级别
- AgentApprovalGuard 根据级别决定是否需要审批
- 用户可配置审批策略

### 决策 3：子进程隔离

**问题**: 如何执行工具？

**选择**: 通过 SubprocessSupervisor 管理子进程

**理由**：
- 统一的子进程管理
- 超时保护
- 优雅终止
- 进程组管理

**影响**：
- 所有工具通过 SubprocessSupervisor 执行
- 使用 SubprocessScope 区分不同类型的进程
- 支持按 scope 终止进程

### 决策 4：参数验证

**问题**: 如何处理无效参数？

**选择**: 工具执行前验证参数

**理由**：
- 提前发现错误
- 提供清晰的错误消息
- 防止无效执行

**影响**：
- 每个工具实现参数验证逻辑
- 抛出 AgentToolError.invalidArguments
- 错误消息回填给 LLM

## 数据流

### 工具执行数据流

```mermaid
sequenceDiagram
    participant Orchestrator as AgentOrchestrator
    participant Registry as ToolRegistry
    participant Tool as AgentTool 实现
    participant Supervisor as SubprocessSupervisor
    participant Process as 子进程

    Orchestrator->>Registry: execute(call: AgentToolCall)
    Registry->>Registry: 查找工具
    Registry->>Tool: execute(arguments)
    
    Tool->>Tool: 验证参数
    alt 参数无效
        Tool-->>Registry: throw AgentToolError.invalidArguments
        Registry-->>Orchestrator: throw AgentToolError.invalidArguments
    else 参数有效
        Tool->>Supervisor: run(SubprocessRequest)
        Supervisor->>Process: 启动子进程
        Process-->>Supervisor: CommandResult
        Supervisor-->>Tool: CommandResult
        Tool->>Tool: 格式化结果
        Tool-->>Registry: AgentToolExecutionResult
        Registry-->>Orchestrator: AgentToolExecutionResult
    end
```

## 扩展点

### 添加新工具

1. 实现 `AgentTool` 协议
2. 定义工具的副作用级别
3. 实现 `execute` 方法
4. 在 `DefaultToolRegistryFactory` 中注册
5. 更新系统提示词（如果需要）

**示例**:

```swift
struct FileReadTool: AgentTool {
    let subprocessSupervisor: SubprocessSupervisor
    
    var definition: AgentToolDefinition {
        AgentToolDefinition(
            name: "file_read",
            summary: "读取文件内容",
            sideEffectLevel: .readOnly,
            inputSchema: JSONValue.object([
                "path": .string(description: "文件路径")
            ])
        )
    }
    
    func execute(arguments: [String: String]) async throws -> AgentToolExecutionResult {
        guard let path = arguments["path"] else {
            throw AgentToolError.invalidArguments("缺少 path 参数")
        }
        
        // 实现文件读取逻辑
        // ...
        
        return AgentToolExecutionResult(
            summary: "读取文件 \(path)",
            rawOutput: content
        )
    }
}
```

### 自定义副作用级别

扩展 `AgentSideEffectLevel` 枚举，添加新的级别。

### 自定义参数验证

在工具的 `execute` 方法中实现自定义验证逻辑。

## 依赖关系

- **Process 模块**: 使用 SubprocessSupervisor 管理子进程
- **Agent 模块**: 实现 AgentTool 协议

## 性能考虑

1. **子进程隔离**: 每个工具调用在独立子进程中执行
2. **超时保护**: 防止长时间运行的命令
3. **进程组管理**: 支持批量终止

## 安全考虑

1. **副作用级别**: 基于副作用级别的审批策略
2. **参数验证**: 防止注入攻击
3. **超时保护**: 防止长时间阻塞
4. **进程隔离**: 工具执行在独立进程中

## 工具定义示例

### ShellTool

```json
{
  "name": "shell",
  "summary": "执行 Shell 命令",
  "sideEffectLevel": "externalAction",
  "parameters": {
    "type": "object",
    "properties": {
      "command": {
        "type": "string",
        "description": "要执行的 Shell 命令"
      }
    },
    "required": ["command"]
  }
}
```

### AppleScriptTool

```json
{
  "name": "applescript",
  "summary": "执行 AppleScript 脚本",
  "sideEffectLevel": "externalAction",
  "parameters": {
    "type": "object",
    "properties": {
      "script": {
        "type": "string",
        "description": "AppleScript 脚本内容"
      },
      "language": {
        "type": "string",
        "description": "脚本语言（AppleScript 或 JavaScript）",
        "enum": ["AppleScript", "JavaScript"]
      }
    },
    "required": ["script"]
  }
}
```

### ShortcutTool

```json
{
  "name": "shortcut",
  "summary": "触发 macOS 快捷指令",
  "sideEffectLevel": "externalAction",
  "parameters": {
    "type": "object",
    "properties": {
      "name": {
        "type": "string",
        "description": "快捷指令名称"
      },
      "input": {
        "type": "string",
        "description": "输入参数（可选）"
      }
    },
    "required": ["name"]
  }
}
```
