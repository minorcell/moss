import SwiftUI

struct SettingsButtonStyle: ButtonStyle {
    var prominence: Prominence = .regular

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let baseOpacity: Double = prominence == .prominent ? 0.2 : 0.1
        let pressedOpacity = configuration.isPressed ? baseOpacity + 0.08 : baseOpacity
        let effectiveOpacity = isEnabled ? pressedOpacity : 0.06

        return configuration.label
            .font(.callout.weight(.semibold))
            .foregroundStyle(.white.opacity(isEnabled ? 0.92 : 0.42))
            .padding(.vertical, 8)
            .padding(.horizontal, 14)
            .background(.white.opacity(effectiveOpacity))
            .clipShape(.capsule)
    }
}

extension SettingsButtonStyle {
    enum Prominence {
        case regular
        case prominent
    }
}
