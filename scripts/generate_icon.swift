// Draws the app icon from the same scale the app shows. Run from the project folder:
//   swiftc -parse-as-library scripts/generate_icon.swift WeightAndWatt/Theme/Palette.swift \
//     WeightAndWatt/Theme/WorldComponents.swift -o /tmp/icon && /tmp/icon
import SwiftUI
import ImageIO
import UniformTypeIdentifiers

// The app's Theme.swift needs UIKit. The icon only needs its lettering.
enum Theme {
    static func slab(_ size: CGFloat) -> Font { .custom("Rockwell-Bold", size: size) }
}

@main @MainActor struct Icon {
    static func main() {
        let art = ZStack {
            Palette.field
            BathroomScale(top: "+4 LB", bottom: "", pretzel: true, still: true)
                .frame(width: 900)
                .offset(x: 14, y: 6)
        }
        .frame(width: 1024, height: 1024)
        let renderer = ImageRenderer(content: art)
        renderer.isOpaque = true
        let url = URL(fileURLWithPath: "WeightAndWatt/Assets.xcassets/AppIcon.appiconset/icon-1024.png")
        guard let image = renderer.cgImage,
              let out = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { fatalError("no icon") }
        CGImageDestinationAddImage(out, image, nil)
        guard CGImageDestinationFinalize(out) else { fatalError("not written") }
        print("wrote \(url.path)")
    }
}
