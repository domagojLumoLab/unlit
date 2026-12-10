// The app icon (C2: two leaves as lungs) and the launch screen's mark.
// Run: swift docs/design/app-icon.swift Unlit/Resources/Assets.xcassets
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

struct Style { let bg: CGColor?; let leaf: CGColor; let warm: CGColor; let vein: CGColor? }

func render(_ style: Style, size: Int = 1024, to path: String) {
    let info = style.bg == nil ? CGImageAlphaInfo.premultipliedLast.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info)!
    if let bg = style.bg { ctx.setFillColor(bg); ctx.fill(CGRect(x: 0, y: 0, width: size, height: size)) }
    let s = CGFloat(size) / 120
    ctx.translateBy(x: 0, y: CGFloat(size)); ctx.scaleBy(x: s, y: -s); ctx.translateBy(x: -280, y: -40)
    ctx.setLineCap(.round)
    // stem
    ctx.setStrokeColor(style.leaf); ctx.setLineWidth(5)
    ctx.move(to: CGPoint(x: 340, y: 58)); ctx.addLine(to: CGPoint(x: 340, y: 84))
    ctx.addCurve(to: CGPoint(x: 334, y: 96), control1: CGPoint(x: 340, y: 89), control2: CGPoint(x: 337, y: 92))
    ctx.move(to: CGPoint(x: 340, y: 84))
    ctx.addCurve(to: CGPoint(x: 346, y: 96), control1: CGPoint(x: 340, y: 89), control2: CGPoint(x: 343, y: 92))
    ctx.strokePath()
    func lung(_ m: CGFloat) -> CGPath {  // m = +1 right, -1 left, mirrored around x=340
        let p = CGMutablePath(); let x = { (v: CGFloat) in 340 + m * v }
        p.move(to: CGPoint(x: x(6), y: 92))
        p.addCurve(to: CGPoint(x: x(40), y: 128), control1: CGPoint(x: x(28), y: 92), control2: CGPoint(x: x(40), y: 112))
        p.addCurve(to: CGPoint(x: x(16), y: 138), control1: CGPoint(x: x(40), y: 140), control2: CGPoint(x: x(28), y: 144))
        p.addCurve(to: CGPoint(x: x(6), y: 112), control1: CGPoint(x: x(8), y: 134), control2: CGPoint(x: x(6), y: 124))
        p.closeSubpath(); return p
    }
    ctx.addPath(lung(-1)); ctx.setFillColor(style.leaf); ctx.fillPath()
    ctx.addPath(lung(1)); ctx.setFillColor(style.warm); ctx.fillPath()
    func vein(_ m: CGFloat) {
        let x = { (v: CGFloat) in 340 + m * v }
        ctx.move(to: CGPoint(x: x(9), y: 100))
        ctx.addCurve(to: CGPoint(x: x(29), y: 134), control1: CGPoint(x: x(18), y: 112), control2: CGPoint(x: x(25), y: 124))
    }
    ctx.setLineWidth(2.6)
    if let v = style.vein { ctx.setStrokeColor(v) } else { ctx.setBlendMode(.clear) }
    vein(-1); vein(1); ctx.strokePath()
    let image = ctx.makeImage()!
    let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil); CGImageDestinationFinalize(dest)
}

let assets = CommandLine.arguments[1]
let icon = "\(assets)/AppIcon.appiconset"
render(Style(bg: color(0x2F5D50), leaf: color(0xF6F1E9), warm: color(0xA8653A), vein: color(0x2F5D50)), to: "\(icon)/AppIcon.png")
render(Style(bg: nil, leaf: color(0xEFE8DC), warm: color(0xC98A5B), vein: nil), to: "\(icon)/AppIcon-dark.png")
render(Style(bg: nil, leaf: color(0xFFFFFF), warm: color(0xB8B8B8), vein: nil), to: "\(icon)/AppIcon-tinted.png")
// Launch mark: the icon's drawing on a clear background (165 pt square, mark about 110 pt) over
// the LaunchBackground colour, the icon's green.
let mark = Style(bg: nil, leaf: color(0xF6F1E9), warm: color(0xA8653A), vein: nil)
render(mark, size: 330, to: "\(assets)/LaunchMark.imageset/LaunchMark@2x.png")
render(mark, size: 495, to: "\(assets)/LaunchMark.imageset/LaunchMark@3x.png")
