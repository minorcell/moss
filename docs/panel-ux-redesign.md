# Moss 面板 UX 重设计方案

## 背景与目标

当前面板存在三个核心痛点：

1. **遮挡问题**：面板高度偏大，执行任务时容易遮住 Moss 正在操作的 App 窗口。
2. **工具列表噪音**：调用多个工具时面板内容膨胀，状态 icon 堆叠，视觉嘈杂。
3. **折叠体验不足**：执行长任务时面板不会自动退让，缺少折叠态的上下文信息。

重设计目标：**保持信息密度，降低视觉噪音，在任务执行期间主动让路。**

---

## 一、展开态（Expanded）重设计

### 1.1 整体高度缩减

| 参数            | 当前   | 目标          |
| --------------- | ------ | ------------- |
| ScrollView 高度 | 220pt  | ~160pt        |
| 面板整体高度    | ~340pt | ~270pt        |
| 宽度            | 580pt  | 580pt（不变） |

**实现位置**：`ExpandedNotchView.swift` 中 `.frame(height: 220)` 改为约 `160`。

### 1.2 只展示"当前 Turn"，不展示历史

**重要前提：UI 显示层与模型上下文层完全分离**

| 字段                  | 类型                                                   | 用途                                   |
| --------------------- | ------------------------------------------------------ | -------------------------------------- |
| `turnMessages`        | `[AgentTurnMessage]`（由 `ConversationTurn` 计算得出） | **纯 UI 渲染**，面板中显示什么         |
| `conversationContext` | `[ChatCompletionsMessageRequest]`                      | **LLM 上下文记忆**，发给模型的消息历史 |

两者完全独立。缩减 `turnMessages` 的显示范围（只展示当前 Turn）**不会影响模型记忆**，`conversationContext` 依然通过 `trimContext`/`fullReset` 独立管理生命周期。这是本设计的核心前提。

**行为描述**：

- 无论 `archivedTurns` 有多少条，展开面板时**永远只渲染当前 Turn 的 user 问题 + Moss 的回复**。
- 完成/关闭后再次打开，若已进入新 Turn，则展示新 Turn；若没有新 Turn，仅展示上次 Turn 的最终结果（不展示全部历史）。

**数据层变更**：

- `AgentSessionModel.turnMessages` 当前返回 `archivedTurns + currentTurn`（最多 3 条，见 `messages.suffix(3)`）。
- 改为只返回 `currentTurnMessage`，去掉 archived turns 的渲染。
- `AgentTaskOverviewView` 中的 `ForEach(model.turnMessages)` 改为只渲染 `model.currentTurnMessage`。

**设计意图**：面板是"当前操作的上下文窗口"，不是历史记录查看器。历史对话记录可通过设置/历史页单独访问。

### 1.3 工具展示简化："动态单条"模式

**现有行为**：每个工具调用完成后作为一行留在列表中，带状态 icon（clock / checkmark / xmark 等），列表越来越长。

**新行为**：

#### 执行中（turn in progress）

- 工具区域**只显示一行**：当前正在执行的工具（最新一条 `.tool(status: .running)` 类型的 line）。
- 内容格式：`[工具 icon] 工具名称`，无状态色彩，无 running/completed 区分。
- 采用 `contentTransition(.identity)` + 位移动画，工具切换时原地动态替换，视觉上像"当前进度指示器"而非列表。

#### 完成后（turn completed / failed）

- 工具区域**折叠为一行摘要**：`已执行 x 个工具`（灰色小字）。
- 展示最终消息（`.final` 或 `.failure`）。

**数据层**：`AgentSessionModel` 新增计算属性：

```swift
var activeToolLine: AgentTurnLine? // 当前正在运行的工具行（取最新 .running 状态）
var completedToolCount: Int        // 已完成的工具调用数量
```

**视图层**：

- `MossTurnMessageView` 内部区分 `isTurnRunning` 两种渲染路径：
  - **Running 路径**：`ActiveToolIndicatorView`（单行动态工具）+ reasoning/streaming 文本（若有）。
  - **Settled 路径**：`Text("已执行 \(n) 个工具")` 摘要行 + 最终消息文本。
- 工具 icon 从工具名称动态映射（复用 `AgentTurnLineRowView` 的 `iconName` 逻辑），不展示状态色。

---

## 二、折叠态（Compact）重设计

### 2.1 执行时自动折叠

**触发条件**：任务开始执行（`runState` 变为 `.executing`）后，延迟约 **2 秒**自动触发折叠，前提是：

- 用户没有在面板内进行输入或滚动操作（不在交互中）。
- 没有 `pendingApproval`（等待批准时必须保持展开）。
- `runState` 不是 `.planning`（planning 阶段短暂过渡，不应立即折叠）。

