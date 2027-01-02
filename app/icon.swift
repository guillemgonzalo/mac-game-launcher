// Draws the app icon, a gamepad with bull horns: swift app/icon.swift (writes app/AppIcon.icns)
import AppKit

func point(_ x: CGFloat, _ y: CGFloat, _ mirror: Bool) -> CGPoint { CGPoint(x: mirror ? 1024 - x : x, y: y) }

func draw(_ c: CGContext) { // on a 1024 x 1024 canvas
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 185, cornerHeight: 185, transform: nil)
    c.saveGState()
    c.addPath(tile); c.clip()
    let colors = [0x8E3FD0, 0xE8487F, 0xF59A4A].map {
        CGColor(srgbRed: CGFloat($0 >> 16) / 255, green: CGFloat($0 >> 8 & 255) / 255, blue: CGFloat($0 & 255) / 255, alpha: 1)
    }
    c.drawLinearGradient(CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: nil)!,
                         start: CGPoint(x: 100, y: 924), end: CGPoint(x: 924, y: 100), options: [])
    c.restoreGState()

    c.beginTransparencyLayer(auxiliaryInfo: nil) // so that the buttons can be cut out of the white
    c.setFillColor(.white); c.setStrokeColor(.white)
    for m in [false, true] {
        let p = CGMutablePath()
        p.move(to: point(512, 600, m)) // half of the gamepad
        p.addLine(to: point(650, 600, m))
        p.addCurve(to: point(785, 480, m), control1: point(730, 600, m), control2: point(770, 560, m))
        p.addCurve(to: point(815, 340, m), control1: point(805, 420, m), control2: point(820, 380, m))
        p.addCurve(to: point(700, 310, m), control1: point(805, 265, m), control2: point(735, 255, m))
        p.addCurve(to: point(600, 390, m), control1: point(668, 360, m), control2: point(650, 390, m))
        p.addLine(to: point(511, 390, m))
        p.addLine(to: point(511, 600, m))
        p.closeSubpath()
        c.addPath(p); c.fillPath()
        let h = CGMutablePath() // horn
        h.move(to: point(610, 590, m))
        h.addCurve(to: point(775, 800, m), control1: point(715, 610, m), control2: point(785, 680, m))
        h.addCurve(to: point(730, 550, m), control1: point(870, 690, m), control2: point(840, 570, m))
        h.closeSubpath()
        c.addPath(h); c.fillPath()
    }
    c.setLineWidth(24) // nose ring
    c.strokeEllipse(in: CGRect(x: 467, y: 300, width: 90, height: 104))
    c.setBlendMode(.clear)
    c.fill(CGRect(x: 340, y: 478, width: 110, height: 36))
    c.fill(CGRect(x: 377, y: 441, width: 36, height: 110))
    c.fillEllipse(in: CGRect(x: 580, y: 448, width: 54, height: 54))
    c.fillEllipse(in: CGRect(x: 638, y: 498, width: 54, height: 54))
    c.endTransparencyLayer()
}

let set = FileManager.default.temporaryDirectory.appending(path: "AppIcon.iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = size * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let c = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
        c.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
        draw(c)
        try rep.representation(using: .png, properties: [:])!
            .write(to: set.appending(path: "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"))
    }
}
let p = try Process.run(URL(filePath: "/usr/bin/iconutil"), arguments: ["-c", "icns", set.path, "-o", "app/AppIcon.icns"])
p.waitUntilExit()
exit(p.terminationStatus)
