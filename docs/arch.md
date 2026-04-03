# moss for macOS - 项目架构分析

## 项目概述

moss 是一个常驻在 MacBook 刘海区域的极简 AI Agent 应用。该应用使用现代 Swift 技术栈构建，采用 SwiftUI 作为 UI 框架，通过 DynamicNotchKit 实现刘海区域的交互，并集成了大语言模型 API 来提供智能对话功能。

## 技术栈

- **平台**: macOS 14.0+
- **语言**: Swift 6.2+
- **UI 框架**: SwiftUI
- **系统框架**: AppKit (用于系统级交互)
- **刘海交互**: DynamicNotchKit (第三方库)
- **并发**: Swift Concurrency (async/await, Actor)
- **状态管理**: @Observable (Swift 5.9+)
- **网络**: URLSession
- **配置与会话存储**: SQLite

## 项目目录结构

```
moss/
├── Package.swift                    # Swift Package Manager 配置
├── Sources/                         # 源代码目录
│   ├── App/                        # 应用入口与生命周期
│   │   ├── AppDelegate.swift       # 应用代理，负责启动和清理
│   │   └── MossApp.swift     # SwiftUI App 入口
│   ├── Notch/                      # 刘海控制与状态管理
│   │   ├── NotchController.swift   # 刘海控制器，核心业务逻辑
│   │   └── NotchPresentationState.swift # 刘海展示状态枚举
│   ├── UI/                         # SwiftUI 视图组件
│   │   ├── CompactLeadingView.swift    # 收起态左侧视图
│   │   ├── CompactTrailingView.swift   # 收起态右侧视图
│   │   ├── ExpandedNotchView.swift     # 展开态主视图
│   │   ├── ExpandedNotchHeaderView.swift # 展开态头部视图
│   │   ├── ExpandedComposerView.swift  # 输入框组件
│   │   ├── ConversationMessageBubbleView.swift # 消息气泡视图
│   │   └── ThinkingIndicatorView.swift # 思考中指示器
│   ├── Input/                      # 输入事件处理
│   │   ├── NotchInteractionMonitor.swift  # 鼠标和键盘交互监听
│   │   └── FunctionKeyLongPressDetector.swift # Fn 键长按检测
│   ├── LLM/                        # 大语言模型集成
│   │   ├── LLMClient.swift         # LLM 客户端核心
│   │   ├── LLMConfiguration.swift  # LLM 配置管理
│   │   ├── LLMClientError.swift    # 错误定义
│   │   ├── ChatCompletionsModels.swift # Chat Completions API 模型
│   │   ├── ResponsesAPIModels.swift # Responses API 模型
│   │   ├── StreamingModels.swift   # 流式响应模型
│   │   └── String+Trimmed.swift    # 字符串扩展
│   ├── Model/                      # 数据模型
│   │   ├── AgentSessionModel.swift # 会话状态模型
│   │   └── ConversationMessage.swift # 对话消息模型
│   └── Persistence/                # 持久化与配置
│       ├── MossConfiguration.swift # 应用配置结构
│       ├── MossPaths.swift         # 文件路径管理
│       ├── SQLitePersistence.swift # SQLite 底层与 schema
│       ├── SQLiteConfigurationStore.swift # SQLite 配置存储
│       ├── SessionJournal.swift    # 会话日志记录
│       └── ...
├── Tests/                          # 测试目录
│   └── mossTests/           # 单元测试
│       ├── ChatCompletionsResponseTests.swift
│       ├── LLMRequestEncodingTests.swift
│       ├── ResponsesAPIResponseTests.swift
│       └── StreamingModelsTests.swift
└── docs/                          # 文档目录
    ├── prd.md                     # 产品需求文档
    └── arch.md                    # 架构分析文档 (本文件)
```

## 核心架构设计

### 1. 应用启动流程

```
AppDelegate.applicationDidFinishLaunching()
    ↓
NSApp.setActivationPolicy(.accessory)  # 设置为辅助应用
    ↓
NotchController().start()              # 启动刘海控制器
    ↓
installEventMonitors()                 # 安装事件监听器
    ↓
showCompact()                          # 显示收起态
```

### 2. 核心组件关系

```mermaid
graph TB
    A[AppDelegate] --> B[NotchController]
    B --> C[AgentSessionModel]
    B --> D[DynamicNotchKit]
    B --> E[NotchInteractionMonitor]
    B --> F[FunctionKeyLongPressDetector]

    C --> G[LLMClient]
    C --> H[SessionJournal]

    D --> I[ExpandedNotchView]
    D --> J[CompactLeadingView]
    D --> K[CompactTrailingView]

    I --> L[ExpandedComposerView]
    I --> M[ConversationMessageBubbleView]

    G --> N[ChatCompletions API]
    G --> O[Responses API]

    H --> P[SQLite 存储]
```

### 3. 状态管理架构

采用现代 Swift 的 `@Observable` 宏进行状态管理：

- **AgentSessionModel**: 主要的状态容器，使用 `@MainActor` 确保在主线程更新
- **状态属性**:
  - `prompt`: 当前输入的提示文本
  - `messages`: 对话消息历史
  - `errorMessage`: 错误信息
  - `isLoading`: 加载状态
  - `focusRequestToken`: 输入焦点请求令牌

### 4. 事件处理架构

#### 鼠标交互

- `NotchInteractionMonitor` 监听全局和本地鼠标事件
- 支持点击展开、外部点击收起
- 自动收起机制 (680ms 延迟)

#### 键盘交互

- `FunctionKeyLongPressDetector` 检测 Fn 键长按 (350ms)
- ESC 键收起面板
- Enter 键发送消息

