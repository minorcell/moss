import AXSwift
import AppKit

// MARK: - 1. 查找并激活计算器
func getCalculatorApp() -> NSRunningApplication? {
    let workspace = NSWorkspace.shared

    // 先检查计算器是否已运行
    if let existingApp = workspace.runningApplications.first(where: { $0.bundleIdentifier == "com.apple.calculator" }) {
        print("✅ 找到已运行的计算器")
        return existingApp
    }

    // 若未运行，则启动
    print("🔍 尝试启动计算器...")
    guard let appURL = workspace.urlForApplication(withBundleIdentifier: "com.apple.calculator") else {
        print("❌ 找不到计算器应用 (bundle ID: com.apple.calculator)")
        // 列出所有运行的应用以供调试
        print("📋 当前运行的应用:")
        for app in workspace.runningApplications {
            if let bundleID = app.bundleIdentifier, let name = app.localizedName {
                print("  - \(name): \(bundleID)")
            }
        }
        return nil
    }

    print("✅ 找到计算器应用路径: \(appURL.path)")

    let config = NSWorkspace.OpenConfiguration()
    var launchError: Error?
    let semaphore = DispatchSemaphore(value: 0)

    workspace.openApplication(at: appURL, configuration: config) { (app, error) in
        launchError = error
        if let error = error {
            print("❌ 启动计算器失败: \(error)")
        } else if let app = app {
            print("✅ 计算器启动成功, PID: \(app.processIdentifier)")
        }
        semaphore.signal()
    }

    semaphore.wait()

    if launchError != nil {
        _ = launchError // Suppress unused warning
        return nil
    }

    // 等待启动
    Thread.sleep(forTimeInterval: 2.0)

    return workspace.runningApplications.first(where: { $0.bundleIdentifier == "com.apple.calculator" })
}

// MARK: - 2. 模拟点击特定标题的按钮
func clickButton(in app: NSRunningApplication, titled title: String) {
    guard let axApp = Application(app) else {
        print("❌ 无法创建 AX Application")
        return
    }
    // 遍历所有窗口
    guard let windows = try? axApp.windows(), let firstWindow = windows.first else {
        print("❌ 找不到窗口")
        return
    }

    // 列出所有按钮标题用于调试
    func listAllButtons(in element: UIElement) {
        if let role = try? element.role(), role == .button {
            var info = "  按钮"
            if let elementTitle: String = try? element.attribute(.title) {
                info += " 标题: '\(elementTitle)'"
            }
            if let elementDesc: String = try? element.attribute(.description) {
                info += " 描述: '\(elementDesc)'"
            }
            if let elementHelp: String = try? element.attribute(.help) {
                info += " 帮助: '\(elementHelp)'"
            }
            if let elementValue: String = try? element.attribute(.value) {
                info += " 值: '\(elementValue)'"
            }
            print(info)
        }

        if let children: [AnyObject] = try? element.attribute(.children) {
            for child in children {
                let uiChild = UIElement(child as! AXUIElement)
                listAllButtons(in: uiChild)
            }
        }
    }

    print("🔍 查找计算器窗口中的所有按钮:")
    listAllButtons(in: firstWindow)

    // 递归查找按钮
    func findButton(in element: UIElement, withDescription targetDesc: String) -> UIElement? {
        // 检查当前元素是否是目标按钮
        if let role = try? element.role(), role == .button {
            if let elementDesc: String = try? element.attribute(.description), elementDesc == targetDesc {
                return element
            }
        }

        // 递归查找子元素
        if let children: [AnyObject] = try? element.attribute(.children) {
            for child in children {
                let uiChild = UIElement(child as! AXUIElement)
                if let found = findButton(in: uiChild, withDescription: targetDesc) {
                    return found
                }
            }
        }
        return nil
    }

    if let button = findButton(in: firstWindow, withDescription: title) {
        do {
            try button.performAction(.press)
            print("✅ 点击 '\(title)' 按钮")
        } catch {
            print("❌ 点击按钮失败: \(error)")
        }
    } else {
        print("❌ 找不到描述为 '\(title)' 的按钮")
    }
}

