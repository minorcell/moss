# Session 与 Turn 模型设计

## 定义

### Session（会话）

从 Moss 折叠态（compact notch）展开到展开态的一次打开。  
触发点：`NotchController` 中的 `expandAndFocus()`。

- 每次展开都是一个**全新的 session**。
- Session 之间**不共享对话记录**，每次打开都是全新起点，类似 Siri。
- Session 在 notch 收起或用户退出时结束。

### Turn（轮次）

一次 session 内，用户发送一条消息 → agent 执行 → 返回结果的完整循环。

- 一个 session 包含一到多个 turn。
- 同一 session 内的 turn 共享对话上下文（模型能看到本次打开内的所有历史消息）。
- **不同 session 的 turn 对话记录互不可见。**

---

## 上下文作用域

| 作用域             | 内容                                       | 跨 session 保留？ |
| ------------------ | ------------------------------------------ | ----------------- |
| **Session 内对话** | 本次打开内的完整 user/assistant 消息对     | ❌ 否             |
| **当前时间**       | 由 orchestrator 在每个 turn 开始时自动注入 | N/A               |

---

## 现状 vs. 目标

### 当前实现

1. `AgentSessionModel` 在 app 启动时创建一次，整个生命周期不销毁。
2. `init` 时从 SQLite 加载最近 24 条 turn，构建 `conversationContext`。
3. 展开/收起 notch 对 `conversationContext` **没有任何影响**。
4. 每条 turn 完成后追加到 `conversationContext`（上限 24 条消息）。
5. 结果：任意 session 中的每个 turn 都能看到所有历史 session 的完整对话。

### 目标实现

1. `AgentSessionModel` 仍然可以常驻（它管理运行状态）。
2. **Session 启动时**（`expandAndFocus` 触发），将 `conversationContext` 重置为 `[]`。
3. Session 内的 turn 照常累积到 `conversationContext`。
4. Session 结束（收起）后，本次 session 的对话上下文不再保留。
5. **`recentMemory` 不再传入**——新 session 完全干净，没有任何跨 session 的上下文。

---

## 需要改动的地方

### 代码

**`AgentSessionModel`**

- 移除 `init` 中从 DB 加载 `conversationContext` 的逻辑（启动时不再预加载历史）。
- 新增 `func startSession()` 方法，执行 `conversationContext = []`。

**`NotchController.expandAndFocus()`**

- 在 `presentationState != .expanded` 时（即真正的新开，而非已展开状态下的重新聚焦）调用 `sessionModel.startSession()`。

**`AgentSessionModel.finishTask`**

- 保持现有逻辑不变——完成的 turn 继续追加到 `conversationContext`，这对 session 内多轮对话是正确的。

---

## 不需要改动的地方

- `ConversationTurn` 模型与 SQLite 持久化逻辑正确，turn 仍需保存（历史记录功能可能用到）。
- `AgentOrchestrator.makeInitialMessageHistory` 中已经自动注入当前时间戳，系统提示词**不需要**再指示模型"调用工具查时间"。
