import AXSwift
import AppKit
import Dispatch
import Foundation

enum DemoScenario: String {
    case calculator
    case music

    init(argument: String?) {
        guard let argument else {
            self = .calculator
            return
        }

        self = DemoScenario(rawValue: argument.lowercased()) ?? .calculator
    }
}

private enum KeyCode {
    static let f: CGKeyCode = 3
    static let a: CGKeyCode = 0
    static let delete: CGKeyCode = 51
    static let `return`: CGKeyCode = 36
    static let downArrow: CGKeyCode = 125
    static let space: CGKeyCode = 49
}

Task {
    await runSelectedDemo()
    exit(EXIT_SUCCESS)
}
dispatchMain()

// MARK: - Shared Helpers

private func runSelectedDemo() async {
    print("🚀 Moss AXSwift Demo 启动")

    guard UIElement.isProcessTrusted(withPrompt: true) else {
        print("❌ 缺少辅助功能权限，请在系统设置中为 Terminal/Codex 授权。")
        return
    }
    print("✅ 辅助功能权限已授予")

    let scenario = DemoScenario(argument: CommandLine.arguments.dropFirst().first)
    switch scenario {
    case .calculator:
        await runCalculatorDemo()
    case .music:
        await runMusicDemo()
    }
}

private func runCalculatorDemo() async {
    guard let calculator = await launchOrAttachApp(
        bundleID: "com.apple.calculator",
        displayName: "Calculator"
    ) else {
        print("❌ 无法打开 Calculator")
        return
    }

    await activateAndWait(calculator)
    guard let window = frontWindow(of: calculator) else {
        print("❌ 无法读取 Calculator 的前台窗口")
        return
    }

    if let clearButton = findButton(
        in: window,
        matchingAny: ["全部清除", "清除", "Clear", "All Clear"]
    ) {
        _ = performFirstSupportedAction(on: clearButton, actions: [.press, .confirm, .pick])
        print("✅ 已触发清空按钮")
    }

    typeText("123+456=")
    await sleep(milliseconds: 400)

    if let result = readLastStaticText(in: window) {
        print("🧮 计算结果: \(result)")
    } else {
        print("⚠️ 未读取到计算结果")
    }

    print("✨ Calculator Demo 完成")
}

private func runMusicDemo() async {
    let searchQuery = "晴天 周杰伦"

    guard let music = await launchOrAttachApp(
        bundleID: "com.apple.Music",
        displayName: "Music"
    ) else {
        print("❌ 无法打开 Music")
        return
    }

    await activateAndWait(music)

    guard var window = frontWindow(of: music) else {
        print("❌ 无法读取 Music 的前台窗口")
        return
    }

    var searchField = findSearchField(in: window)
    if searchField == nil {
        print("⚠️ 未直接定位到搜索框，尝试 Command+F 回退路径")
        _ = postKey(KeyCode.f, flags: .maskCommand)
        await sleep(milliseconds: 500)
        if let refreshedWindow = frontWindow(of: music) {
            window = refreshedWindow
            searchField = findSearchField(in: refreshedWindow)
        }
    }

    guard let searchField else {
        print("❌ 仍无法定位搜索框，退出")
        return
    }

    if !focusSearchField(searchField) {
        print("⚠️ 搜索框聚焦失败，继续尝试键盘输入回退路径")
    }
    clearFocusedTextInput()
    typeText(searchQuery)
    print("⌨️ 已输入搜索词: \(searchQuery)")

    // Music 对 AXValue 变更不总是立即触发搜索；统一发送回车提交查询。
    _ = postKey(KeyCode.return)
    await sleep(milliseconds: 1200)

    guard let refreshedWindow = frontWindow(of: music) else {
        print("❌ 搜索后无法刷新 Music 窗口")
        return
    }

    if await playFirstTrack(in: refreshedWindow, preferredKeyword: "晴天") {
        print("✅ 已触发首个匹配结果的播放动作")
    } else {
        print("⚠️ AX 直连未定位到可播放首条，使用键盘回退路径")
        _ = postKey(KeyCode.downArrow)
        await sleep(milliseconds: 150)
        _ = postKey(KeyCode.return)
        await sleep(milliseconds: 150)
        _ = postKey(KeyCode.space)
        print("✅ 已执行回退路径（下方向键 + 回车 + 空格）")
    }

    print("🎵 Music Demo 完成")
}

