# Computer Use 增强设计方案

## 背景与问题

### 当前能力

Moss 目前的应用操控能力依赖三种工具：

| 工具 | 技术路径 | 局限性 |
|------|---------|--------|
| `run_applescript` | osascript / JXA | 只能控制支持脚本化的 App（有 `tell application` 字典的） |
| `run_shell` | /bin/sh | 只能启动 App、粗粒度操控，无法读取 UI 状态 |
| `run_shortcut` | shortcuts CLI | 依赖用户预建的 Shortcut，适用场景有限 |

### 核心缺陷

1. **覆盖率低**：大量现代 App（如 Electron 应用、原生 SwiftUI App）不提供 AppleScript 字典，无法被脚本化控制。
2. **无 UI 感知**：Agent 无法读取任意 App 的界面结构（当前显示了什么文字、有哪些按钮），只能盲目执行。
3. **交互精度差**：只能靠 AppleScript 模拟"菜单命令"，无法精确点击特定 UI 元素。
4. **读写割裂**：没有统一的"先读取 UI 状态 → 再执行操作"的闭环工具。

---

## 解决方案：基于 Accessibility API 的语义化 UI 交互

### 核心思路

macOS 的 **Accessibility API（AXUIElement）** 以树状结构暴露任意 App 的完整 UI 元素，包括：
- 每个元素的角色（button / staticText / textField / …）
- 标题、描述、值、帮助文字
- 支持的 Actions（press / focus / increment / …）
- 元素的可见性、enabled 状态

`AXSwift`（`https://github.com/tmandry/AXSwift`）是 AXUIElement 的 Swift 封装，AXSwiftDemo 已验证以下能力：

```
查找 App → 激活窗口 → 遍历 UI 树 → 定位元素 → 执行 Action → 读取结果
```

这条路径**不依赖 App 是否可脚本化**，覆盖几乎所有原生 macOS App。

### 与现有方案的对比

```
AppleScript     →  只有"字典"里的 App
AXUIElement     →  所有 App（有 Accessibility 权限即可）
截图 + Vision   →  像素级，不稳定，需要 vision model，延迟高
```

AXUIElement 是**语义层**（元素有意义的 label/role），而非像素层，是三种方案中最稳定、精准的。

---

## 新增 Accessibility 模块

### 模块定位

新建 `Sources/Accessibility/` 模块，专职处理 AXUIElement 相关能力：

```
Sources/
  Accessibility/
    AXApplicationBridge.swift      # 对 AXSwift 的封装层，async/await 化
    AXElementSnapshot.swift        # UI 快照数据结构（可序列化为 JSON 给 LLM）
    AXPermissionCheck.swift        # 辅助功能权限检查与引导
    AXQueryTool.swift              # AgentTool: 读取 UI 树
    AXActionTool.swift             # AgentTool: 执行 UI 操作（点击/输入）
    AXFocusedAppTool.swift         # AgentTool: 读取当前聚焦 App 的信息
```

### 依赖引入

在 `Package.swift` 中添加 AXSwift：

```swift
.package(url: "https://github.com/tmandry/AXSwift", from: "0.3.0")
```

并将 `AXSwift` 加入 moss target 的 `dependencies`。

---

## 工具设计

### 工具 1：`ax_query_ui`

**作用**：读取指定 App 的 UI 元素树，返回结构化快照，让 LLM 理解当前界面。

**输入 Schema**：

```json
{
  "app_name": "string (可选，App 名称如 'Safari'；省略时使用当前聚焦 App)",
  "bundle_id": "string (可选，如 'com.apple.Safari'；优先级高于 app_name)",
  "max_depth": "integer (可选，遍历深度，默认 5，防止超大树)",
  "filter_roles": ["button", "textField", "staticText", "..."] // 可选，只返回指定角色的元素
}
```

**输出示例**：

```json
{
  "app": "Calculator",
  "bundle_id": "com.apple.calculator",
  "window": "计算器",
  "elements": [
    {
      "id": "e1",
      "role": "button",
      "label": "全部清除",
      "description": "全部清除",
      "enabled": true,
      "actions": ["press"]
    },
    {
      "id": "e2",
      "role": "staticText",
      "label": "0",
      "value": "0"
    },
    {
      "id": "e3",
      "role": "button",
      "label": "1",
      "description": "1",
      "enabled": true,
      "actions": ["press"]
    }
  ]
}
```

**副作用级别**：`readOnly`（只读 UI，不产生副作用）

**设计要点**：
- 元素赋予稳定的短 ID（`e1`, `e2`, …），LLM 后续动作直接引用这些 ID
- 智能裁剪：自动过滤不可见、disabled 状态或无意义角色的元素
- 限制输出大小：超大 UI 树（如复杂浏览器）截断并返回摘要提示

---

### 工具 2：`ax_perform_action`

**作用**：对 `ax_query_ui` 返回的元素执行操作（点击按钮、聚焦输入框、输入文字）。

**输入 Schema**：

```json
{
  "app_name": "string (可选)",
  "bundle_id": "string (可选)",
  "element_description": "string (自然语言描述目标元素，如 '全部清除按钮')",
  "action": "press | focus | type | increment | decrement",
  "value": "string (action 为 type 时必填，要输入的文本)"
}
```

