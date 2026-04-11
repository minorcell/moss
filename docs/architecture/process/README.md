# Process 模块架构设计

## 模块职责

Process 模块负责子进程的管理，为工具执行和语音合成提供进程管理能力。主要职责包括：

1. **子进程启动**: 启动和管理子进程
2. **输出捕获**: 捕获 stdout 和 stderr
3. **进程终止**: 优雅或强制终止进程
4. **进程组管理**: 支持进程组和批量终止
5. **超时保护**: 防止进程长时间运行
6. **回调通知**: 进程终止时通知

## 设计理念

### 1. Actor 模式

使用 Actor 确保并发安全：

**优势**：
- 编译时并发安全保证
- 避免手动管理锁
- 自动序列化访问

### 2. 作用域隔离

使用 SubprocessScope 区分不同类型的进程：

**优势**：
- 按类型管理进程
- 支持批量终止
- 清晰的进程分类

### 3. 优雅终止

支持优雅终止策略：

**优势**：
- 给进程清理时间
- 先 SIGTERM 后 SIGKILL
- 可配置宽限期

### 4. 回调通知

进程终止时通过回调通知：

**优势**：
- 异步处理
- 支持多个监听者
- 解耦进程管理和业务逻辑

## 核心组件

### SubprocessSupervisor

**职责**: 管理子进程生命周期

**关键特性**：
- 基于 Actor 的并发安全
- 支持同步和异步启动
- 进程组管理
- 优雅终止策略
- 回调通知

**架构设计**:

```mermaid
classDiagram
    class SubprocessSupervisor {
        - runningProcesses: [UUID: ManagedProcess]
        + run(request) CommandResult
        + start(request, onTermination) SubprocessHandle
        + terminate(handle, policy)
        + terminate(scope, policy)
        + terminateAll(policy)
        + runningSnapshot() [RunningProcessSnapshot]
        - startInternal(request, completion, onTermination) SubprocessHandle
        - recordTermination(handleID, result)
        - applyTermination(policy, to process)
        - sendSignal(signal, to process)
    }
    
    class ManagedProcess {
        + handle: SubprocessHandle
        + process: Process
        + scope: SubprocessScope
        + executable: String
        + arguments: [String]
        + startedAt: Date
        + completion: SubprocessCompletion?
        + onTermination: callback
        + processIdentifier: Int32
        + usesProcessGroup: Bool
    }
    
    class SubprocessCompletion {
        - result: CommandResult?
        - waiters: [CheckedContinuation]
        + wait() CommandResult
        + resolve(result)
    }
    
    SubprocessSupervisor --> ManagedProcess
    SubprocessSupervisor --> SubprocessCompletion
```

**执行流程**:

```mermaid
sequenceDiagram
    participant Caller as 调用者
    participant Supervisor as SubprocessSupervisor
    participant Completion as SubprocessCompletion
    participant Process as Process

    Caller->>Supervisor: run(request)
    Supervisor->>Supervisor: 创建 SubprocessCompletion
    Supervisor->>Supervisor: startInternal(request, completion, nil)
    Supervisor->>Supervisor: 创建 Process
    Supervisor->>Supervisor: 配置 stdout/stderr 管道
    Supervisor->>Process: 设置 terminationHandler
    Supervisor->>Process: run()
    
    Process->>Process: 执行命令
    Process-->>Supervisor: 进程终止
    Supervisor->>Completion: resolve(result)
    Completion-->>Caller: CommandResult
```

### SubprocessRequest

**职责**: 描述子进程请求

**属性**:
- `executable`: 可执行文件路径
- `arguments`: 命令行参数
- `scope`: 进程作用域
- `captureOutput`: 是否捕获输出
- `createSeparateProcessGroup`: 是否创建独立进程组

### SubprocessHandle

**职责**: 子进程句柄，用于标识和控制进程

**属性**:
- `id`: 唯一标识符

### SubprocessScope

**职责**: 进程作用域，用于分类管理

**枚举值**:
- `toolExecution`: 工具执行
- `voicePlayback`: 语音播放
- `custom(String)`: 自定义作用域

