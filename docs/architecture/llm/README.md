# LLM 模块架构设计

## 模块职责

LLM 模块负责与大语言模型 API 进行通信，提供流式和非流式的对话完成功能。该模块支持 OpenAI 兼容的 Chat Completions API 和通用的 `/responses` 兜底接口（OpenAI-style Responses API），并实现了流式响应处理。

## 设计理念

### 1. 流式优先

优先使用流式 API 提供实时反馈，改善用户体验：

**优势**：
- 实时反馈 AI 思考过程
- 减少感知延迟
- 支持语音流式合成
- 更自然的对话体验

### 2. 标准协议兼容

支持 OpenAI 兼容的 Chat Completions API，使用原生 tool calling：

**优势**：
- 标准协议，鲁棒性高
- 工具调用和文本分离
- 支持多个工具调用
- 易于切换 LLM 提供商

### 3. 自动降级

当 Chat Completions API 失败时，自动降级到 Responses API：

**优势**：
- 提高兼容性
- 支持不同提供商
- 优雅的错误处理

### 4. Actor 模式

使用 Actor 确保并发安全：

**优势**：
- 编译时并发安全保证
- 避免手动管理锁
- 降低显式并发同步管理复杂度

## 核心组件

### LLMClient

**职责**: LLM API 客户端，管理 API 连接和通信

**关键特性**：
- 基于 Actor 的并发安全
- 支持流式和非流式两种模式
- 自动降级策略
- 工具调用支持
- 超时处理

**架构设计**:

```mermaid
classDiagram
    class LLMClient {
        - configuration: LLMConfiguration
        - session: URLSession
        + makeDefault() LLMClient?
        + streamReply(messages, onDelta)
        + completeAgentStep(messages, tools) AgentLLMCompletion
        + streamAgentStep(messages, tools, onDelta) AgentLLMCompletion
        - stream(path, body, onPayload)
        - consumeStream(bytes, onPayload)
        - request(path, body) Response
        - makeRequest(path, body) URLRequest
    }
    
    class LLMConfiguration {
        + providerID: String
        + providerName: String
        + baseURL: URL
        + model: String
        + apiKey: String
        + load(environment, configurationStore) LLMConfiguration?
    }
    
    LLMClient --> LLMConfiguration
```

### LLMConfiguration

**职责**: 管理 LLM 提供商配置

**配置来源**：
- SQLiteConfigurationStore：提供商信息（baseURL、modelID、envAPIKey）
- 环境变量：API 密钥

**加载流程**:

```mermaid
flowchart TD
    Start([开始]) --> LoadStore[从 SQLiteConfigurationStore 加载配置]
    LoadStore --> HasProvider{有当前提供商?}
    HasProvider -->|否| ReturnNull[返回 nil]
    HasProvider -->|是| ParseURL[解析 baseURL]
    ParseURL --> ValidURL{URL 有效?}
    ValidURL -->|否| ReturnNull
    ValidURL -->|是| ReadEnv[读取环境变量 API 密钥]
    ReadEnv --> HasKey{密钥存在且非空?}
    HasKey -->|否| ReturnNull
    HasKey -->|是| CreateConfig[创建 LLMConfiguration]
    CreateConfig --> ReturnConfig[返回配置]
    ReturnNull --> End([结束])
    ReturnConfig --> End
```

## 流式响应处理

### SSE 流式处理

LLMClient 使用 URLSession 的 bytes API 处理 Server-Sent Events (SSE) 流：

```swift
func stream<Body: Encodable>(
    path: String,
    body: Body,
    onPayload: @escaping (Data) async throws -> Void
) async throws {
    let (bytes, response) = try await session.bytes(for: request)
    
    try await consumeStream(bytes: bytes) { payload in
        try await onPayload(payload)
    }
}

private func consumeStream(
    bytes: URLSession.AsyncBytes,
    onPayload: @escaping (Data) async throws -> Void
) async throws {
    for try await line in bytes.lines {
        let trimmedLine = line.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // 解析 SSE 格式: data: {...}
        if trimmedLine.hasPrefix("data:") {
            let payloadText = String(trimmedLine.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            guard let payloadData = payloadText.data(using: .utf8) else { continue }
            try await onPayload(payloadData)
        }
    }
}
```

