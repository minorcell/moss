# UI 模块架构设计

## 模块职责

UI 模块负责用户界面组件，提供与用户交互的界面。主要职责包括：

1. **Notch 界面**: Dynamic Notch 展开和紧凑视图
2. **设置界面**: 应用配置和设置
3. **对话展示**: 对话历史和实时响应
4. **审批界面**: 工具调用审批
5. **状态显示**: 运行状态和系统状态

## 设计理念

### 1. SwiftUI 原生

使用 SwiftUI 构建原生 macOS 界面：

**优势**：
- 原生性能和体验
- 响应式更新
- 易于维护
- 符合 Apple 设计规范

### 2. @Observable 响应式

使用 `@Observable` 实现响应式 UI 更新：

**优势**：
- 自动刷新
- 细粒度更新
- 性能优化

### 3. 组件化设计

将界面拆分为可复用的组件：

**优势**：
- 代码复用
- 易于维护
- 便于测试

### 4. Dynamic Notch 集成

使用 DynamicNotchKit 集成 macOS Dynamic Notch：

**优势**：
- 最小侵入性
- 原生体验
- 动态适配

## 核心组件

### ExpandedNotchView

**职责**: 展开的 Notch 视图

**关键特性**：
- 对话历史展示
- 实时响应预览
- 输入框
- 工具调用审批
- 状态显示

**架构**:

```mermaid
graph TB
    ExpandedNotchView[ExpandedNotchView]
    ExpandedNotchView --> ConversationHistoryView[ConversationHistoryView]
    ExpandedNotchView --> StreamingResponseView[StreamingResponseView]
    ExpandedNotchView --> InputView[InputView]
    ExpandedNotchView --> ApprovalView[ApprovalView]
    ExpandedNotchView --> StatusView[StatusView]
    
    ConversationHistoryView --> AgentTurnView[AgentTurnView]
    AgentTurnView --> AgentLineView[AgentLineView]
```

### CompactLeadingView

**职责**: 紧凑 Notch 左侧视图

**关键特性**：
- Logo 显示
- 状态图标
- 系统状态

### CompactTrailingView

**职责**: 紧凑 Notch 右侧视图

**关键特性**：
- 运行状态
- 电池/CPU/内存等系统状态
- 时间显示

### Settings Views

**职责**: 设置界面

**关键组件**:
- `MossSettingsView`: 主设置视图
- `ProviderSettingsView`: 提供商配置
- `GeneralSettingsView`: 通用设置
- `VoiceSettingsView`: 语音设置
- `KeyboardSettingsView`: 键盘触发设置

## 关键设计决策

### 决策 1：SwiftUI 原生

**问题**: 选择什么 UI 框架？

**选择**: SwiftUI

**理由**：
- 原生性能和体验
- 响应式更新
- 易于维护
- 符合 Apple 设计规范

**影响**：
- 所有视图使用 SwiftUI
- 使用 `@Observable` 实现响应式
- 使用 `@Bindable` 绑定

### 决策 2：@Observable 响应式

**问题**: 如何实现 UI 响应式更新？

**选择**: 使用 `@Observable`

**理由**：
- 自动刷新
- 细粒度更新
- 性能优化
- 符合 SwiftUI 最佳实践

**影响**：
- ViewModel 使用 `@Observable`
- View 使用 `@Bindable` 绑定
- 状态变化自动触发刷新

### 决策 3：组件化设计

**问题**: 如何组织 UI 代码？

**选择**: 组件化设计

**理由**：
- 代码复用
- 易于维护
- 便于测试

**影响**：
- 将界面拆分为小组件
- 每个组件职责单一
- 组件可独立测试

### 决策 4：Dynamic Notch 集成

**问题**: 如何实现最小侵入性？

**选择**: 使用 DynamicNotchKit

**理由**：
- 最小侵入性
- 原生体验
- 动态适配

**影响**：
- 使用 DynamicNotchKit
- 支持展开和紧凑视图
- 动态适配屏幕

## 数据流

### UI 更新数据流

```mermaid
sequenceDiagram
    participant Model as AgentSessionModel
    participant View as SwiftUI View
    participant Notch as DynamicNotch

    Model->>Model: 状态变化（@Observable）
    Model->>View: 自动触发刷新
    View->>Notch: 更新视图
    Notch->>Notch: 重新渲染
```

### 用户交互数据流

```mermaid
sequenceDiagram
    participant User as 用户
    participant View as SwiftUI View
    participant Model as AgentSessionModel

    User->>View: 输入目标
    View->>Model: sendPrompt()
    Model->>Model: 执行任务
    Model->>View: 状态变化（@Observable）
    View->>User: 显示结果
```

## 扩展点

### 添加新的 UI 组件

创建新的 SwiftUI View，遵循现有组件模式。

### 自定义主题

扩展主题系统，支持自定义颜色和样式。

### 添加新的设置选项

在相应的设置视图中添加新的选项。

## 依赖关系

- **Model 模块**: 使用 AgentSessionModel 和 MossSettingsViewModel
- **DynamicNotchKit**: Dynamic Notch 集成

## 性能考虑

1. **@Observable**: 自动优化 UI 更新
2. **LazyVStack**: 延迟加载长列表
3. **视图复用**: 避免不必要的视图重建

## 安全考虑

1. **输入验证**: 验证用户输入
2. **权限管理**: 确保适当的权限
3. **数据保护**: 保护敏感数据
