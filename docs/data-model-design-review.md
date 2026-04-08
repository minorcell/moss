# Data Model Design Review

## 现状概览

### 数据库表（7张）

```
configuration      — 单行单例：外观 + 键盘配置 + Agent 行为参数 + current_provider_id
providers          — LLM provider 配置
session_events     — 扁平事件日志（对话消息 + LLM 请求/响应/错误），按 day_key 分组
agent_tasks        — Agent 任务父记录
agent_steps        — 每个任务的执行步骤（子）
tool_invocations   — 工具调用记录（task+step 的子）
approvals          — 审批决策记录（task 的子）
```

### 内存模型（AgentSessionModel）

```
currentTask: AgentTaskRecord?        — 当前正在运行的任务
taskSteps: [AgentStepRecord]         — 当前任务的步骤（内存）
archivedTurnMessages: [AgentTurnMessage] — 本次启动内已完成的 turn（内存，不持久化）
conversationContext: [ChatCompletionsMessageRequest] — 注入 LLM 的多轮上下文（从 session_events 恢复）
```

---

## 设计问题

### 1. 核心抽象不清：Task ≠ Turn ≠ Session

代码中存在四个重叠的术语，没有明确的层级关系：

| 术语           | 代码中用法                                              | 实际含义                                                    |
| -------------- | ------------------------------------------------------- | ----------------------------------------------------------- |
| `Session`      | `AgentSessionModel`、`SessionJournal`、`session_events` | 全局 App 状态 / 一天 / LLM 日志流                           |
| `Task`         | `AgentTaskRecord`、`agent_tasks`                        | 实际上是一个对话 **Turn**（用户发一条消息，Agent 回复一次） |
| `Turn`         | `AgentTurnMessage`（UI 层）                             | UI 展示单元，与 Task 是 1:1 关系                            |
| `Conversation` | `conversationContext`（内存变量）                       | 注入 LLM 的多轮历史                                         |

**根本问题：`AgentTaskRecord` 就是一个 Turn**。
用户发送 goal → Agent 执行（可能多步）→ 返回最终消息。这是一次 turn，不是一个独立的 "task"。
用 "task" 命名让人误以为这是一个复杂的、可调度的、独立生命周期的工作单元——但实际上它与一条用户消息严格绑定。

---

### 2. 两套历史系统并行，数据重复

同一份对话内容被存了两遍：

**`session_events` 存储：**

```
conversation.message (role: user,      content: "帮我查天气")
conversation.message (role: assistant, content: "当前北京气温...")
```

**`agent_tasks` 存储：**

```
goal          = "帮我查天气"
final_message = "当前北京气温..."
```

两者描述的是完全相同的数据。差异只是 `session_events` 以 role/content 格式存（便于重注入 LLM），`agent_tasks` 以 goal/final_message 存（便于 UI 展示和 recent memory）。

**带来的问题：**

- `appendConversationIfNeeded()` 在任务完成时额外写一遍 `session_events`，而 `agent_tasks` 里已经有相同数据
- `loadRecentAgentTaskSummaries()` 从 `agent_tasks` 读 recent memory，`loadConversationMessages()` 从 `session_events` 读 LLM 上下文——同一份数据通过两条路径分别读取

---

### 3. "按天分组"是任意的，且实际上只读当天

`session_events` 的核心设计是按 `day_key`（`YYYY-MM-DD`）分组。但：

```swift
// loadConversationMessages() 只读今天的数据
try SQLitePersistence.bindText(Self.dayKey(for: .now), at: 1, to: statement, db: db)
```

**历史各天的 `session_events` 从不被用于 LLM 上下文。**

历史数据唯一的用途是 `loadSessionDaySummaries()`——用于在 Settings 界面展示"可删除的历史记录"列表。这意味着：

- 绝大多数历史 session 数据（尤其是 `llm.request`/`llm.response` 这类调试日志）只是静默积累，没有任何读取路径
- "按天分组" 这个设计决策完全是由 UI 的删除功能驱动的，不是由功能需求驱动

---

### 4. `agent_steps`、`tool_invocations`、`approvals` 只写不读

这三张表在 `SessionJournal` 中只有写入路径，**没有任何读取路径**：

- `appendAgentStep()` → 写，无对应的读
- `logToolInvocation()` → 写，无对应的读
- `logApproval()` → 写+更新，无对应的读

步骤数据在内存中（`taskSteps: [AgentStepRecord]`）驱动 UI，持久化到这三张表里的数据目前没有被读回来用于任何功能。

**这三张表目前是纯日志/审计用途**，但按照关系型数据库的范式设计，增加了不必要的复杂度。

---

### 5. `configuration` 表职责混乱

