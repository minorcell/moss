import AppKit
import SwiftUI

@MainActor
enum MossLogoAsset {
    private static let resourceName = "logo"

    private static let cachedImage: NSImage? = {
        guard let url = Bundle.module.url(forResource: resourceName, withExtension: "svg"),
              let image = NSImage(contentsOf: url) else {
            return nil
        }
        return image
    }()

    static func image() -> NSImage? {
        cachedImage
    }

    static func statusBarImage(pointSize: CGFloat = 16) -> NSImage? {
        guard let image = cachedImage else { return nil }

        let targetSize = NSSize(width: pointSize, height: pointSize)
        let rendered = NSImage(size: targetSize)
        rendered.lockFocus()
        image.draw(
            in: NSRect(origin: .zero, size: targetSize),
            from: .zero,
            operation: .sourceOver,
            fraction: 1.0
        )
        rendered.unlockFocus()
        rendered.isTemplate = true

        return rendered
    }
}

struct MossLogoMark: View {
    var size: CGFloat = 14

    var body: some View {
        Group {
            if let image = MossLogoAsset.image() {
                Image(nsImage: image)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: "sparkles")
                    .resizable()
                    .scaledToFit()
            }
        }
        .frame(width: size, height: size)
    }
}