// MARK: - 3. 模拟键盘输入
func typeString(_ string: String) {
    string.forEach { char in
        let keyDownEvent = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true)
        let keyUpEvent = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false)
        let charString = String(char)
        let utf16 = Array(charString.utf16)
        keyDownEvent?.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)
        keyUpEvent?.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)
        keyDownEvent?.post(tap: .cghidEventTap)
        keyUpEvent?.post(tap: .cghidEventTap)
        Thread.sleep(forTimeInterval: 0.05) // 短暂延迟，模拟真实输入
    }
    print("⌨️ 输入: \(string)")
}

// MARK: - 4. 读取计算器屏幕上的文本
func getCalculatorDisplayText(from app: NSRunningApplication) -> String? {
    guard let axApp = Application(app) else { return nil }
    guard let windows = try? axApp.windows(), let mainWindow = windows.first else { return nil }

    // 列出所有文本元素用于调试
    func listAllTextElements(in element: UIElement) {
        if let role = try? element.role() {
            var info = "  元素角色: \(role)"
            if let elementTitle: String = try? element.attribute(.title), !elementTitle.isEmpty {
                info += " 标题: '\(elementTitle)'"
            }
            if let elementValue: String = try? element.attribute(.value), !elementValue.isEmpty {
                info += " 值: '\(elementValue)'"
            }
            let roleStr = String(describing: role)
            if roleStr.contains("staticText") || roleStr.contains("text") {
                print(info)
            }
        }

        if let children: [AnyObject] = try? element.attribute(.children) {
            for child in children {
                let uiChild = UIElement(child as! AXUIElement)
                listAllTextElements(in: uiChild)
            }
        }
    }

    print("🔍 查找计算器窗口中的所有文本元素:")
    listAllTextElements(in: mainWindow)

    // 递归查找所有 Static Text 元素
    func findAllStaticText(in element: UIElement) -> [String] {
        var results: [String] = []

        if let role = try? element.role() {
            let roleStr = String(describing: role)
            if roleStr.contains("staticText") {
                // 尝试从 value 属性读取，如果没有则从 title 读取
                if let value: String = try? element.attribute(.value), !value.isEmpty {
                    results.append(value)
                } else if let title: String = try? element.attribute(.title), !title.isEmpty {
                    results.append(title)
                }
            }
        }

        // 递归查找子元素
        if let children: [AnyObject] = try? element.attribute(.children) {
            for child in children {
                let uiChild = UIElement(child as! AXUIElement)
                results.append(contentsOf: findAllStaticText(in: uiChild))
            }
        }
        return results
    }

    let allText = findAllStaticText(in: mainWindow)
    // 返回最后一个文本元素（通常是计算结果）
    return allText.last
}

// MARK: - 主程序
print("🚀 Moss Demo 启动")

// 检查辅助功能权限
guard UIElement.isProcessTrusted(withPrompt: true) else {
    print("❌ 缺少辅助功能权限，请在系统设置中授权。")
    exit(1)
}
print("✅ 辅助功能权限已授予")

guard let calcApp = getCalculatorApp() else {
    print("❌ 无法启动计算器，程序退出。")
    exit(1)
}
print("✅ 计算器 PID: \(calcApp.processIdentifier)")

// 激活计算器窗口
calcApp.activate(options: .activateIgnoringOtherApps)
Thread.sleep(forTimeInterval: 1.0)

// 1. 点击 "全部清除" 按钮 (C)
clickButton(in: calcApp, titled: "全部清除")

// 2. 输入算式
let expression = "123+456="
typeString(expression)

// 3. 读取结果
Thread.sleep(forTimeInterval: 0.5) // 等待计算完成
if let result = getCalculatorDisplayText(from: calcApp) {
    print("🧮 计算结果: \(result)")
} else {
    print("❌ 无法读取计算结果")
}

print("✨ Demo 执行完毕")