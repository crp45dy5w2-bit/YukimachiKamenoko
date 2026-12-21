import SwiftUI
import simd

/// 構造式（かめのこ）を、墨で描いていくように描く。
struct StructureView: View {
    let skeleton: Skeleton
    var night = false
    /// 描きおわるまでの秒数
    var duration = 1.8
    /// false なら、はじめから描きおわった形
    var animated = true

    @State private var begin = Date()
    @State private var drawing = true

    var body: some View {
        let live = animated && drawing
        TimelineView(.animation(paused: !live)) { tl in
            let t = live ? min(1, tl.date.timeIntervalSince(begin) / duration) : 1
            Canvas { ctx, size in draw(&ctx, size: size, t: t) }
        }
        .task(id: duration) {
            guard animated else { return }
            begin = Date()
            drawing = true
            try? await Task.sleep(for: .seconds(duration + 0.1))
            drawing = false
        }
        .accessibilityHidden(true)
    }

    // MARK: 描く

    private var ink: Color { night ? Color(red: 0.88, green: 0.90, blue: 0.95) : Color(white: 0.20) }

    static func color(_ element: String, night: Bool) -> Color? {
        let c: (Double, Double, Double)
        switch element {
        case "O": c = night ? (1.0, 0.62, 0.58) : (0.74, 0.27, 0.25)
        case "N": c = night ? (0.60, 0.75, 1.0) : (0.22, 0.38, 0.72)
        case "S": c = night ? (0.95, 0.83, 0.45) : (0.68, 0.52, 0.10)
        case "F", "Cl": c = night ? (0.60, 0.88, 0.65) : (0.20, 0.52, 0.32)
        case "Br": c = night ? (0.92, 0.62, 0.48) : (0.60, 0.28, 0.18)
        case "I": c = night ? (0.82, 0.65, 0.95) : (0.48, 0.28, 0.62)
        case "P": c = night ? (1.0, 0.72, 0.45) : (0.78, 0.42, 0.10)
        default: return nil
        }
        return Color(red: c.0, green: c.1, blue: c.2)
    }

    private func draw(_ ctx: inout GraphicsContext, size: CGSize, t: Double) {
        let sk = skeleton
        let w = sk.bounds.max.x - sk.bounds.min.x, h = sk.bounds.max.y - sk.bounds.min.y
        let pad: CGFloat = animated ? 26 : 8
        let scale = min((size.width - pad * 2) / max(w, 0.5), (size.height - pad * 2) / max(h, 0.5), 40)
        let center = (sk.bounds.min + sk.bounds.max) / 2
        // MOL の y は上向きなので、ひっくり返す
        func pt(_ v: SIMD2<Double>) -> CGPoint {
            CGPoint(x: size.width / 2 + (v.x - center.x) * scale, y: size.height / 2 - (v.y - center.y) * scale)
        }
        let line = max(animated ? 1.1 : 0.8, scale * 0.045)
        let fontSize = max(animated ? 9 : 5.5, min(19, scale * 0.42))
        let gap = Double(fontSize) * 0.62 / scale   // 文字のまわりは線をあける（結合の長さ 1 に対して）

        // 結合ひとつにかける時間（全体に対して）
        let span = 0.22
        func progress(_ start: Double) -> Double { min(1, max(0, (t * (1 + span) - start) / span)) }

        for b in sk.bonds {
            let f = progress(b.start)
            guard f > 0 else { continue }
            let A = sk.atoms[b.a], B = sk.atoms[b.b]
            var pa = A.p, pb = B.p
            let dir = simd_normalize(pb - pa)
            if A.labeled { pa += dir * gap }
            if B.labeled { pb -= dir * gap }
            // 先に見えた原子の側から伸びていく
            let fromA = sk.atomStart[b.a] <= sk.atomStart[b.b]
            let (s0, s1) = fromA ? (pa, pb) : (pb, pa)
            let e = s0 + (s1 - s0) * f
            let (qa, qb) = fromA ? (pa, e) : (e, pb)
            let normal = SIMD2(-dir.y, dir.x)

            func stroke(_ p: SIMD2<Double>, _ q: SIMD2<Double>, _ width: CGFloat = line) {
                var path = Path()
                path.move(to: pt(p)); path.addLine(to: pt(q))
                ctx.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: width, lineCap: .round))
            }

