import AppKit

struct ActUITool: AgentTool {
    let definition = AgentToolDefinition(
        name: "act_ui",
        summary: """
        Perform a UI action on an element from the last observe_ui snapshot. \
        Actions: \
        press — click a button, link, or row via AX action; \
        focus — activate a text field or control; \
        type — focus a field, clear it, then type text; \
        key — post a keyboard shortcut (e.g. "return", "escape", "cmd+a", "cmd+f", "down", "space"); \
        hover — move the mouse over an element to reveal hover-only controls (e.g. play buttons on list rows), then re-observe; \
        click — send a real mouse click at the element's screen position, bypassing AX when press fails.
        """,
        sideEffectLevel: .localWrite,
        inputSchema: .object([
            "type": .string("object"),
            "properties": .object([
                "element_id": .object([
                    "type": .string("integer"),
                    "description": .string("The id from observe_ui. Required for press, focus, and type actions."),
                ]),
                "action": .object([
                    "type": .string("string"),
                    "enum": .array([.string("press"), .string("focus"), .string("type"), .string("key"), .string("hover"), .string("click")]),
                    "description": .string("Action to perform on the element."),
                ]),
                "value": .object([
                    "type": .string("string"),
                    "description": .string("Text to type (action=type), or key combo (action=key, e.g. 'cmd+return', 'escape', 'down')."),
                ]),
                "app_name": .object([
                    "type": .string("string"),
                    "description": .string("App name. Omit to use the focused app."),
                ]),
                "bundle_id": .object([
                    "type": .string("string"),
                    "description": .string("Bundle ID. Takes priority over app_name."),
                ]),
                "max_depth": .object([
                    "type": .string("integer"),
                    "description": .string("Must match the depth used in observe_ui. Default 6."),
                ]),
            ]),
            "required": .array([.string("action")]),
            "additionalProperties": .bool(false),
        ])
    )

    func execute(arguments: [String: String]) async throws -> AgentToolExecutionResult {
        guard AXBridge.isPermissionGranted else {
            let msg = "Accessibility permission not granted. Open System Settings → Privacy & Security → Accessibility and enable Moss."
            return AgentToolExecutionResult(summary: msg, rawOutput: msg)
        }

        guard let action = arguments["action"]?.trimmedNonEmpty?.lowercased() else {
            throw AgentToolError.invalidArguments("action is required")
        }

        // key action doesn't need an app or element_id
        if action == "key" {
            return try performKeyAction(arguments: arguments)
        }

        let bundleID = arguments["bundle_id"]?.trimmedNonEmpty
        let appName  = arguments["app_name"]?.trimmedNonEmpty
        let maxDepth = arguments["max_depth"].flatMap(Int.init) ?? 6

        let app: NSRunningApplication
        if bundleID != nil || appName != nil {
            guard let found = AXBridge.resolveApp(bundleID: bundleID, name: appName) else {
                let msg = "App not found: \(bundleID ?? appName ?? "unknown")"
                return AgentToolExecutionResult(summary: msg, rawOutput: msg)
            }
            app = found
        } else {
            guard let focused = AXBridge.focusedApp() else {
                let msg = "No focused app."
                return AgentToolExecutionResult(summary: msg, rawOutput: msg)
            }
            app = focused
        }

        guard let idString = arguments["element_id"], let elementID = Int(idString) else {
            throw AgentToolError.invalidArguments("element_id (integer) is required for action '\(action)'")
        }

        guard let element = AXBridge.findElement(byID: elementID, pid: app.processIdentifier, maxDepth: maxDepth) else {
            let msg = "Element \(elementID) not found — run observe_ui again to get fresh ids."
            return AgentToolExecutionResult(summary: msg, rawOutput: msg)
        }

        switch action {
        case "press":
            let ok = AXBridge.press(element)
            let msg = ok ? "Pressed element \(elementID)." : "press failed on element \(elementID) — element may not support AXPress."
            return AgentToolExecutionResult(summary: msg, rawOutput: msg)

        case "focus":
            let ok = AXBridge.focus(element)
            let msg = ok ? "Focused element \(elementID)." : "focus failed on element \(elementID)."
            return AgentToolExecutionResult(summary: msg, rawOutput: msg)

        case "hover":
            guard let center = AXBridge.elementCenter(of: element) else {
                let msg = "Could not read position of element \(elementID)."
                return AgentToolExecutionResult(summary: msg, rawOutput: msg)
            }
            AXBridge.mouseMove(to: center)
            let hoverMsg = "Hovered over element \(elementID) — re-observe to see revealed controls."
            return AgentToolExecutionResult(summary: hoverMsg, rawOutput: hoverMsg)

        case "click":
            guard let center = AXBridge.elementCenter(of: element) else {
                let msg = "Could not read position of element \(elementID)."
                return AgentToolExecutionResult(summary: msg, rawOutput: msg)
            }
            let clicked = AXBridge.mouseClick(at: center)
            let clickMsg = clicked
                ? "Clicked element \(elementID) at (\(Int(center.x)), \(Int(center.y)))."
                : "Mouse click failed on element \(elementID)."
            return AgentToolExecutionResult(summary: clickMsg, rawOutput: clickMsg)

        case "type":
            guard let value = arguments["value"]?.trimmedNonEmpty else {
                throw AgentToolError.invalidArguments("value is required for action=type")
            }
            AXBridge.focus(element)
            // Select-all + delete to clear existing content, then type
            AXBridge.postKey(0, flags: .maskCommand)  // Cmd+A
            AXBridge.postKey(51)                       // Delete/Backspace
            AXBridge.typeText(value)
            let msg = "Typed into element \(elementID): \"\(value)\""
            return AgentToolExecutionResult(summary: msg, rawOutput: msg)

        default:
            throw AgentToolError.invalidArguments("Unknown action '\(action)'. Use press, focus, type, key, hover, or click.")
        }
    }

