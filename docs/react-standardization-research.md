# Moss Agent 标准化调研：最小 ReAct 循环

日期：2026-04-08  
目标：给 Moss 落一版“简单、标准、可维护”的 ReAct 循环（而非提示词模拟工具调用）

## 1. 结论先行

当前 Moss 的 ReAct 主问题不在“有无循环”，而在“循环的协议层不标准”：

- 现在是“把工具定义写进 prompt + 模型输出 JSON 文本 + 本地解析 JSON”
- 不是“LLM 原生 tool calling（tools schema + tool_call/tool_result 消息）”

这会导致：

- 工具调用鲁棒性差（依赖模型严格遵守文本协议）
- 可观测性差（tool call 与最终文本混在同一流）
- 错误语义混乱（缺信息也容易被判 failed）

建议改成最小标准形态：

1. LLM 请求带 `tools`（JSON Schema）  
2. 以原生 `tool_call`/`tool_result` 驱动循环  
3. 失败边界收敛：仅系统级失败判 fail，业务可恢复错误回填 tool_result 让模型自修

---

## 2. 现状（Moss）调研

## 2.1 当前工具传递方式（非标准）

Moss 当前不是通过 API `tools` 参数传工具，而是文本拼接：

- 工具定义来自 `ToolRegistry.allDefinitions()`  
- planner 把工具列表渲染成纯文本塞进 user prompt  
- 模型需返回约定 JSON（`status/tool_call/final/failed`）  
- 本地用 parser 解析为 `AgentDecision`

关键位置：

- 工具文本渲染：[LLMAgentPlanner.swift](/Users/mcell/workspace/agents/moss/Sources/Agent/LLMAgentPlanner.swift)
- 请求体无 `tools` 字段：
  - [ResponsesAPIModels.swift](/Users/mcell/workspace/agents/moss/Sources/LLM/ResponsesAPIModels.swift)
  - [ChatCompletionsModels.swift](/Users/mcell/workspace/agents/moss/Sources/LLM/ChatCompletionsModels.swift)
- JSON 文本解析决策：[AgentDecisionParser.swift](/Users/mcell/workspace/agents/moss/Sources/Agent/AgentDecisionParser.swift)

## 2.2 当前循环状态机（实现上偏复杂）

状态：`idle/planning/executing/waitingApproval/completed/failed/cancelled`  
循环核心：`planning -> decision -> tool/final/failed`

问题点：

- “planning/executing”是运行细节状态，过早暴露为一等状态，UI/逻辑耦合偏重
- 缺信息场景常走 `failed`，与产品语义冲突
- 工具执行失败立即终止，没有给模型自恢复机会

关键位置：

- [AgentOrchestrator.swift](/Users/mcell/workspace/agents/moss/Sources/Agent/AgentOrchestrator.swift)
- [AgentStateMachine.swift](/Users/mcell/workspace/agents/moss/Sources/Agent/AgentStateMachine.swift)

---

## 3. 参考实现（mini-claude-code）

## 3.1 标准接口抽象（推荐）

`mini-claude-code` 的 provider 层是标准化且简洁的：

- `Request` 包含 `Messages + Tools`
- `ToolDefinition` 包含 `InputSchema`（结构化 schema）
- `Response` 包含 `Message + StopReason + Usage`
- `Message` 显式支持 `tool_calls` 与 `tool_call_id`

关键位置：

- [provider.go](/Users/mcell/workspace/agents/mini-claude-code/internal/provider/provider.go)

## 3.2 OpenAI 适配（标准 tool 参数）

OpenAI 请求中直接塞 `tools`，并读取 `finish_reason == tool_calls`：

- 请求：`payload["tools"] = toOpenAITools(req.Tools)`
- 响应：从 `message.tool_calls` 解析工具调用

关键位置：

- [openai.go](/Users/mcell/workspace/agents/mini-claude-code/internal/provider/openai.go)

## 3.3 最小 ReAct 循环（简洁）

核心循环非常直接：

