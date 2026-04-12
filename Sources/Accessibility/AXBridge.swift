import AppKit

// MARK: - AXBridge

/// Low-level bridge to the macOS Accessibility API (AXUIElement).
/// All methods are synchronous; call from any async context as AX operations complete instantly.
enum AXBridge {

    // MARK: Permission

    static var isPermissionGranted: Bool {
        AXIsProcessTrusted()
    }

    // MARK: App Resolution

    static func resolveApp(bundleID: String?, name: String?) -> NSRunningApplication? {
        let live = NSWorkspace.shared.runningApplications.filter { !$0.isTerminated }
        if let bundleID {
            return live.first { $0.bundleIdentifier == bundleID }
        }
        if let name {
            return live.first { ($0.localizedName ?? "").localizedStandardContains(name) }
        }
        return nil
    }

    static func focusedApp() -> NSRunningApplication? {
        NSWorkspace.shared.frontmostApplication
    }

    // MARK: AX Tree Traversal

    static func frontWindow(pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, "AXWindows" as CFString, &ref) == .success,
              let windows = ref as? [AXUIElement],
              let first = windows.first else { return nil }
        return first
    }

    static func windowTitle(_ window: AXUIElement) -> String? {
        readString("AXTitle", of: window)
    }

    static func children(of element: AXUIElement) -> [AXUIElement] {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, "AXChildren" as CFString, &ref) == .success else { return [] }
        // AXSwift-compatible: handle both [AXUIElement] and [AnyObject]
        if let typed = ref as? [AXUIElement] { return typed }
        if let generic = ref as? [AnyObject] {
            return generic.compactMap { obj -> AXUIElement? in
                guard CFGetTypeID(obj) == AXUIElementGetTypeID() else { return nil }
                return unsafeDowncast(obj, to: AXUIElement.self)
            }
        }
        return []
    }

    static func collectBFS(root: AXUIElement, maxDepth: Int) -> [AXUIElement] {
        var result: [AXUIElement] = []
        var queue: [(AXUIElement, Int)] = [(root, 0)]
        var cursor = 0
        while cursor < queue.count {
            let (el, depth) = queue[cursor]; cursor += 1
            result.append(el)
            guard depth < maxDepth else { continue }
            for child in children(of: el) { queue.append((child, depth + 1)) }
        }
        return result
    }

    // MARK: Attribute Helpers

    static func readString(_ attr: String, of element: AXUIElement) -> String? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attr as CFString, &ref) == .success,
              let value = ref else { return nil }
        return stringifyCFValue(value)
    }

    static func readBool(_ attr: String, of element: AXUIElement) -> Bool? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attr as CFString, &ref) == .success,
              let value = ref, CFGetTypeID(value) == CFBooleanGetTypeID() else { return nil }
        return CFBooleanGetValue(unsafeDowncast(value, to: CFBoolean.self))
    }

    static func readActions(of element: AXUIElement) -> [String] {
        var actionsArray: CFArray?
        guard AXUIElementCopyActionNames(element, &actionsArray) == .success,
              let arr = actionsArray as? [String] else { return [] }
        return arr
    }

    private static func stringifyCFValue(_ value: CFTypeRef) -> String? {
        let tid = CFGetTypeID(value)
        if tid == CFStringGetTypeID() {
            let s = unsafeDowncast(value, to: CFString.self) as String
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : t
        }
        if tid == CFNumberGetTypeID() {
            var d: Double = 0
            CFNumberGetValue(unsafeDowncast(value, to: CFNumber.self), .doubleType, &d)
            let s = d == d.rounded() ? "\(Int(d))" : "\(d)"
            return s
        }
        if tid == CFBooleanGetTypeID() {
            return CFBooleanGetValue(unsafeDowncast(value, to: CFBoolean.self)) ? "true" : "false"
        }
        return nil
    }

    // MARK: Snapshot

    struct SnapshotResult: Sendable {
        let windowTitle: String?
        let elements: [AXElementSnapshot]
    }

    private static let skipRoles: Set<String> = [
        "AXGroup", "AXScrollArea", "AXSplitGroup", "AXLayoutArea",
        "AXLayoutItem", "AXSplitter", "AXToolbar",
    ]

    /// Build a flat snapshot of all meaningful UI elements in the app's front window.
    /// Elements are assigned IDs by BFS position (1-indexed) so `findElement(byID:)` can re-locate them.
    static func snapshot(pid: pid_t, maxDepth: Int) -> SnapshotResult {
        guard let window = frontWindow(pid: pid) else {
            return SnapshotResult(windowTitle: nil, elements: [])
        }
        let title = windowTitle(window)
        let all = collectBFS(root: window, maxDepth: maxDepth)

        var snapshots: [AXElementSnapshot] = []
        for (index, el) in all.enumerated() {
            let bfsID = index + 1
            guard let role = readString("AXRole", of: el) else { continue }

            let label = readString("AXTitle", of: el)
            let desc  = readString("AXDescription", of: el)
            let value = readString("AXValue", of: el)
            let isEnabled = readBool("AXEnabled", of: el) ?? true
            let actions = readActions(of: el)

            // Skip featureless containers
            let hasContent = label != nil || desc != nil || value != nil || !actions.isEmpty
            if skipRoles.contains(role) && !hasContent { continue }

            snapshots.append(AXElementSnapshot(
                id: bfsID,
                role: role,
                label: label,
                description: desc,
                value: value,
                isEnabled: isEnabled,
                actions: actions
            ))
        }
        return SnapshotResult(windowTitle: title, elements: snapshots)
    }

    /// Re-locate an element by its BFS ID (1-indexed).
    static func findElement(byID id: Int, pid: pid_t, maxDepth: Int) -> AXUIElement? {
        guard let window = frontWindow(pid: pid) else { return nil }
        let all = collectBFS(root: window, maxDepth: maxDepth)
        guard id >= 1, id <= all.count else { return nil }
        return all[id - 1]
    }

    // MARK: Actions

    @discardableResult
    static func press(_ element: AXUIElement) -> Bool {
        AXUIElementPerformAction(element, "AXPress" as CFString) == .success
    }

    @discardableResult
    static func focus(_ element: AXUIElement) -> Bool {
        AXUIElementSetAttributeValue(element, "AXFocused" as CFString, kCFBooleanTrue) == .success
    }

    // MARK: Element Geometry

    static func elementCenter(of element: AXUIElement) -> CGPoint? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, "AXPosition" as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(element, "AXSize" as CFString, &sizeRef) == .success,
              let posVal = posRef, let sizeVal = sizeRef,
              CFGetTypeID(posVal) == AXValueGetTypeID(),
              CFGetTypeID(sizeVal) == AXValueGetTypeID() else { return nil }
        var pos = CGPoint.zero
        var size = CGSize.zero
        AXValueGetValue(posVal as! AXValue, .cgPoint, &pos)
        AXValueGetValue(sizeVal as! AXValue, .cgSize, &size)
        return CGPoint(x: pos.x + size.width / 2, y: pos.y + size.height / 2)
    }

    // MARK: Mouse Events

    static func mouseMove(to point: CGPoint) {
        guard let event = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved,
                                  mouseCursorPosition: point, mouseButton: .left) else { return }
        event.post(tap: .cghidEventTap)
    }

    @discardableResult
    static func mouseClick(at point: CGPoint) -> Bool {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let down = CGEvent(mouseEventSource: source, mouseType: .leftMouseDown,
                                 mouseCursorPosition: point, mouseButton: .left),
              let up = CGEvent(mouseEventSource: source, mouseType: .leftMouseUp,
                               mouseCursorPosition: point, mouseButton: .left) else { return false }
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return true
    }

    // MARK: Keyboard Input

    static func typeText(_ text: String) {
        for character in text {
            guard let source = CGEventSource(stateID: .hidSystemState),
                  let down = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true),
                  let up   = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) else { continue }
            let units = Array(String(character).utf16)
            down.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            up.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
        }
    }

    @discardableResult
    static func postKey(_ keyCode: CGKeyCode, flags: CGEventFlags = []) -> Bool {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let up   = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else { return false }
        down.flags = flags
        up.flags = flags
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return true
    }

    // MARK: JSON Encoding

    static func encodeSnapshotJSON(result: SnapshotResult, app: NSRunningApplication) -> String {
        var output: [String: Any] = [
            "app": app.localizedName ?? "",
            "pid": app.processIdentifier,
            "element_count": result.elements.count,
            "elements": result.elements.map(\.jsonDictionary),
        ]
        if let title = result.windowTitle { output["window"] = title }

        guard let data = try? JSONSerialization.data(withJSONObject: output, options: [.prettyPrinted, .sortedKeys]),
              let json = String(data: data, encoding: .utf8) else { return "{}" }
        return json
    }
}