**当前阻止自动折叠的条件**（`NotchInteractionMonitor.shouldPreventAutoCollapse`）：

```swift
(sessionModel.isLoading ?? false) || sessionModel.pendingApproval != nil
```

这条逻辑会阻止任务执行时折叠，需要**修改为**只有 `pendingApproval != nil` 时才阻止，并在 `NotchController` 中独立实现"执行开始后 2 秒自动折叠"逻辑。

**实现位置**：`NotchController.swift`，在 `consume(event:)` 路径下监听 `runState == .executing`，触发延迟折叠任务。

### 2.2 折叠态展示当前上下文

**当前行为**：折叠态 Trailing 区域展示系统状态（时间/电量等）。

**新行为（任务执行中）**：

| runState           | Leading（Logo 区域）           | Trailing（右侧文字）                |
| ------------------ | ------------------------------ | ----------------------------------- |
| `.idle`            | Moss Logo（静止）              | 系统状态（时间/电量，保持现有逻辑） |
| `.planning`        | Moss Logo（慢速旋转）          | `"Planning"`                        |
| `.executing`       | 当前工具 SF Symbol（动态切换） | `"Running"`                         |
| `.waitingApproval` | `hand.raised.fill`             | `"Approve"`                         |
| `.completed`       | `checkmark.seal.fill`          | `"Done"`                            |
| `.failed`          | `xmark.octagon.fill`           | `"Failed"`                          |

**执行中的工具 icon 切换**：

- Trailing 区域文字改为工具名称缩写或工具 icon，随 `activeToolLine` 变化而 `contentTransition` 切换。
- 例如：执行截图工具时显示 `camera.fill`；执行终端工具时显示 `terminal`；执行浏览器工具时显示 `globe`。
- 工具名称 → SF Symbol 映射表（新增 `ToolIconMapper.swift`）。

**数据层**：`AgentSessionModel` 新增：

```swift
var compactRuntimeSymbolName: String  // 折叠态当前 icon（现有 statusIconName 的增强版，执行时动态取 activeToolLine 的 icon）
var compactRuntimeDisplayText: String // 折叠态右侧文字（现有 compactRuntimeValueText 的增强版）
```

---

## 三、展开/折叠状态机完整设计

### 3.0 现有机制梳理

**现有折叠触发路径**（`NotchInteractionMonitor`）：

1. 鼠标离开 notch 窗口 → 680ms 后自动折叠
2. App 失去焦点 → 680ms 后自动折叠
3. 按下 Escape → 立即折叠

**现有阻止折叠条件**（`shouldPreventAutoCollapse`）：

```swift
(sessionModel.isLoading ?? false) || sessionModel.pendingApproval != nil
```

**核心问题**：`isLoading == true` 时阻止了一切自动折叠，导致 Moss 执行任务时面板无法退让，遮挡被操作的窗口。

---

### 3.1 状态空间

**`NotchPresentationState`**（现有，`NotchController.presentationState`）：

```
hidden | compact | expanded
```

**`AgentRunState`**（现有）：

```
idle | planning | executing | waitingApproval | completed | failed | cancelled
```

**新增：`CompactOrigin`**（需新增到 `NotchController`）：

```swift
enum CompactOrigin {
    case userInitiated   // 用户主动折叠（Escape、鼠标离开、App 失焦）
    case systemWorking   // 系统因任务执行而自动折叠
}
```

`compactOrigin` 只在 `presentationState == .compact` 时有意义，决定任务结束后是否需要系统自动展开。

---

### 3.2 所有触发事件

| ID  | 事件                                | 来源                 |
| --- | ----------------------------------- | -------------------- |
| U1  | 用户按键盘快捷键 / 点击 status item | 用户主动             |
| U2  | 用户点击 compact 区域               | 用户主动             |
| U3  | 用户按 Escape                       | 用户主动             |
| U4  | 鼠标离开 notch + 680ms 计时器到期   | 用户被动（失去关注） |
| U5  | App 失去焦点 + 680ms 计时器到期     | 用户被动             |
| A1  | `runState` → `.planning`            | Agent 事件           |
| A2  | `runState` → `.executing`           | Agent 事件           |
| A3  | `pendingApproval` 被设置（非 nil）  | Agent 事件           |
| A4  | `runState` → `.completed`           | Agent 事件           |
| A5  | `runState` → `.failed`              | Agent 事件           |
| A6  | `runState` → `.cancelled`           | Agent 事件           |

---

### 3.3 状态转移表

#### 当前状态：`expanded`