1. 发 `messages + tools`
2. 追加 assistant 消息
3. 若无 `tool_calls` -> 结束
4. 有则执行工具并追加 `role=tool` 消息
5. 下一轮继续，直到 `maxSteps`

关键位置：

- [agent.go](/Users/mcell/workspace/agents/mini-claude-code/internal/core/agent.go)

这就是“最小可用、标准协议”的 ReAct。

---

## 4. 官方规范对照（关键结论）

OpenAI（Function/Tool Calling）：

- 工具调用是多步对话：传 tools -> 收 tool call -> 执行 -> 回传 tool output -> 再请求
- 函数工具使用 JSON Schema 定义参数

参考：

- [OpenAI Function Calling Guide](https://platform.openai.com/docs/guides/function-calling)
- [OpenAI Chat Completions Reference](https://platform.openai.com/docs/api-reference/chat/create)
- [OpenAI Responses vs Chat Completions](https://platform.openai.com/docs/guides/responses-vs-chat-completions)

Anthropic（Tool Use）：

- 请求传 `tools + input_schema`
- 响应 `stop_reason=tool_use` 时执行工具并以 `tool_result` 回传

参考：

- [Anthropic: Implement Tool Use](https://docs.anthropic.com/en/docs/agents-and-tools/tool-use/implement-tool-use)

---

## 5. Moss 的“最小标准 ReAct”建议

## 5.1 建议的最小数据模型

统一消息结构（内部）：

- `system/user/assistant/tool`
- assistant 可带 `tool_calls[]`
- tool 消息带 `tool_call_id` 与结构化 output

统一工具定义：

- `name`
- `description`
- `inputSchema`（JSON Schema object）
- `sideEffectLevel`

LLM 响应抽象：

- `assistantText`
- `toolCalls[]`
- `stopReason`
- `usage`

## 5.2 建议的最小循环

```text
append(user)
for step in 1..maxSteps:
  resp = llm.complete(messages, tools)
  append(assistant resp)

  if resp.toolCalls is empty:
    return completed

  for each toolCall:
    if requiresApproval(toolCall):
      wait approval
      if rejected:
        append(tool_result is_error="user_rejected")
        continue  // 让模型改策略，而不是直接 fail

    result = execute(toolCall)
    append(tool_result{ok/error, payload})

return failed(max_steps_exceeded)
```

## 5.3 失败边界（建议）

仅以下判定 `failed`：

1. 模型请求失败/解析失败（协议级）
2. 循环步数耗尽
3. 致命执行错误（不可恢复）

不要直接判 `failed` 的场景：

- 信息不足需要澄清（应返回普通 assistant 问句）
- 用户拒绝某次工具操作（tool_result 标记拒绝，让模型重规划）
- 工具业务错误（作为 tool_result error 回填，优先尝试自修）

---

## 6. 对当前 Moss 的具体改造建议（按顺序）

P0（先做）：

1. 引入原生 `tools` 参数（Responses/Chat 任选一条主线）  
2. 删除 `AgentDecisionParser` 的“文本 JSON 协议”主路径  
3. 工具定义从 `inputSchemaHint: String` 升级为 `inputSchema: [String: Any]`  
4. Loop 改成“看 tool_calls 决策”，而不是“看 status JSON 决策”

P1：

5. 状态机简化为：
- `idle/running/waitingApproval/completed/failed/cancelled`
- `planning/executing` 下沉为 step 标签，不做全局状态

6. 失败语义拆分：
- `needsUserInput`
- `toolErrorRecoverable`
- `fatalError`

P2：

7. 抽象 provider 协议层（参考 mini-claude-code `provider.Request/Response`）

---

## 7. 你现在可以拍板的两件事

1. 是否同意先上 P0：把工具调用协议标准化（tools schema + tool_call/tool_result）  
2. 是否同意把“用户拒绝/信息不足”从 `failed` 语义中剥离

如果你确认，我下一步可以直接给出一版最小重构 patch 列表（按文件和接口变更顺序）。
