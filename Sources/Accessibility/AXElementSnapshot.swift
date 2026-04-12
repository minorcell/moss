import Foundation

/// A serializable snapshot of a single UI element from the AX tree.
struct AXElementSnapshot: Sendable {
    let id: Int          // 1-indexed BFS position in the element tree
    let role: String     // AXRole (e.g. AXButton, AXStaticText)
    let label: String?   // AXTitle
    let description: String?  // AXDescription
    let value: String?   // AXValue (stringified)
    let isEnabled: Bool
    let actions: [String]  // AXPress, AXFocus, etc.
}

// MARK: - JSON encoding

extension AXElementSnapshot {
    /// Encodes the snapshot to a compact dictionary, omitting nil/empty fields.
    var jsonDictionary: [String: Any] {
        var dict: [String: Any] = [
            "id": id,
            "role": role,
        ]
        if let label { dict["label"] = label }
        if let description { dict["description"] = description }
        if let value { dict["value"] = value }
        if !isEnabled { dict["enabled"] = false }
        if !actions.isEmpty { dict["actions"] = actions }
        return dict
    }
}