**输出示例**：

```json
{
  "success": true,
  "element": { "role": "button", "label": "全部清除" },
  "action": "press"
}
```

**副作用级别**：`localWrite`（修改 App 状态，需要审批）

**设计要点**：
- LLM 用自然语言描述目标元素，工具内部做模糊匹配（label / description / role 组合）
- `type` action 使用 CGEvent 键盘模拟，而非 AXValue 直接写入（更通用）
- 执行前自动验证元素仍可见且 enabled，避免竞态
- 匹配失败时，返回最接近的候选元素列表，让 LLM 自我修正

---

### 工具 3：`ax_focused_app`

**作用**：快速获取当前聚焦 App 的基本信息和活跃窗口标题，无需指定 App 名称。

**输入 Schema**：无参数

**输出示例**：

```json
{
  "app": "Safari",
  "bundle_id": "com.apple.Safari",
  "pid": 1234,
  "front_window": "GitHub - tmandry/AXSwift",
  "windows": ["GitHub - tmandry/AXSwift", "Google"]
}
```

**副作用级别**：`readOnly`

**用途**：Agent 不知道用户在用什么 App 时，先调这个工具，再决定下一步。

---

## 典型 ReAct 工作流

以 **"帮我在计算器里算 123 + 456"** 为例：

```
[用户] 帮我用计算器算 123 + 456

[LLM → Tool] ax_focused_app
  → { app: "Finder", bundle_id: "com.apple.finder" }

[LLM → Shell] open -a Calculator
  → 计算器已启动

[LLM → Tool] ax_query_ui(app_name: "Calculator", filter_roles: ["button", "staticText"])
  → { elements: [ {id:"e1", role:"button", label:"全部清除"}, {id:"e2", role:"staticText", value:"0"}, ... ] }

[LLM → Tool] ax_perform_action(app_name:"Calculator", element_description:"全部清除按钮", action:"press")
  → { success: true }

[LLM → Tool] ax_perform_action(app_name:"Calculator", element_description:"1 按钮", action:"press") × 3次
  → ...

[LLM → Tool] ax_perform_action(app_name:"Calculator", element_description:"加号按钮", action:"press")
[LLM → Tool] ax_perform_action(app_name:"Calculator", element_description:"4 按钮", action:"press") × 3次
[LLM → Tool] ax_perform_action(app_name:"Calculator", element_description:"等于按钮", action:"press")

[LLM → Tool] ax_query_ui(app_name:"Calculator", filter_roles:["staticText"])
  → { elements: [ {role:"staticText", value:"579"} ] }

[LLM → 用户] 计算结果是 579。
```

整个过程 Agent **全程感知 UI 状态**，基于语义元素操作，不依赖坐标或 AppleScript 字典。

---

## AXApplicationBridge 设计

`AXApplicationBridge` 是对 AXSwift 的 async/await 封装，隔离第三方库，也是测试注入点：

```swift
protocol AXApplicationBridgeProtocol: Sendable {
    // 获取正在运行的 App
    func runningApplication(bundleID: String) async throws -> AXRunningApp?
    func focusedApplication() async throws -> AXRunningApp?
    
    // 读取 UI 快照
    func queryElements(
        in app: AXRunningApp,
        maxDepth: Int,
        filterRoles: [String]?
    ) async throws -> [AXElementSnapshot]
    
    // 执行操作
    func performAction(
        _ action: AXAction,
        on element: AXElementSnapshot,
        in app: AXRunningApp
    ) async throws
    
    // 键盘输入
    func typeText(_ text: String, in app: AXRunningApp) async throws
}
```

### AXElementSnapshot

可序列化为 JSON 传递给 LLM，也用于元素定位：

```swift
struct AXElementSnapshot: Codable, Sendable {
    let id: String              // 快照内稳定 ID
    let role: String            // AXRole 字符串
    let label: String?          // AXTitle
    let description: String?    // AXDescription
    let value: String?          // AXValue（转为字符串）
    let help: String?           // AXHelp
    let isEnabled: Bool
    let actions: [String]       // 支持的 AXAction 列表
    let children: [AXElementSnapshot]?  // 子元素（可选，由 max_depth 控制）
}
```

---

## 权限处理

Accessibility 权限是用户级别的明确授权，需要引导流程：

### 权限检查时机

1. 首次使用 `ax_*` 工具时，`AXPermissionCheck` 检查 `AXIsProcessTrusted()`
2. 未授权时返回特定错误码，不尝试执行
3. `AgentOrchestrator` 捕获该错误，通过 `AgentOrchestratorEvent` 通知 UI

### 用户引导

UI 层收到权限缺失事件时，展示引导卡片：

```
⚠️  需要辅助功能权限
Moss 需要"辅助功能"权限才能读取和操控其他 App 的界面。

[打开系统设置 → 辅助功能]   [了解更多]
```

引导用户前往 **系统设置 → 隐私与安全 → 辅助功能** 授权 Moss。

---

## 安全模型

### 副作用分级