            switch (b.order, b.stereo) {
            case (1, 1): // くさび（手前に出ている）
                let half = normal * 0.11
                var path = Path()
                path.move(to: pt(qa))
                path.addLine(to: pt(qb + half * (fromA ? f : 1)))
                path.addLine(to: pt(qb - half * (fromA ? f : 1)))
                path.closeSubpath()
                ctx.fill(path, with: .color(ink))
            case (1, 6): // 破線（奥に引っこんでいる）
                let n = 7
                for k in 0...n {
                    let u = Double(k) / Double(n)
                    guard u <= f + 0.001 else { break }
                    let p = pa + (pb - pa) * u
                    let half = normal * (0.02 + 0.10 * u)
                    stroke(p - half, p + half, line * 0.8)
                }
            case (2, _), (4, _):
                if let c = b.ringCenter {
                    // 2本目は環の内側に、少し短く
                    stroke(qa, qb)
                    let side = simd_dot(c - A.p, normal) > 0 ? 1.0 : -1.0
                    let off = normal * 0.17 * side
                    let shrink = (pb - pa) * 0.14
                    let ia = pa + shrink + off, ib = pb - shrink + off
                    let ie = (fromA ? ia : ib) + ((fromA ? ib : ia) - (fromA ? ia : ib)) * f
                    if b.order == 4 {
                        var path = Path()
                        path.move(to: pt(fromA ? ia : ib)); path.addLine(to: pt(ie))
                        ctx.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: line, lineCap: .round, dash: [3, 3]))
                    } else {
                        stroke(fromA ? ia : ie, fromA ? ie : ib)
                    }
                } else {
                    let off = normal * 0.085
                    stroke(qa + off, qb + off)
                    stroke(qa - off, qb - off)
                }
            case (3, _):
                let off = normal * 0.13
                stroke(qa, qb)
                stroke(qa + off, qb + off)
                stroke(qa - off, qb - off)
            default:
                stroke(qa, qb)
            }
        }

        // 原子の記号（明朝体）
        let font = Font.custom("Hiragino Mincho ProN", size: fontSize).weight(.semibold)
        let small = Font.custom("Hiragino Mincho ProN", size: fontSize * 0.68).weight(.semibold)
        for (i, a) in sk.atoms.enumerated() where a.labeled {
            let alpha = min(1, max(0, (t * 1.22 - sk.atomStart[i]) / 0.12))
            guard alpha > 0 else { continue }
            let color = Self.color(a.element, night: night) ?? ink
            let left = sk.hydrogenOnLeft(i)

            var el = Text(a.element).font(font)
            var hy = Text("")
            if a.hydrogens > 0 {
                hy = Text("H").font(font)
                if a.hydrogens > 1 { hy = hy + Text("\(a.hydrogens)").font(small).baselineOffset(-fontSize * 0.22) }
            }
            if a.charge != 0 {
                let sign = (abs(a.charge) > 1 ? "\(abs(a.charge))" : "") + (a.charge > 0 ? "+" : "−")
                el = el + Text(sign).font(small).baselineOffset(fontSize * 0.42)
            }
            let elOnly = ctx.resolve(Text(a.element).font(font))
            let ew = elOnly.measure(in: size).width
            let whole = ctx.resolve((left ? hy + el : el + hy).foregroundColor(color))
            let p = pt(a.p)
            var layer = ctx
            layer.opacity = alpha
            if left {
                layer.draw(whole, at: CGPoint(x: p.x + ew / 2, y: p.y), anchor: .trailing)
            } else {
                layer.draw(whole, at: CGPoint(x: p.x - ew / 2, y: p.y), anchor: .leading)
            }
        }
    }
}