**设计理由**：
- URLSession.bytes API 提供异步流式读取
- 逐行解析 SSE 格式
- 自动处理网络错误和超时

### 工具调用流式缓冲

流式响应中工具调用是分块到达的，需要缓冲后组装：

```swift
struct StreamToolCallBuffer {
    var id: String = ""
    var name: String = ""
    var arguments: String = ""
}

// 在流式处理中
for toolDelta in delta.toolCalls ?? [] {
    var buffer = toolBuffers[toolDelta.index] ?? StreamToolCallBuffer()
    if let id = toolDelta.id { buffer.id = id }
    if let name = toolDelta.function?.name { buffer.name += name }
    if let args = toolDelta.function?.arguments { buffer.arguments += args }
    toolBuffers[toolDelta.index] = buffer
}

// 流结束后组装完整的工具调用
let toolCalls = toolBuffers
    .sorted { $0.key < $1.key }
    .map { _, buffer in
        AgentToolCall(
            id: buffer.id,
            name: buffer.name,
            arguments: parseArgumentsJSON(buffer.arguments),
            argumentsJSON: buffer.arguments
        )
    }
```

**设计理由**：
- 工具调用的 id、name、arguments 可能分多次到达
- 使用 index 确保顺序
- 流结束后统一组装

## API 降级策略

### 降级流程

```mermaid
flowchart TD
    Start([开始]) --> TryChatCompletions[尝试 Chat Completions API]
    TryChatCompletions --> ChatSuccess{成功?}
    ChatSuccess -->|是| ReturnSuccess[返回结果]
    ChatSuccess -->|否| CheckCancel{是取消错误?}
    CheckCancel -->|是| ThrowCancel[抛出 CancellationError]
    CheckCancel -->|否| TryResponses[尝试 Responses API]
    TryResponses --> ResponsesSuccess{成功?}
    ResponsesSuccess -->|是| ReturnSuccess
    ResponsesSuccess -->|否| ThrowError[抛出原始错误]
    ReturnSuccess --> End([结束])
    ThrowCancel --> End
    ThrowError --> End
```

**实现**:

```swift
func streamReply(
    messages: [ChatCompletionsMessageRequest],
    onDelta: @Sendable @escaping (String) async -> Void
) async throws {
    do {
        try await streamFromChatCompletions(messages: messages, onDelta: onDelta)
    } catch {
        if error is CancellationError {
            throw error
        }
        
        // 降级到 Responses API
        try await streamFromResponsesAPI(messages: messages, onDelta: onDelta)
    }
}
```

**设计理由**：
- Chat Completions 是标准协议，优先尝试
- Responses API 作为兼容性备选
- 取消错误不降级，直接抛出

## 支持的 API

### 1. Chat Completions API

OpenAI 兼容的聊天完成 API，支持流式响应和工具调用。

**端点**: `POST /chat/completions`

**请求格式**:
```json
{
  "model": "gpt-4",
  "messages": [
    {"role": "system", "content": "..."},
    {"role": "user", "content": "..."}
  ],
  "tools": [
    {
      "type": "function",
      "function": {
        "name": "tool_name",
        "description": "工具描述",
        "parameters": {"type": "object", ...}
      }
    }
  ],
  "stream": true
}
```

**响应格式（流式）**:
```
data: {"choices":[{"delta":{"content":"Hello"}}]}
data: {"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"name":"tool_name","arguments":"{}"}}]}}]}
data: [DONE]
```

### 2. Responses API

通用 `/responses` 响应接口，用于兼容性降级。

**端点**: `POST /responses`

**请求格式**:
```json
{
  "model": "claude-3",
  "input": "用户输入",
  "stream": true
}
```

## 数据流

### 流式响应数据流