## 关键设计模式

### 1. MVVM 架构

- **Model**: `AgentSessionModel`, `ConversationMessage`
- **View**: SwiftUI 视图组件
- **ViewModel**: `AgentSessionModel` 兼具 ViewModel 职责

### 2. 依赖注入

```swift
init(
    client: LLMClient? = LLMClient.makeDefault(),
    journal: SessionJournal? = SessionJournal.shared
)
```

### 3. Actor 模式

`LLMClient` 使用 Actor 确保网络请求的线程安全：

```swift
actor LLMClient {
    private let configuration: LLMConfiguration
    private let session: URLSession

    func streamReply(messages: [ChatCompletionsMessageRequest], onDelta: @Sendable @escaping (String) async -> Void) async throws
}
```

### 4. 策略模式

LLM 调用采用策略模式，支持多种 API：

1. 优先尝试 `Chat Completions API`
2. 失败时自动回退到 `Responses API`

## 数据流设计

### 1. 用户输入流程

```mermaid
sequenceDiagram
    participant User
    participant UI
    participant Model
    participant LLM

    User->>UI: 输入文本
    UI->>Model: 更新 prompt
    User->>UI: 按 Enter
    UI->>Model: sendPrompt()
    Model->>LLM: streamReply()
    LLM-->>Model: 流式返回
    Model->>UI: 更新 messages
    UI->>User: 显示回复
```

### 2. 状态同步机制

- 使用 `@Observable` 自动通知 UI 更新
- `@Bindable` 在 SwiftUI 中建立双向绑定
- `focusRequestToken` 机制控制输入焦点

## 网络架构

### 1. LLM API 集成

```swift
// 支持两种 API 的流式调用
func streamReply(
    messages: [ChatCompletionsMessageRequest],
    onDelta: @Sendable @escaping (String) async -> Void
) async throws {
    do {
        try await streamFromChatCompletions(messages: messages, onDelta: onDelta)
    } catch {
        try await streamFromResponsesAPI(messages: messages, onDelta: onDelta)
    }
}
```

### 2. 配置管理

- 默认配置: `https://openai.qnlinking.com/v1`
- 环境变量: `LINKINGAI_API_KEY`
- SQLite 数据库文件: `~/.moss/storage.sqlite3`

### 3. 错误处理

- 自定义错误类型 `LLMClientError`
- 网络错误、解析错误、业务错误分类处理
- 用户友好的错误信息展示

## 持久化设计

### 1. 配置持久化

```swift
struct MossConfiguration: Sendable {
    let currentProviderID: String
    let providers: [String: ProviderConfiguration]
}
```

### 2. 会话日志

`SessionJournal` 负责记录：

- 对话历史
- 请求/响应日志
- 错误日志
- 性能指标 (延迟)

## UI 组件架构

### 1. 视图层次结构

```
DynamicNotchKit
├── ExpandedNotchView (展开态)
│   ├── ExpandedNotchHeaderView
│   ├── ScrollView (消息列表)
│   │   └── ConversationMessageBubbleView
│   └── ExpandedComposerView (输入框)
└── CompactLeadingView/CompactTrailingView (收起态)
```

### 2. 响应式设计

- 固定宽度: 580px (展开态)
- 自适应高度: 最小 120px，最大 190px (消息区域)
- 系统级外观: 黑色背景，大圆角，阴影效果

## 性能优化

### 1. 内存管理

- 使用 `weak self` 避免循环引用
- Actor 模式避免数据竞争
- 及时清理事件监听器

### 2. 网络优化

- 流式响应减少等待时间
- 自动重试机制
- 连接复用 (URLSession.shared)

### 3. UI 性能

- 异步 UI 更新
- 防抖动机制 (自动收起延迟)
- 最小化视图重绘

## 测试策略

### 1. 单元测试覆盖

- API 响应解析测试
- 请求编码测试
- 流式数据处理测试

### 2. 集成测试

- 配置加载测试
- 网络请求集成测试

## 安全考虑

### 1. API Key 管理

- 环境变量存储
- 不在代码中硬编码
- 支持 TOML 配置文件

### 2. 网络安全

- HTTPS 通信
- Bearer Token 认证
- 请求日志脱敏

## 扩展性设计

### 1. 多模型支持

通过 `ProviderConfiguration` 支持多个 LLM 提供商

### 2. 功能扩展点

- 消息类型扩展 (支持图片、文件)
- 自定义 UI 组件
- 插件化输入处理

## 技术亮点

### 1. 现代 Swift 特性

- Swift 6.2 并发安全
- `@Observable` 状态管理
- Actor 模式线程安全

### 2. 系统级集成

- DynamicNotchKit 原生刘海交互
- 全局事件监听
- 辅助应用模式

### 3. 用户体验优化

- 流畅的展开/收起动画
- 智能焦点管理
- 自动收起机制

## 潜在改进点

### 1. 架构层面

- 考虑引入 Coordinator 模式管理导航
- 使用 Dependency Injection 容器
- 添加更多单元测试覆盖

### 2. 功能层面

- 多轮对话上下文管理
- 语音输入支持
- 本地模型集成

### 3. 性能层面

- 懒加载消息历史
- 图片缓存机制
- 网络请求优化

## 总结

moss 展示了现代 macOS 应用开发的最佳实践，采用了清晰的模块化架构、现代 Swift 特性，以及优秀的用户体验设计。项目结构合理，职责分离明确，具有良好的可维护性和扩展性。通过 DynamicNotchKit 的创新使用，为用户提供了独特的刘海区域 AI 交互体验。