    // MARK: - Key Action

    private func performKeyAction(arguments: [String: String]) throws -> AgentToolExecutionResult {
        guard let combo = arguments["value"]?.trimmedNonEmpty?.lowercased() else {
            throw AgentToolError.invalidArguments("value is required for action=key (e.g. 'return', 'cmd+f', 'escape')")
        }

        let parts = combo.components(separatedBy: "+")
        let keyName = parts.last ?? combo
        let modifiers = Set(parts.dropLast())

        guard let keyCode = Self.keyCode(for: keyName) else {
            throw AgentToolError.invalidArguments("Unknown key '\(keyName)'. Supported: return, escape, space, tab, delete, up, down, left, right, a-z, 0-9.")
        }

        var flags: CGEventFlags = []
        if modifiers.contains("cmd")   { flags.insert(.maskCommand) }
        if modifiers.contains("shift") { flags.insert(.maskShift) }
        if modifiers.contains("opt")   { flags.insert(.maskAlternate) }
        if modifiers.contains("ctrl")  { flags.insert(.maskControl) }

        let ok = AXBridge.postKey(keyCode, flags: flags)
        let msg = ok ? "Posted key: \(combo)." : "Failed to post key: \(combo)."
        return AgentToolExecutionResult(summary: msg, rawOutput: msg)
    }

    private static func keyCode(for name: String) -> CGKeyCode? {
        let named: [String: CGKeyCode] = [
            "return": 36, "enter": 36,
            "escape": 53, "esc": 53,
            "space": 49,
            "tab": 48,
            "delete": 51, "backspace": 51,
            "up": 126, "down": 125, "left": 123, "right": 124,
            "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96,
            "f6": 97, "f7": 98, "f8": 100, "f9": 101, "f10": 109,
            // letter keys (ANSI US)
            "a": 0, "b": 11, "c": 8, "d": 2, "e": 14, "f": 3,
            "g": 5, "h": 4, "i": 34, "j": 38, "k": 40, "l": 37,
            "m": 46, "n": 45, "o": 31, "p": 35, "q": 12, "r": 15,
            "s": 1, "t": 17, "u": 32, "v": 9, "w": 13, "x": 7,
            "y": 16, "z": 6,
            // digit keys
            "0": 29, "1": 18, "2": 19, "3": 20, "4": 21,
            "5": 23, "6": 22, "7": 26, "8": 28, "9": 25,
        ]
        return named[name]
    }
}