## 关键设计决策

### 决策 1：Actor 模式

**问题**: 如何确保并发安全？

**选择**: 使用 Swift Actor

**理由**：
- Actor 提供编译时并发安全保证
- 避免手动管理锁
- 自动序列化访问

**影响**：
- SubprocessSupervisor 是 Actor
- 所有方法自动序列化
- 无需担心数据竞争

### 决策 2：作用域隔离

**问题**: 如何分类管理进程？

**选择**: 使用 SubprocessScope

**理由**：
- 按类型管理进程
- 支持批量终止
- 清晰的进程分类

**影响**：
- 每个进程分配作用域
- 支持按作用域终止
- 便于清理特定类型的进程

### 决策 3：优雅终止

**问题**: 如何终止进程？

**选择**: 先 SIGTERM 后 SIGKILL

**理由**：
- 给进程清理时间
- 先尝试优雅终止
- 超时后强制终止

**影响**：
- 实现 termThenKill 策略
- 可配置宽限期
- 确保进程最终终止

### 决策 4：回调通知

**问题**: 如何通知进程终止？

**选择**: 使用回调

**理由**：
- 异步处理
- 支持多个监听者
- 解耦进程管理和业务逻辑

**影响**：
- start 方法支持 onTermination 回调
- 进程终止时调用回调
- 支持同步等待（run 方法）

### 决策 5：进程组管理

**问题**: 如何终止进程及其子进程？

**选择**: 使用进程组

**理由**：
- 可以终止整个进程树
- 防止子进程成为孤儿进程
- 更彻底的清理

**影响**：
- 可选创建独立进程组
- 终止时发送信号到进程组
- 使用 setpgid 系统调用

## 数据流

### 同步执行流程

```mermaid
sequenceDiagram
    participant Caller as 调用者
    participant Supervisor as SubprocessSupervisor
    participant Completion as SubprocessCompletion
    participant Process as Process

    Caller->>Supervisor: run(request)
    Supervisor->>Completion: 创建 SubprocessCompletion
    Supervisor->>Process: 创建并启动进程
    Caller->>Completion: wait()
    
    Process->>Process: 执行命令
    Process-->>Supervisor: terminationHandler
    Supervisor->>Completion: resolve(result)
    Completion-->>Caller: CommandResult
```

### 异步执行流程

```mermaid
sequenceDiagram
    participant Caller as 调用者
    participant Supervisor as SubprocessSupervisor
    participant Process as Process

    Caller->>Supervisor: start(request, onTermination)
    Supervisor->>Process: 创建并启动进程
    Supervisor-->>Caller: SubprocessHandle
    
    Process->>Process: 执行命令
    Process-->>Supervisor: terminationHandler
    Supervisor->>Caller: onTermination(result)
```

### 终止流程

```mermaid
sequenceDiagram
    participant Caller as 调用者
    participant Supervisor as SubprocessSupervisor
    participant Process as Process

    Caller->>Supervisor: terminate(handle, policy)
    Supervisor->>Supervisor: 查找进程
    alt policy == immediateKill
        Supervisor->>Process: SIGKILL
    else policy == termThenKill
        Supervisor->>Process: SIGTERM
        Supervisor->>Supervisor: 等待宽限期
        Supervisor->>Process: SIGKILL（如果仍在运行）
    end
```

## 扩展点

### 添加新的作用域

扩展 `SubprocessScope` 枚举，添加新的作用域类型。

### 自定义终止策略

扩展 `SubprocessTerminationPolicy` 枚举，添加新的策略。

### 添加进程监控

在 SubprocessSupervisor 中添加进程状态监控功能。

## 依赖关系

- 无外部依赖，使用 Foundation.Process

## 性能考虑

1. **Actor 序列化**: 避免锁竞争
2. **进程池**: 可考虑实现进程池复用
3. **输出缓冲**: 控制输出缓冲大小

## 安全考虑

1. **命令验证**: 验证可执行文件路径
2. **参数转义**: 防止命令注入
3. **权限控制**: 确保进程权限适当
4. **资源限制**: 可考虑添加资源限制（CPU、内存）