| 事件                 | 目标状态          | compactOrigin    | 条件                                       | 备注                                                                                                                         |
| -------------------- | ----------------- | ---------------- | ------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------------- |
| U3 (Escape)          | `compact`         | `.userInitiated` | 无                                         | 立即折叠，包括 executing 时                                                                                                  |
| U4 (鼠标离开计时器)  | `compact`         | `.userInitiated` | `pendingApproval == nil`                   | **修改**：移除 `isLoading` 限制                                                                                              |
| U5 (App 失焦计时器)  | `compact`         | `.userInitiated` | `pendingApproval == nil`                   | 同上                                                                                                                         |
| A1 (→ planning)      | `expanded`        | —                | —                                          | 保持展开，用户刚提交需要视觉确认                                                                                             |
| A2 (→ executing)     | `compact`（延迟） | `.systemWorking` | `pendingApproval == nil` && 鼠标不在窗口内 | **新增**：进入 executing 时触发 `evaluateAutoCollapse()`；若鼠标已在窗口外则 680ms 后折叠，若鼠标在窗口内则等鼠标离开再走 U4 |
| A3 (pendingApproval) | `expanded`        | —                | —                                          | 已在展开，保持；**同时阻止** U4/U5 继续触发                                                                                  |
| A4 (→ completed)     | `expanded`        | —                | —                                          | 保持展开，用户可读取结果                                                                                                     |
| A5 (→ failed)        | `expanded`        | —                | —                                          | 保持展开，用户需要关注                                                                                                       |
| A6 (→ cancelled)     | `expanded`        | —                | —                                          | 用户刚取消，保持展开                                                                                                         |

#### 当前状态：`compact`（任意 origin）

| 事件                 | 目标状态      | 条件 | 备注                                                 |
| -------------------- | ------------- | ---- | ---------------------------------------------------- |
| U1 / U2（用户展开）  | `expanded`    | 无   | 始终允许，清除 compactOrigin                         |
| A1 (→ planning)      | `compact`     | —    | 保持折叠，compact 视图更新为 "Planning"              |
| A2 (→ executing)     | `compact`     | —    | 已折叠，compact 视图切换工具 icon                    |
| A3 (pendingApproval) | `expanded`    | 无   | **新增**：强制展开，无论 origin 是什么，需要用户决策 |
| A4 (→ completed)     | `compact`     | —    | 保持折叠，compact 显示 "Done"；**不自动展开**        |
| A5 (→ failed)        | 取决于 origin | 见下 | —                                                    |
| A6 (→ cancelled)     | `compact`     | —    | 保持折叠，compact 显示 "Stop"                        |

**A5（failed）的 origin 区分**：

| compactOrigin    | 目标状态   | 理由                                                     |
| ---------------- | ---------- | -------------------------------------------------------- |
| `.systemWorking` | `expanded` | 系统为任务折叠的，失败时用户可能不知道在等；需要主动提醒 |
| `.userInitiated` | `compact`  | 用户主动选择不看，尊重这个决定；compact 显示 "Failed"    |

---

### 3.4 关键设计决策与理由

**决策 1：planning 阶段不自动折叠**

Planning 通常很短（< 2s），用户刚提交，需要即时视觉确认"已收到"。此时折叠会让用户感到请求被无视。

**决策 2：executing 阶段通过鼠标位置判断，不使用固定延迟**

进入 `.executing` 时调用 `evaluateAutoCollapse()`：

- 若鼠标**在** notch 内 → 不折叠，等鼠标离开后走 U4 路径（用户在观看）
- 若鼠标**已不在** notch 内 → 680ms 计时器 → 折叠（用户不在看，主动退让）

这比"固定 2 秒延迟"更自然，折叠时机取决于用户是否在关注，而不是任务执行了多久。

**决策 3：`shouldPreventAutoCollapse` 保留 `pendingApproval` 和 `planning` 两个条件**

```swift
// 从：
(sessionModel.isLoading ?? false) || sessionModel.pendingApproval != nil
// 改为：
sessionModel.pendingApproval != nil || sessionModel.runState == .planning
```

这是解锁执行时自动折叠的关键改动。`pendingApproval` 期间仍必须阻止折叠（用户必须看到审批卡片）。`runState == .planning` 期间也需阻止折叠——planning 是从用户提交输入到进入 executing 的短暂过渡阶段，此时若立即折叠会让用户感觉操作无响应；进入 executing 后才允许按鼠标位置判断是否自动折叠。

**决策 4：completed 不自动展开**

任务完成是"无需立即处理"的事件，不应中断用户当前的操作流。compact 视图显示 "Done" 足够。若用户想看详情，主动展开即可。

**决策 5：failed 的展开取决于 origin**

