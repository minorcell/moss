import AppKit
import Foundation

struct ObserveUITool: AgentTool {
    let definition = AgentToolDefinition(
        name: "observe_ui",
        summary: """
        Read the UI element tree of a running macOS app and return a structured snapshot. \
        Returns elements with ids, roles, labels, values, and available actions. \
        Always call this before act_ui so you know which element_id to target. \
        Omit app_name/bundle_id to observe the currently focused app.
        """,
        sideEffectLevel: .readOnly,
        inputSchema: .object([
            "type": .string("object"),
            "properties": .object([
                "app_name": .object([
                    "type": .string("string"),
                    "description": .string("App name (e.g. 'Safari'). Omit to use the focused app."),
                ]),
                "bundle_id": .object([
                    "type": .string("string"),
                    "description": .string("Bundle ID (e.g. 'com.apple.Safari'). Takes priority over app_name."),
                ]),
                "max_depth": .object([
                    "type": .string("integer"),
                    "description": .string("BFS traversal depth. Default 6. Increase for deeply nested UIs."),
                ]),
            ]),
            "required": .array([]),
            "additionalProperties": .bool(false),
        ])
    )

    func execute(arguments: [String: String]) async throws -> AgentToolExecutionResult {
        guard AXBridge.isPermissionGranted else {
            let msg = "Accessibility permission not granted. Open System Settings → Privacy & Security → Accessibility and enable Moss."
            return AgentToolExecutionResult(summary: msg, rawOutput: msg)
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

        let result = AXBridge.snapshot(pid: app.processIdentifier, maxDepth: maxDepth)
        let json = AXBridge.encodeSnapshotJSON(result: result, app: app)
        let summary = "\(result.elements.count) elements in \(app.localizedName ?? "app") — window: \(result.windowTitle ?? "unknown")."
        return AgentToolExecutionResult(summary: summary, rawOutput: json)
    }
}
