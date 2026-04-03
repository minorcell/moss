# Notch Agent for macOS

## 产品目标

做一个常驻于 MacBook 刘海区的极简 AI Agent，用户可通过 **hover + 点击** 或 **长按 Fn** 唤起，在刘海展开面板中输入问题并获得模型回复。

MVP 重点验证两件事：

1. 刘海是否是一个高频、低打扰的 AI 入口
2. DynamicNotchKit 是否足以支撑一个“可用且顺滑”的原生交互原型

---

## MVP 范围

### 要做

1. **刘海常驻态**

   * App 常驻顶部刘海区
   * 默认显示 compact/pill 状态
   * 宽度略大于刘海，高度与刘海视觉接近

2. **唤起方式**

   * 鼠标 hover 后点击展开
   * 长按 `Fn` 展开并聚焦输入框

3. **输入与回复**

   * 支持文本输入
   * Enter 发送
   * 展示 loading
   * 展示模型文本回复

4. **模型接入**

   * 默认接口：`https://openai.qnlinking.com/v1`
   * 默认模型：`gpt-5.4-mini`
   * API Key：读取环境变量 `LINKINGAI_API_KEY`

5. **展开/收起动画**

   * 从刘海平滑展开
   * 回答后可继续停留
   * 点击外部或 ESC 收起

### 不做

* 语音输入
* 文件上传
* 截图理解
* 多轮历史管理
* 多模型切换
* 本地持久化

---

## 核心用户流程

### 流程 A：点击唤起

1. 用户看到刘海处常驻条
2. 鼠标移入，出现 hover 反馈
3. 点击后 notch 展开
4. 输入框自动聚焦
5. 用户输入问题并发送
6. 显示 loading
7. 显示模型返回
8. 点击外部区域，面板收起

### 流程 B：Fn 长按唤起

1. 用户长按 `Fn`
2. notch 展开
3. 输入框聚焦
4. 用户输入并发送
5. 查看结果
6. ESC 或点击外部关闭

---

## UI 说明

### 收起态

* 位置：屏幕顶部中间，对齐刘海
* 样式：黑色/深色半透明 pill
* 内容：可仅显示一个简洁状态条，不放复杂信息
* 交互：hover 时轻微放大或高亮

### 展开态

* 从刘海向下展开
* 面板内容包含：

  * 回复区域
  * 输入框
  * 发送按钮
* 视觉风格：

  * 深色材质
  * 大圆角
  * 轻阴影
  * 保持系统感，不做夸张视觉

---

## 交互要求

### 基本要求

* hover 有反馈
* 点击可展开
* `Fn` 长按可展开
* 展开后输入框自动获得焦点
* `ESC` 可关闭
* 点击外部关闭

### 动画要求

* 展开/收起统一一套动画逻辑
* 避免闪烁、跳帧、错位
* loading 尽量轻量，不要使用重转圈动画

### 动画目标

* 感受接近系统原生
* 先保证稳定，再追求“花哨”

---

## 技术方案

### 推荐架构

* **UI 容器**：DynamicNotchKit
* **界面实现**：SwiftUI
* **系统事件/窗口控制**：AppKit
* **网络请求**：Swift URLSession 或兼容 Swift SDK
* **状态管理**：ObservableObject / Swift Concurrency

### 对 DynamicNotchKit 的使用判断

DynamicNotchKit 适合作为：

* notch 展开容器
* 自定义 SwiftUI 内容承载层
* notch / floating 两种样式适配层

DynamicNotchKit 不负责：

* 你的 Agent 业务状态
* 模型请求
* Fn 长按逻辑
* 输入框焦点/键盘细节的完整业务设计

也就是说，它是 **“壳层”**，不是完整 Agent 方案。README 的示例就是直接把自定义 SwiftUI `ContentView()` 包进 `DynamicNotch` 后调用 `expand()`。([GitHub][1])

---

## 模型接入要求

### 默认配置

* Base URL: `https://openai.qnlinking.com/v1`
* Model: `gpt-5.4-mini`
* API Key: `LINKINGAI_API_KEY`

### 工程要求

封装一层 `LLMClient`，避免把接口细节写死在 View 里。

### 备注

OpenAI 当前官方文档推荐新项目优先使用 **Responses API**；但你的网关是否完整兼容，需要工程里做兼容层验证。([GitHub][1])

---

## 成功标准

MVP 成功的标准不是功能多，而是这四点：

1. 能稳定停在刘海处
2. 能顺滑展开/收起
3. 能完成一次输入 → 请求 → 回复
4. 用户主观感受“像原生，不像套壳弹窗”

---

## 研发拆分

### P0

* 接入 DynamicNotchKit
* 做收起态与展开态 UI
* 实现 hover 点击展开
* 实现文本输入与发送
* 接模型接口并显示回复
* 实现点击外部/ESC 收起

### P1

* 实现 Fn 长按唤起
* 优化动画与焦点管理
* 优化 loading 与错误提示

### P2

* 流式输出
* 多轮上下文
* 历史记录
* 快捷命令

---

## 风险与注意点

### 1）Fn 长按

这部分不是 DynamicNotchKit 的职责，需要你自己做全局键盘监听；可行，但会比 hover/click 更“系统层”。

### 2）环境变量

`LINKINGAI_API_KEY` 在 GUI App 里不如命令行稳定，开发阶段可以用 Xcode Scheme 注入；正式使用时建议预留 Keychain 或本地配置兜底。

### 3）动画

库已经在修展开/收起 stutter，但你自己的内容布局如果过重，还是会影响丝滑度。仓库近期就有针对 expand/hide stutter 的修复记录。