| 工具 | 副作用级别 | 默认审批 |
|------|----------|---------|
| `ax_focused_app` | readOnly | 不需要 |
| `ax_query_ui` | readOnly | 不需要 |
| `ax_perform_action` (press/focus) | localWrite | 需要审批 |
| `ax_perform_action` (type) | localWrite | 需要审批 |

### 操作限制

- **禁止操作系统级 UI**：过滤 `com.apple.loginwindow`、`com.apple.SecurityAgent` 等系统安全对话框
- **禁止操作 Moss 自身**：避免 Agent 操控自己的 UI 形成循环
- **rate limiting**：单次 ReAct 循环中 `ax_perform_action` 调用上限（默认 20 次），防止失控

### 审批信息展示

`ax_perform_action` 的审批请求应展示清晰的操作摘要：

```
Moss 想要：
在"Calculator"中点击 "全部清除" 按钮

[批准]  [拒绝]
```

---

## 与现有工具的协作

AXSwift 工具不替代现有工具，而是与其互补：

```
任务类型                          推荐工具
────────────────────────────────────────────────────
读取/操控非脚本化 App              ax_query_ui + ax_perform_action
读取/操控可脚本化 App（日历等）    run_applescript（更简洁）
启动 App                         run_shell (open -a)
文件操作、系统信息                 run_shell
批量/复杂自动化流程                run_shortcut
```

LLM 通过系统 prompt 了解各工具的适用场景，自主选择最合适的组合。

---

## 实现计划

### Phase 1：核心能力（MVP）

1. 添加 AXSwift 依赖到 `Package.swift`
2. 实现 `AXApplicationBridge`（封装 AXSwift，async/await）
3. 实现 `AXElementSnapshot` 数据结构及序列化
4. 实现 `AXPermissionCheck`（权限检查 + 错误类型）
5. 实现 `ax_query_ui` 工具（read-only，快速可用）
6. 实现 `ax_focused_app` 工具（read-only）
7. 在 `DefaultToolRegistryFactory` 中注册新工具
8. 更新 `prompts/system.md` 中工具使用指引

### Phase 2：操作能力

9. 实现 `ax_perform_action` 工具（press / focus）
10. 实现键盘输入（CGEvent，集成进 `ax_perform_action` 的 type action）
11. UI 层增加 Accessibility 权限缺失的引导卡片
12. `AgentApprovalPolicy` 中增加 ax action 的审批逻辑

### Phase 3：稳健性

13. 元素模糊匹配算法优化（label + description + role 多维度评分）
14. 大 UI 树裁剪策略（超过阈值时只返回可交互元素）
15. 错误自愈：元素消失/位置变化时返回候选列表让 LLM 重试
16. 单元测试：Mock `AXApplicationBridgeProtocol` 覆盖各工具逻辑
17. 集成测试：针对计算器 App 的端到端测试（仅在 CI 有权限时运行）

---

## 关键设计决策

### 决策 A：语义 ID vs. 坐标

选择语义元素 ID（`role + label + description`）而非像素坐标。

**理由**：
- 坐标随窗口移动/缩放失效；语义 ID 稳定
- 无需截图/Vision，延迟更低
- 与 LLM 的语言理解能力自然契合

### 决策 B：AXSwift 而非 Scripting Bridge

选择 AXSwift（AXUIElement）而非 Scripting Bridge（`@objc` 自动生成的脚本字典）。

**理由**：
- Scripting Bridge 只覆盖有字典的 App
- AXUIElement 覆盖所有 App
- AXSwift 是纯 Swift，符合项目规范

### 决策 C：单独模块而非合并进 Tools

新建 `Sources/Accessibility/` 而非直接在 `Sources/Tools/` 中添加文件。

**理由**：
- Accessibility 模块有独立的权限管理、数据结构、Bridge 层
- 便于单独测试和替换
- 未来可扩展（如加入屏幕截图作为降级方案）

### 决策 D：自然语言描述元素 vs. ID 引用

`ax_perform_action` 使用自然语言 `element_description` 而非让 LLM 记住 `ax_query_ui` 返回的 ID。

**理由**：
- ID 跨调用不稳定（UI 刷新后变化）
- LLM 擅长自然语言描述，容错更好
- 工具内部负责模糊匹配，职责分离更清晰

---

## 参考

- [AXSwift GitHub](https://github.com/tmandry/AXSwift)
- [Apple Accessibility API 文档](https://developer.apple.com/documentation/appkit/nsaccessibility)
- [`demos/AXSwiftDemo/main.swift`](../demos/AXSwiftDemo/main.swift) — 本方案的原型验证

### Demo 案例

`demos/AXSwiftDemo` 当前包含两个可运行场景：

- `calculator`（默认）：打开计算器，输入 `123+456=` 并读取结果
- `music`：打开 Music，搜索 `晴天 周杰伦`，然后尝试播放首个匹配结果（含键盘回退路径）

运行方式：

```bash
cd demos/AXSwiftDemo
swift run AXSwiftDemo
swift run AXSwiftDemo music
```

> 注意：运行前需要为当前终端进程授予 Accessibility 权限，否则 AX 操作会被系统拦截。