若系统为执行折叠了面板（`compactOrigin == .systemWorking`），用户可能正在做别的事完全不知道，失败应该主动提醒。若是用户自己折叠的（`compactOrigin == .userInitiated`），说明他不想被打扰，尊重这个意图。

**决策 6：pendingApproval 无条件展开，忽略 origin**

审批是必须用户参与的强交互。等待用户主动发现并展开风险太高——完全可能用户盯着 Moss 操作的 App 窗口，根本没有注意到 compact 区域变化。

---

### 3.5 实现要点

**`NotchController.swift` 变更**：

```swift
// 新增属性
private var compactOrigin: CompactOrigin = .userInitiated

// showCompact 增加 origin 参数
private func showCompact(origin: CompactOrigin) async {
    guard presentationState != .compact else { return }
    if presentationState == .expanded {
        sessionModel.onCollapse()
    }
    await notch.compact()
    presentationState = .compact
    compactOrigin = origin
    applyDarkAppearanceToNotchWindow()
}

// 新增：响应 runState 变化（通过 withObservationTracking 循环观测）
private func handleRunStateChange(_ newState: AgentRunState) {
    switch newState {
    case .executing:
        // 进入执行，触发基于鼠标位置的延迟折叠
        interactionMonitor?.evaluateAutoCollapse()
    case .failed:
        guard presentationState == .compact, compactOrigin == .systemWorking else { return }
        handleExpandAndFocus()
    default:
        break
    }
}

// 新增：响应 pendingApproval 变化
private func handlePendingApprovalChange(_ approval: AgentPendingApproval?) {
    guard approval != nil, presentationState == .compact else { return }
    handleExpandAndFocus()
}
```

**`NotchInteractionMonitor.swift` 变更**：

```swift
// shouldPreventAutoCollapse 闭包的调用方改为：
shouldPreventAutoCollapse: { [weak self] in
    guard let self else { return false }
    return self.sessionModel.pendingApproval != nil
        || self.sessionModel.runState == .planning
}
```

**观测机制**：`NotchController` 通过 `withObservationTracking` 循环监听 `sessionModel.runState` 和 `sessionModel.pendingApproval` 的变化，在 `start()` 时启动。

---

## 四、改动范围总结

### 视图层（Sources/UI/）

| 文件                          | 改动                                                                 |
| ----------------------------- | -------------------------------------------------------------------- |
| `ExpandedNotchView.swift`     | ScrollView 高度由 220 → 160                                          |
| `AgentTaskOverviewView.swift` | 移除历史 turns 渲染，只展示 current turn；重构工具展示为单条动态模式 |
| `CompactTrailingView.swift`   | 执行中时展示工具 icon + 工具名/running 文字，替代系统状态            |
| `CompactLeadingView.swift`    | 执行中时 Logo 切换为当前工具 icon 或保持 Logo 旋转                   |

### 数据层（Sources/Model/）

| 文件                      | 改动                                                                                                                                                 |
| ------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------- |
| `AgentSessionModel.swift` | 新增 `activeToolLine`、`completedToolCount`；修改 `turnMessages` 只返回当前 turn；`compactRuntimeValueText`/`compactRuntimeSymbolName` 感知工具 icon |

### 控制层（Sources/Notch/ + Sources/Input/）

| 文件                            | 改动                                                                                |
| ------------------------------- | ----------------------------------------------------------------------------------- |
| `NotchController.swift`         | 新增执行中 2 秒自动折叠逻辑；新增 `pendingApproval`/`failed` 自动展开逻辑           |
| `NotchInteractionMonitor.swift` | 修改 `shouldPreventAutoCollapse`，移除 `isLoading` 条件（改为 `pendingApproval != nil \|\| runState == .planning`） |

### 新增文件

| 文件                                                | 内容                          |
| --------------------------------------------------- | ----------------------------- |
| `Sources/UI/ActiveToolIndicatorView.swift`          | 执行中单条工具动态指示器视图  |
| `Sources/Tools/ToolIconMapper.swift`（或放 Model/） | 工具名称 → SF Symbol 名称映射 |

---

## 五、优先级与分阶段实施

### Phase 1（核心体验，高优）

1. 执行中自动折叠（2 秒延迟）
2. 折叠态展示工具 icon + running 状态
3. `pendingApproval` 时自动展开
4. 面板高度缩减

### Phase 2（信息密度优化）

5. 只展示当前 Turn（移除历史渲染）
6. 工具展示改为单条动态模式
7. 完成后显示"已执行 x 个工具"摘要

### Phase 3（精细化）

8. 工具名称 → SF Symbol 完整映射
9. `failed` 时自动展开
10. 折叠 → 展开的过渡动画优化
