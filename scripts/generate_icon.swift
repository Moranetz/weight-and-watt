import AppKit
import CoreText

let size = 1024
let url = URL(fileURLWithPath: "/Users/marion/Documents/weight-and-watt/WeightAndWatt/Assets.xcassets/AppIcon.appiconset/icon-1024.png")

let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: size, pixelsHigh: size,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
    isPlanar: false, colorSpaceName: .deviceRGB,
    bytesPerRow: 0, bitsPerPixel: 0
)!

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
let ctx = NSGraphicsContext.current!.cgContext

// background — warm cream
ctx.setFillColor(NSColor(calibratedRed: 0.97, green: 0.95, blue: 0.91, alpha: 1).cgColor)
ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))

// hairline frame, faint
ctx.setStrokeColor(NSColor(calibratedRed: 0.65, green: 0.60, blue: 0.55, alpha: 0.4).cgColor)
ctx.setLineWidth(2)
ctx.stroke(CGRect(x: 60, y: 60, width: size - 120, height: size - 120))

// "&" monogram in NY serif, sage
let attrs: [NSAttributedString.Key: Any] = [
    .font: NSFont(name: "NewYork-Light", size: 760) ?? NSFont(name: "TimesNewRomanPS-ItalicMT", size: 760) ?? NSFont.systemFont(ofSize: 760, weight: .light),
    .foregroundColor: NSColor(calibratedRed: 0.42, green: 0.55, blue: 0.45, alpha: 1)
]
let str = NSAttributedString(string: "&", attributes: attrs)
let textSize = str.size()
let rect = CGRect(
    x: (CGFloat(size) - textSize.width) / 2,
    y: (CGFloat(size) - textSize.height) / 2 - 40,
    width: textSize.width,
    height: textSize.height
)
str.draw(in: rect)

// faint underline mark — invokes a setpoint reference line
ctx.setStrokeColor(NSColor(calibratedRed: 0.42, green: 0.55, blue: 0.45, alpha: 0.7).cgColor)
ctx.setLineWidth(3)
ctx.move(to: CGPoint(x: 380, y: 240))
ctx.addLine(to: CGPoint(x: 644, y: 240))
ctx.strokePath()

NSGraphicsContext.restoreGraphicsState()

if let data = bitmap.representation(using: .png, properties: [:]) {
    try? data.write(to: url)
    print("wrote \(url.path)")
}
