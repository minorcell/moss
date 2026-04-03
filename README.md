# moss for macOS

一个常驻在 MacBook 刘海区域的极简 AI Agent。

用户可以通过 `点击刘海` 或 `长按 Fn` 唤起面板，输入问题后调用模型并展示回复。

## 产品特点

- 刘海常驻显示，极简设计
- 点击或 Fn 长按快速唤起
- 支持主流大语言模型
- 流畅的原生交互体验

## 启动指南

### 环境要求

- macOS 14+
- Swift 5.9+

### 1）配置 API Key

```bash
export LINKINGAI_API_KEY="你的Key"
```

### 2）构建

```bash
swift build
```

### 3）运行

```bash
swift run moss
```

应用启动后会以 accessory 形式常驻在刘海区域。

### 4）验证交互

1. 在刘海区域看到 compact 条
2. 点击 compact 条展开面板
3. 输入问题并按 Enter 发送
4. 按 `ESC` 或点击外部区域收起面板
5. 长按 `Fn` 也可快速展开

## 默认配置

- **接口地址**: `https://openai.qnlinking.com/v1`
- **模型**: `gpt-5.4-mini`
- **API Key**: 环境变量 `LINKINGAI_API_KEY`

## 常见问题

**Q: 提示未检测到 API Key**
A: 确保在运行前执行了 `export LINKINGAI_API_KEY=...`

**Q: 长按 Fn 无反应**
A: 不同键盘的 Fn 键行为可能不同，可先用点击展开验证

**Q: 发送后报网关错误**
A: 检查网络连接和 API Key 有效性