private func launchOrAttachApp(bundleID: String, displayName: String) async -> NSRunningApplication? {
    let workspace = NSWorkspace.shared

    if let app = workspace.runningApplications.first(where: { $0.bundleIdentifier == bundleID && !$0.isTerminated }) {
        print("✅ 找到已运行的 \(displayName)（PID: \(app.processIdentifier)）")
        return app
    }

    guard let appURL = workspace.urlForApplication(withBundleIdentifier: bundleID) else {
        print("❌ 找不到 \(displayName)（bundle ID: \(bundleID)）")
        return nil
    }

    let config = NSWorkspace.OpenConfiguration()
    do {
        let app: NSRunningApplication = try await withCheckedThrowingContinuation { continuation in
            workspace.openApplication(at: appURL, configuration: config) { app, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                guard let app else {
                    let missingAppError = NSError(
                        domain: "AXSwiftDemo",
                        code: 1,
                        userInfo: [NSLocalizedDescriptionKey: "应用已启动但未返回 NSRunningApplication 实例。"]
                    )
                    continuation.resume(throwing: missingAppError)
                    return
                }

                continuation.resume(returning: app)
            }
        }
        print("✅ 启动 \(displayName) 成功（PID: \(app.processIdentifier)）")
        return app
    } catch {
        print("❌ 启动 \(displayName) 失败: \(error.localizedDescription)")
        return nil
    }
}

private func activateAndWait(_ app: NSRunningApplication) async {
    app.activate(options: .activateIgnoringOtherApps)
    await sleep(milliseconds: 700)
}

private func frontWindow(of app: NSRunningApplication) -> UIElement? {
    guard let axApp = Application(app) else {
        return nil
    }

    guard let windows = try? axApp.windows(), let first = windows.first else {
        return nil
    }

    return first
}

private func children(of element: UIElement) -> [UIElement] {
    if let typedChildren: [AXUIElement] = try? element.attribute(.children) {
        return typedChildren.map(UIElement.init)
    }

    if let genericChildren: [AnyObject] = try? element.attribute(.children) {
        var converted: [UIElement] = []
        for child in genericChildren where CFGetTypeID(child) == AXUIElementGetTypeID() {
            let axChild = unsafeBitCast(child, to: AXUIElement.self)
            converted.append(UIElement(axChild))
        }
        return converted
    }

    return []
}

private func collectElements(root: UIElement, maxDepth: Int = 8) -> [UIElement] {
    var result: [UIElement] = []
    var queue: [(element: UIElement, depth: Int)] = [(root, 0)]
    var cursor = 0

    while cursor < queue.count {
        let current = queue[cursor]
        cursor += 1
        result.append(current.element)

        guard current.depth < maxDepth else { continue }
        for child in children(of: current.element) {
            queue.append((child, current.depth + 1))
        }
    }

    return result
}

private func elementTextCandidates(_ element: UIElement) -> [String] {
    var result: [String] = []
    let attributes: [Attribute] = [
        .title,
        .description,
        .help,
        .placeholderValue,
        .value,
        .roleDescription,
    ]

    for attribute in attributes {
        if let rawValue: Any = try? element.attribute(attribute),
           let normalized = stringifiedAXAttributeValue(rawValue) {
            result.append(normalized)
        }
    }

    return result
}

private func normalizedText(_ text: String) -> String? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
}

private func stringifiedAXAttributeValue(_ value: Any) -> String? {
    switch value {
    case let text as String:
        return normalizedText(text)
    case let number as NSNumber:
        return normalizedText(number.stringValue)
    case let url as URL:
        return normalizedText(url.absoluteString)
    case let values as [Any]:
        let merged = values.compactMap(stringifiedAXAttributeValue).joined(separator: " ")
        return normalizedText(merged)
    default:
        return nil
    }
}

private func supportsAction(_ action: Action, on element: UIElement) -> Bool {
    guard let actions = try? element.actions() else {
        return false
    }
    return actions.contains(action)
}

@discardableResult
private func performFirstSupportedAction(on element: UIElement, actions: [Action]) -> Bool {
    for action in actions where supportsAction(action, on: element) {
        do {
            try element.performAction(action)
            return true
        } catch {
            continue
        }
    }
    return false
}

@discardableResult
private func focus(element: UIElement) -> Bool {
    do {
        try element.setAttribute(.focused, value: true)
        return true
    } catch {
        return false
    }
}

@discardableResult
private func setValue(_ value: String, for element: UIElement) -> Bool {
    guard (try? element.attributeIsSettable(.value)) == true else {
        return false
    }

    do {
        try element.setAttribute(.value, value: value)
        return true
    } catch {
        return false
    }
}

@discardableResult
private func focusSearchField(_ element: UIElement) -> Bool {
    if focus(element: element) {
        return true
    }

    return performFirstSupportedAction(on: element, actions: [.press, .confirm])
}

