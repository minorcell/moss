# Notch Agent for macOS

一个常驻在 MacBook 刘海区域的极简 AI Agent。

用户可以通过 `点击刘海` 或 `长按 Fn` 唤起面板，输入问题后调用模型并展示回复。

## 产品

### 目标

验证两件事：

1. 刘海是否可以成为高频、低打扰的 AI 入口。
2. `DynamicNotchKit` 是否能支撑可用、顺滑的原生交互原型。

### 当前实现（MVP）

- 刘海常驻 `compact` 状态（启动后自动显示）。
- 点击 compact 内容可展开 notch 面板。
- 长按 `Fn` 可展开并聚焦输入框。
- 输入后按 Enter 或点击发送按钮发起请求。
- 展示轻量 loading 文案。
- 展示模型回复或错误信息。
- 点击外部区域或按 `ESC` 可收起到 compact。

### 默认模型配置

- Base URL: `https://openai.qnlinking.com/v1`
- Model: `gpt-5.4-mini`
- API Key 环境变量: `LINKINGAI_API_KEY`

模型调用策略：

1. 优先调用 `Responses API`（`POST /responses`）。
2. 若网关不兼容则自动回退 `Chat Completions`（`POST /chat/completions`）。

### 暂未实现

- 语音输入
- 文件上传
- 截图理解
- 多轮上下文管理
- 本地持久化
- 流式输出

## 启动

### 环境要求

- macOS 14+
- Swift 6.2+
- 可访问 `https://openai.qnlinking.com/v1`

### 1）配置 API Key

```bash
export LINKINGAI_API_KEY="你的Key"
```

不配置也能启动，但发送请求时会提示缺少 Key。

### 2）构建

```bash
swift build
```

### 3）运行

```bash
swift run NotchAgent
```

应用启动后不会弹主窗口，会以 accessory 形式常驻。

### 4）验证交互

1. 在刘海区域看到 compact 条。
2. 点击 compact 条，面板展开并自动聚焦输入。
3. 输入问题并按 Enter，观察 loading 与回复。
4. 在面板外点击或按 `ESC`，面板收起。
5. 长按 `Fn`，面板可再次展开并聚焦。

### 5）运行测试

```bash
swift test
```

当前测试覆盖：

- Responses API 响应文本提取
- Chat Completions 响应文本提取
- 请求体编码正确性

## 项目结构

```text
Sources/
  App/         # App 入口与生命周期
  Notch/       # notch 控制与状态
  UI/          # 收起态/展开态 SwiftUI 视图
  Input/       # Fn 长按、外部点击、ESC 监听
  LLM/         # 模型配置、请求、响应解析
  Model/       # 会话状态模型
Tests/
  NotchAgentTests/
```

## 常见问题

### 1）提示未检测到 `LINKINGAI_API_KEY`

先在当前终端执行 `export LINKINGAI_API_KEY=...`，再运行 `swift run NotchAgent`。

### 2）发送后报网关错误

请先确认网络连通性与网关可用性；客户端会自动尝试 `Responses -> Chat Completions` 回退。

### 3）长按 Fn 无反应

不同键盘/系统设置下 `Fn/Globe` 行为可能不同，建议先用点击展开验证主流程，再校准 Fn 键行为。
