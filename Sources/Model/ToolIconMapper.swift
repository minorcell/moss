import Foundation

enum ToolIconMapper {
    static func symbolName(for toolName: String) -> String {
        switch toolName {
        case "run_shell":
            return "terminal.fill"
        case "run_applescript":
            return "scroll.fill"
        case "list_shortcuts":
            return "list.bullet"
        case "run_shortcut":
            return "bolt.fill"
        case "observe_ui":
            return "eye.fill"
        case "act_ui":
            return "cursorarrow.click.2"
        default:
            return "wrench.and.screwdriver.fill"
        }
    }
}