单行 `configuration` 表混合了三类无关的设置：

```sql
-- 外观相关（UI/notch 显示）
compact_status, compact_side_width, compact_show_leading_logo, compact_show_status_icon

-- 输入相关（键盘快捷键行为）
keyboard_trigger_mode, keyboard_trigger_timing

-- Agent 行为相关（运行时参数）
agent_max_steps, agent_step_timeout_seconds, agent_approval_policy

-- 引用关系
current_provider_id → providers.id
```

这在数据库层面是反范式的：三种完全不同的关注点被强制合并进一张表，原因只是"都是配置"。

---

### 6. `archivedTurnMessages` 不持久化，重启丢失

`AgentSessionModel.archivedTurnMessages` 是纯内存的已完成 turn 列表，App 重启后全部丢失。
UI 展示的历史对话气泡在重启后消失。而数据库里其实有完整的 `agent_tasks` 数据，只是没有读取路径将其恢复到 UI。

---

## 建议设计

### 核心概念重命名

| 旧名              | 建议                 | 理由                                       |
| ----------------- | -------------------- | ------------------------------------------ |
| `AgentTaskRecord` | `ConversationTurn`   | 一次用户输入 + 一次 Agent 响应 = 一个 turn |
| `session_events`  | 废弃或合并入 `turns` | 功能与 turns 重叠                          |
| `agent_tasks`     | `turns`              | 对应新的 `ConversationTurn` 概念           |
| `SessionJournal`  | `ConversationStore`  | 职责边界更清晰                             |

### 建议的数据库结构（3张表）

```sql
-- 1. LLM provider 配置
CREATE TABLE providers (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    base_url TEXT NOT NULL,
    env_api_key TEXT NOT NULL,
    model_id TEXT NOT NULL,
    is_current INTEGER NOT NULL DEFAULT 0  -- 替代 configuration.current_provider_id
);

-- 2. App 外观与行为设置（重命名 configuration，拆掉 current_provider_id）
CREATE TABLE settings (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    compact_status TEXT NOT NULL,
    compact_side_width REAL NOT NULL,
    compact_show_leading_logo INTEGER NOT NULL,
    compact_show_status_icon INTEGER NOT NULL,
    keyboard_trigger_mode TEXT NOT NULL DEFAULT 'function_key',
    keyboard_trigger_timing TEXT NOT NULL DEFAULT 'default',
    agent_max_steps INTEGER NOT NULL DEFAULT 6,
    agent_step_timeout_seconds INTEGER NOT NULL DEFAULT 40,
    agent_approval_policy TEXT NOT NULL DEFAULT 'requireForAnySideEffect',
    updated_at TEXT NOT NULL
);

-- 3. 对话历史（每行 = 一个 turn）
CREATE TABLE turns (
    id TEXT PRIMARY KEY,                    -- UUID
    goal TEXT NOT NULL,                     -- 用户输入
    run_state TEXT NOT NULL,                -- completed / failed / cancelled
    final_message TEXT,                     -- Agent 最终回复
    failure_message TEXT,
    provider_id TEXT,                       -- 执行时使用的 provider
    model_id TEXT,                          -- 执行时使用的 model
    steps_json TEXT,                        -- [AgentStepRecord] 序列化为 JSON
    context_messages_json TEXT,             -- 注入 LLM 的历史上下文（role/content 数组）
    started_at TEXT NOT NULL,
    completed_at TEXT
);
```

### 合并后的功能映射

| 当前功能                    | 旧数据来源                                    | 新数据来源                               |
| --------------------------- | --------------------------------------------- | ---------------------------------------- |
| 恢复 LLM 上下文（多轮历史） | `session_events` (今天, conversation.message) | `turns` 最近 N 条的 goal + final_message |
| Recent memory 注入          | `agent_tasks`                                 | `turns`                                  |
| UI 历史气泡恢复             | 无（内存，重启丢失）                          | `turns`（重启后可恢复）                  |
| 步骤展示                    | `agent_steps`（内存）                         | `turns.steps_json`（可恢复）             |
| 调试日志（LLM 请求/响应）   | `session_events` (llm.request/response)       | 可考虑写文件日志，不入主库               |
| 工具调用审计                | `tool_invocations`                            | 可合入 `turns.steps_json`                |
| 审批记录                    | `approvals`                                   | 可合入 `turns.steps_json`                |

---

## 关于截图中的错误

"Agent loop error: The model service returned no usable text" 来自 `AgentOrchestrator.swift:269`，是 LLM 调用层面的错误（API 返回了无法解析的响应），与数据库设计无关。可能是 provider 的 API key 配置或者模型响应格式问题。