private func clearFocusedTextInput() {
    _ = postKey(KeyCode.a, flags: .maskCommand)
    _ = postKey(KeyCode.delete)
}

@discardableResult
private func postKey(_ keyCode: CGKeyCode, flags: CGEventFlags = []) -> Bool {
    guard let source = CGEventSource(stateID: .hidSystemState),
          let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
          let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else {
        return false
    }

    keyDown.flags = flags
    keyUp.flags = flags
    keyDown.post(tap: .cghidEventTap)
    keyUp.post(tap: .cghidEventTap)
    return true
}

private func typeText(_ text: String) {
    for character in text {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) else {
            continue
        }

        let utf16Units = Array(String(character).utf16)
        keyDown.keyboardSetUnicodeString(stringLength: utf16Units.count, unicodeString: utf16Units)
        keyUp.keyboardSetUnicodeString(stringLength: utf16Units.count, unicodeString: utf16Units)
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }
}

private func sleep(milliseconds: Int) async {
    try? await Task.sleep(for: .milliseconds(milliseconds))
}

// MARK: - Calculator Helpers

private func findButton(in root: UIElement, matchingAny keywords: [String]) -> UIElement? {
    for element in collectElements(root: root, maxDepth: 8) {
        guard (try? element.role()) == .button else { continue }
        let texts = elementTextCandidates(element).joined(separator: " ")
        for keyword in keywords where texts.localizedStandardContains(keyword) {
            return element
        }
    }

    return nil
}

private func readLastStaticText(in root: UIElement) -> String? {
    var values: [String] = []

    for element in collectElements(root: root, maxDepth: 8) {
        guard (try? element.role()) == .staticText else { continue }
        if let rawValue: Any = try? element.attribute(.value),
           let normalized = stringifiedAXAttributeValue(rawValue) {
            values.append(normalized)
            continue
        }
        if let rawTitle: Any = try? element.attribute(.title),
           let normalized = stringifiedAXAttributeValue(rawTitle) {
            values.append(normalized)
        }
    }

    return values.last
}

// MARK: - Music Helpers

private func findSearchField(in root: UIElement) -> UIElement? {
    var fallbackTextField: UIElement?

    for element in collectElements(root: root, maxDepth: 10) {
        guard let role = try? element.role(),
              role == .textField || role == .comboBox else {
            continue
        }

        if fallbackTextField == nil {
            fallbackTextField = element
        }

        if let subrole: String = try? element.attribute(.subrole),
           subrole == Subrole.searchField.rawValue {
            return element
        }

        let joined = elementTextCandidates(element).joined(separator: " ").lowercased()
        if joined.localizedStandardContains("search") || joined.localizedStandardContains("搜索") {
            return element
        }
    }

    return fallbackTextField
}

private func findFirstElementContaining(keyword: String, in root: UIElement) -> UIElement? {
    for element in collectElements(root: root, maxDepth: 11) {
        let joined = elementTextCandidates(element).joined(separator: " ")
        if joined.localizedStandardContains(keyword) {
            return element
        }
    }
    return nil
}

private func actionableAncestor(startingAt element: UIElement, maxHops: Int = 8) -> UIElement? {
    var current: UIElement? = element

    for _ in 0..<maxHops {
        guard let node = current else {
            return nil
        }

        if supportsAction(.press, on: node) || supportsAction(.confirm, on: node) || supportsAction(.pick, on: node) {
            return node
        }

        guard let parent: AXUIElement = try? node.attribute(.parent) else {
            return nil
        }
        current = UIElement(parent)
    }

    return nil
}

private func findFirstPlayableRow(in root: UIElement) -> UIElement? {
    for element in collectElements(root: root, maxDepth: 11) {
        guard let role = try? element.role(), role == .row || role == .cell else {
            continue
        }

        if supportsAction(.press, on: element) || supportsAction(.pick, on: element) {
            return element
        }
    }

    return nil
}

private func playFirstTrack(in root: UIElement, preferredKeyword: String) async -> Bool {
    if let matchedElement = findFirstElementContaining(keyword: preferredKeyword, in: root),
       let actionable = actionableAncestor(startingAt: matchedElement) {
        if performFirstSupportedAction(on: actionable, actions: [.press, .pick, .confirm]) {
            await sleep(milliseconds: 180)
            _ = postKey(KeyCode.return)
            return true
        }
    }

    if let firstPlayableRow = findFirstPlayableRow(in: root) {
        if performFirstSupportedAction(on: firstPlayableRow, actions: [.press, .pick, .confirm]) {
            await sleep(milliseconds: 180)
            _ = postKey(KeyCode.return)
            return true
        }
    }

    return false
}