```mermaid
sequenceDiagram
    participant Orchestrator as AgentOrchestrator
    participant LLMClient as LLMClient
    participant API as LLM API
    participant Callback as onDelta 回调

    Orchestrator->>LLMClient: streamAgentStep(messages, tools, onDelta)
    LLMClient->>LLMClient: 构建 ChatCompletionsRequest
    LLMClient->>API: POST /chat/completions (stream: true)
    
    loop 流式响应
        API-->>LLMClient: SSE 数据块
        LLMClient->>LLMClient: 解析 ChatCompletionsStreamChunk
        LLMClient->>LLMClient: 累积文本和工具调用
        LLMClient->>Callback: onDelta(文本增量)
    end
    
    LLMClient->>LLMClient: 解析完整的工具调用
    LLMClient-->>Orchestrator: AgentLLMCompletion
```

## 关键设计决策

### 决策 1：使用 Actor 模式

**问题**: 如何确保并发安全？

**选择**: 使用 Swift Actor

**理由**：
- Actor 提供编译时并发安全保证
- 避免手动管理锁的复杂性
- 通过 Actor 隔离减少显式锁管理复杂度
- 符合 Swift 6 并发模型

**影响**：
- LLMClient 是 Actor
- 跨 Actor 调用自动序列化
- 无需担心数据竞争

### 决策 2：流式优先

**问题**: 如何提供更好的用户体验？

**选择**: 优先使用流式 API

**理由**：
- 实时反馈 AI 思考过程
- 减少感知延迟
- 支持语音流式合成
- 更自然的对话体验

**影响**：
- LLMClient 实现流式响应处理
- UI 显示流式文本预览
- VoiceSynthesisService 支持流式播放

### 决策 3：自动降级

**问题**: 如何提高兼容性？

**选择**: Chat Completions 失败时自动降级到 Responses API

**理由**：
- 支持不同提供商
- 优雅的错误处理
- 提高可用性

**影响**：
- 实现降级策略
- 需要支持两种 API 格式
- 增加测试复杂度

### 决策 4：工具调用缓冲

**问题**: 如何处理流式工具调用？

**选择**: 使用缓冲区组装完整调用

**理由**：
- 工具调用分块到达
- 需要按 index 排序
- 流结束后统一组装

**影响**：
- 实现 StreamToolCallBuffer
- 增加内存使用
- 增加代码复杂度

## 错误处理

### 错误分类

```swift
enum LLMClientError: LocalizedError {
    case invalidResponse                    // 无效的响应格式
    case nonSuccessfulHTTPStatus(Int, String) // HTTP 错误状态
    case emptyModelResponse                  // 空响应
    case decodingFailure(String)             // 解码失败
}
```

### 错误处理策略

1. **网络错误**: 抛出 LLMClientError，由上层处理
2. **解码错误**: 抛出 LLMClientError.decodingFailure
3. **空响应**: 抛出 LLMClientError.emptyModelResponse
4. **取消错误**: 抛出 CancellationError，不降级

## 扩展点

### 添加新的 LLM 提供商

1. 在 SQLiteConfigurationStore 中添加提供商配置
2. 确保提供商 API 兼容 OpenAI 格式
3. 如需特殊处理，扩展 LLMClient

### 自定义流式处理

继承或修改 `consumeStream` 方法以支持不同的流式格式。

### 添加新的 API 端点

在 LLMClient 中添加新的请求方法，遵循现有的 `request` 和 `stream` 模式。

## 依赖关系

- **Persistence 模块**: 提供配置存储（SQLiteConfigurationStore）
- **Agent 模块**: 使用 LLMClient 实现 AgentStepCompleting 协议

## 性能考虑

1. **流式响应**: 减少感知延迟
2. **Actor 序列化**: 避免锁竞争
3. **连接复用**: URLSession 默认复用连接
4. **缓冲策略**: 控制内存使用

## 安全考虑

1. **API 密钥**: 从环境变量读取，不硬编码
2. **HTTPS**: 建议使用 HTTPS
3. **超时保护**: 防止长时间阻塞
4. **输入验证**: 验证请求参数
