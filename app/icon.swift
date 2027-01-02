// Draws the app icon, a baby panda with a pacifier: swift app/icon.swift (writes app/AppIcon.icns)
import AppKit

func color(_ hex: Int) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}

func draw(_ c: CGContext) { // on a 1024 x 1024 canvas
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 185, cornerHeight: 185, transform: nil)
    c.saveGState()
    c.addPath(tile); c.clip()
    let colors = [color(0x8E3FD0), color(0xE8487F), color(0xF59A4A)]
    c.drawLinearGradient(CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: nil)!,
                         start: CGPoint(x: 100, y: 924), end: CGPoint(x: 924, y: 100), options: [])
    c.restoreGState()

    func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ hex: Int, tilt: CGFloat = 0) {
        c.saveGState()
        c.translateBy(x: x, y: y); c.rotate(by: tilt)
        c.setFillColor(color(hex)); c.fillEllipse(in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
        c.restoreGState()
    }
    let black = 0x2B2433, teal = 0x35C4C8, darkTeal = 0x1F9FA8
    c.addPath(tile); c.clip() // the body goes on below the tile
    oval(512, 130, 470, 480, 0xFFFFFF)
    c.saveGState() // black band over the shoulders
    c.addEllipse(in: CGRect(x: 277, y: -110, width: 470, height: 480)); c.clip()
    c.setFillColor(color(black)); c.fill(CGRect(x: 200, y: 245, width: 624, height: 200))
    c.restoreGState()
    oval(512, 150, 380, 260, 0xFFFFFF) // belly
    for side in [-1.0, 1.0] as [CGFloat] { oval(512 + side * 160, 228, 116, 220, black, tilt: -side * 0.3) } // arms

    c.translateBy(x: 512, y: 590); c.scaleBy(x: 0.8, y: 0.8); c.translateBy(x: -512, y: -510) // head
    for side in [-1.0, 1.0] as [CGFloat] { // ears, behind the head
        oval(512 + side * 225, 715, 210, 210, black)
        oval(512 + side * 225, 715, 105, 105, 0x6A5B78)
    }
    oval(512, 510, 640, 560, 0xFFFFFF)
    for side in [-1.0, 1.0] as [CGFloat] {
        oval(512 + side * 135, 540, 150, 190, black, tilt: -side * 0.5)
        oval(512 + side * 118, 562, 56, 56, 0xFFFFFF) // shine
        oval(512 + side * 142, 515, 24, 24, 0xFFFFFF)
        oval(512 + side * 222, 418, 88, 56, 0xFFB3C7) // cheek
    }
    oval(512, 462, 74, 48, black) // nose
    c.setStrokeColor(color(darkTeal)); c.setLineWidth(26) // pacifier: ring, shield, knob
    c.strokeEllipse(in: CGRect(x: 452, y: 216, width: 120, height: 120))
    oval(512, 365, 250, 124, teal)
    oval(512, 360, 96, 84, darkTeal)
    oval(500, 374, 30, 20, 0xBDF3F2)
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
