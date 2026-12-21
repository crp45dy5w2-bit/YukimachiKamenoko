// かめのこ（ベンゼン環）の中に雪の結晶があるアプリアイコン (1024x1024 PNG) を描く。
// 使い方: swift Tools/make_icon.swift <出力先.png>
import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png"
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(red: r, green: g, blue: b, alpha: a) }
let blue = rgb(0.40, 0.50, 0.66)

// 背景：上は白、下はほんのり青い雪の日の空
let bg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                    colors: [rgb(1, 1, 1), rgb(0.86, 0.90, 0.96)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: size), end: .zero, options: [])

// 小さな雪の粒
var seed: UInt64 = 7
func rnd() -> CGFloat {
    seed = seed &* 6364136223846793005 &+ 1442695040888963407
    return CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1)
}
ctx.setFillColor(rgb(0.62, 0.68, 0.78, 0.35))
for _ in 0..<30 {
    let x = rnd() * size, y = rnd() * size, r = 6 + rnd() * 10
    if hypot(x - size / 2, y - size / 2) < 560 { continue }
    ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
}

// かめのこ（ベンゼン環）：六角形と、内側の二重結合
let c = CGPoint(x: size / 2, y: size / 2 - 10)
func point(_ d: CGFloat, _ a: CGFloat) -> CGPoint { CGPoint(x: c.x + cos(a) * d, y: c.y + sin(a) * d) }
let ringR: CGFloat = 330
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 30, color: rgb(0.25, 0.33, 0.48, 0.25))
ctx.setStrokeColor(blue)
ctx.setLineWidth(46)
for i in 0..<6 {
    let pt = point(ringR, CGFloat(i) * .pi / 3 + .pi / 2)
    i == 0 ? ctx.move(to: pt) : ctx.addLine(to: pt)
}
ctx.closePath()
ctx.strokePath()
ctx.restoreGState()
// 内側の線（ひとつおきに3本）
ctx.setStrokeColor(rgb(0.62, 0.70, 0.82))
ctx.setLineWidth(30)
for i in stride(from: 0, to: 6, by: 2) {
    let a0 = CGFloat(i) * .pi / 3 + .pi / 2, a1 = a0 + .pi / 3
    let p0 = point(ringR - 82, a0), p1 = point(ringR - 82, a1)
    let t: CGFloat = 0.16
    ctx.move(to: CGPoint(x: p0.x + (p1.x - p0.x) * t, y: p0.y + (p1.y - p0.y) * t))
    ctx.addLine(to: CGPoint(x: p1.x + (p0.x - p1.x) * t, y: p1.y + (p0.y - p1.y) * t))
}
ctx.strokePath()

// まんなかに雪の結晶
ctx.setStrokeColor(blue)
let R: CGFloat = 118
ctx.setLineWidth(18)
for i in 0..<6 {
    let a = CGFloat(i) * .pi / 3 + .pi / 2
    ctx.move(to: c)
    ctx.addLine(to: point(R, a))
    for (at, len) in [(0.42, 0.20), (0.64, 0.20), (0.84, 0.12)] as [(CGFloat, CGFloat)] {
        let base = point(R * at, a)
        for side in [-1.0, 1.0] as [CGFloat] {
            let ba = a + side * .pi / 3
            ctx.move(to: base)
            ctx.addLine(to: CGPoint(x: base.x + cos(ba) * R * len, y: base.y + sin(ba) * R * len))
        }
    }
}
ctx.strokePath()

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("wrote \(out)")
