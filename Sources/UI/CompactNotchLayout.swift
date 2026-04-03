import SwiftUI

enum CompactNotchLayout {
    static let defaultSideWidth: CGFloat = 74
    static let minSideWidth: CGFloat = 56
    static let maxSideWidth: CGFloat = 112
    static let sideHeight: CGFloat = 24

    static func clampedSideWidth(_ value: CGFloat) -> CGFloat {
        Swift.max(minSideWidth, Swift.min(maxSideWidth, value))
    }

    static func clampedSideWidth(_ value: Double) -> Double {
        let minimum = Double(minSideWidth)
        let maximum = Double(maxSideWidth)
        return Swift.max(minimum, Swift.min(maximum, value))
    }
}
