import SwiftUI
import DaozaiCore

/// Renders Daozai's expressive vector mascot using SwiftUI Canvas (faithfully matching `src/pet.rs`).
public struct DaozaiPetView: View {
    public let engine: PetEngine
    public let time: Double
    public let ink: Color

    public init(engine: PetEngine, time: Double, ink: Color) {
        self.engine = engine
        self.time = time
        self.ink = ink
    }

    public var body: some View {
        Canvas { ctx, size in
            let cx = size.width / 2.0
            let musicBob = engine.state == .music ? sin(engine.musicAge * 10.0) * 0.72 : 0.0
            let baseYOffset = (size.height - 30.0) / 2.0 + musicBob

            // 1. Eyes (capsule strokes with rounded caps & curve interpolation)
            drawEyes(ctx: &ctx, cx: cx, yBase: baseYOffset)

            // 2. Environment props (battery / fan / blanket)
            switch engine.activeProp {
            case .battery:
                drawBatteryProp(ctx: &ctx, cx: cx, yBase: baseYOffset)
            case .fan:
                drawFanProp(ctx: &ctx, cx: cx, yBase: baseYOffset)
            case .blanket:
                drawBlanketProp(ctx: &ctx, cx: cx, yBase: baseYOffset)
            case nil:
                break
            }

            // 3. State-specific overlays
            switch engine.state {
            case .dozing, .sleeping:
                let bob = (sin(time * 1.4) + 1.0) * 0.7
                let zColor = Color(red: 170/255, green: 160/255, blue: 1.0)
                ctx.draw(
                    Text("z").font(.system(size: 7.5, weight: .bold)).foregroundStyle(zColor),
                    at: CGPoint(x: cx + 15.5, y: baseYOffset + 12.0 - bob)
                )
                if engine.state == .sleeping {
                    ctx.draw(
                        Text("z").font(.system(size: 6.0, weight: .bold)).foregroundStyle(zColor),
                        at: CGPoint(x: cx + 20.0, y: baseYOffset + 7.5 - bob)
                    )
                }

            case .happy:
                let k = smoothstep(0.0, 0.2, engine.age) * (1.0 - smoothstep(1.5, 2.5, engine.age))
                if k > 0.01 {
                    let sparkleColor = DaozaiColors.green.opacity(k)
                    for (dx, y, r) in [(-17.0, 9.0, 2.2), (17.0, 8.0, 2.7)] {
                        var h = Path()
                        h.move(to: CGPoint(x: cx + dx - r, y: baseYOffset + y))
                        h.addLine(to: CGPoint(x: cx + dx + r, y: baseYOffset + y))
                        ctx.stroke(h, with: .color(sparkleColor), lineWidth: 1.2)
                        var v = Path()
                        v.move(to: CGPoint(x: cx + dx, y: baseYOffset + y - r))
                        v.addLine(to: CGPoint(x: cx + dx, y: baseYOffset + y + r))
                        ctx.stroke(v, with: .color(sparkleColor), lineWidth: 1.2)
                    }
                }

            case .satisfied:
                drawDroplet(ctx: &ctx, x: cx + 17.5, y: baseYOffset + 12.0, r: 3.4, color: DaozaiColors.cyan)

            case .music:
                drawMusicOverlay(ctx: &ctx, cx: cx, yBase: baseYOffset)

            case .worried where !engine.lowBattery:
                let bangRect = CGRect(x: cx + 16.5, y: baseYOffset + 7.5, width: 1.8, height: 4.5)
                ctx.fill(Path(roundedRect: bangRect, cornerRadius: 0.9), with: .color(DaozaiColors.yellow))
                let dotRect = CGRect(x: cx + 16.5, y: baseYOffset + 13.5, width: 1.8, height: 1.8)
                ctx.fill(Path(ellipseIn: dotRect), with: .color(DaozaiColors.yellow))

            default:
                break
            }
        }
        .frame(width: 46, height: 30)
    }

    private func drawEyes(ctx: inout GraphicsContext, cx: CGFloat, yBase: CGFloat) {
        let pair = [engine.leftEye, engine.rightEye]
        for (i, eye) in pair.enumerated() {
            let x = cx + (i == 0 ? -5.6 : 5.6) + engine.gazeX
            let y = yBase + 14.5 + engine.yOffset + eye.y + engine.gazeY
            var path = Path()
            for n in 0...12 {
                let q = Double(n) / 6.0 - 1.0
                let px = x + q * eye.spread
                let py = y + q * (eye.height / 2.0 + eye.tilt) + (1.0 - q * q) * eye.curve
                if n == 0 {
                    path.move(to: CGPoint(x: px, y: py))
                } else {
                    path.addLine(to: CGPoint(x: px, y: py))
                }
            }
            let strokeWidth: CGFloat = engine.state == .music
                ? CGFloat(3.5 - 0.8 * smoothstep(0.5, 1.5, abs(eye.spread)))
                : 3.5
            ctx.stroke(
                path,
                with: .color(ink),
                style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round, lineJoin: .round)
            )
        }
    }

    private func drawMusicOverlay(ctx: inout GraphicsContext, cx: CGFloat, yBase: CGFloat) {
        let y = yBase + engine.yOffset + engine.gazeY
        let blue = Color(red: 125/255, green: 193/255, blue: 1.0)

        // Headphones arch
        let archPoints: [(Double, Double)] = [
            (-12.7, 14.2), (-12.2, 10.8), (-10.4, 7.8), (-7.4, 5.6), (-4.0, 4.5), (0.0, 4.1),
            (4.0, 4.5), (7.4, 5.6), (10.4, 7.8), (12.2, 10.8), (12.7, 14.2)
        ]
        var arch = Path()
        for (idx, pt) in archPoints.enumerated() {
            let p = CGPoint(x: cx + pt.0, y: y + pt.1)
            if idx == 0 { arch.move(to: p) } else { arch.addLine(to: p) }
        }
        ctx.stroke(arch, with: .color(blue), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))

        for side in [-1.0, 1.0] {
            let ex = cx + side * 12.4
            ctx.fill(
                Path(roundedRect: CGRect(x: ex - 2.2, y: y + 11.8, width: 4.4, height: 7.8), cornerRadius: 2.2),
                with: .color(blue)
            )
            ctx.fill(
                Path(roundedRect: CGRect(x: ex + side * 1.8 - 0.85, y: y + 13.3, width: 1.7, height: 4.8), cornerRadius: 0.8),
                with: .color(ink)
            )
        }

        // Animated singing mouth
        let pulse = sin(engine.musicAge * 2.0) * 0.5 + 0.5
        func drawMouthOval(rx: Double, ry: Double) {
            let rect = CGRect(x: cx - 0.8 - rx, y: 20.7 + y - ry, width: rx * 2, height: ry * 2)
            ctx.stroke(Path(ellipseIn: rect), with: .color(ink), lineWidth: 1.0)
        }
        switch engine.musicPose {
        case .microphone: drawMouthOval(rx: 1.1, ry: 0.8 + pulse * 0.5)
        case .sideSing: drawMouthOval(rx: 1.5, ry: 0.8 + pulse * 0.3)
        case .highNote: drawMouthOval(rx: 1.7, ry: 1.6 + pulse * 0.5)
        case .squint: drawMouthOval(rx: 1.2, ry: 0.4 + pulse * 0.6)
        case .hum:
            var p = Path()
            p.move(to: CGPoint(x: cx - 2.7, y: 20.7 + y))
            p.addLine(to: CGPoint(x: cx - 1.8, y: 21.4 + y))
            p.addLine(to: CGPoint(x: cx - 0.8, y: 21.0 + y))
            p.addLine(to: CGPoint(x: cx + 0.2, y: 21.4 + y))
            p.addLine(to: CGPoint(x: cx + 1.1, y: 20.7 + y))
            ctx.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: 1.0, lineCap: .round, lineJoin: .round))
        case .smile:
            var p = Path()
            p.move(to: CGPoint(x: cx - 2.5, y: 20.6 + y))
            p.addQuadCurve(to: CGPoint(x: cx + 1.5, y: 20.6 + y), control: CGPoint(x: cx - 0.5, y: 22.6 + y))
            ctx.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: 1.0, lineCap: .round))
        }

        // Microphone or floating music note
        if [.microphone, .sideSing, .highNote].contains(engine.musicPose) {
            let hx = cx + 5.9 + sin(engine.musicAge * 0.95) * 0.2
            let hy = y + 20.8 + sin(engine.musicAge * 1.35) * 0.45
            let angle = 35.0 * .pi / 180.0 + sin(engine.musicAge * 1.1) * 0.07
            let p1 = CGPoint(x: hx + 2.2 * cos(angle), y: hy + 2.2 * sin(angle))
            let p2 = CGPoint(x: hx + 6.8 * cos(angle), y: hy + 6.8 * sin(angle))
            var handle = Path()
            handle.move(to: p1)
            handle.addLine(to: p2)
            ctx.stroke(handle, with: .color(Color(red: 176/255, green: 183/255, blue: 197/255)), style: StrokeStyle(lineWidth: 2.0, lineCap: .round))
            ctx.fill(
                Path(ellipseIn: CGRect(x: hx - 2.5, y: hy - 2.5, width: 5.0, height: 5.0)),
                with: .color(Color(red: 214/255, green: 222/255, blue: 234/255))
            )
        } else {
            let ny = yBase + 8.0 + sin(engine.musicAge * 1.4) * 0.7
            var stem = Path()
            stem.move(to: CGPoint(x: cx + 18.0, y: ny - 3.0))
            stem.addLine(to: CGPoint(x: cx + 18.0, y: ny + 3.0))
            stem.move(to: CGPoint(x: cx + 18.0, y: ny - 3.0))
            stem.addLine(to: CGPoint(x: cx + 20.2, y: ny - 2.0))
            ctx.stroke(stem, with: .color(ink), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
            ctx.fill(
                Path(ellipseIn: CGRect(x: cx + 15.4, y: ny + 1.6, width: 2.8, height: 2.8)),
                with: .color(ink)
            )
        }
    }

    private func drawBatteryProp(ctx: inout GraphicsContext, cx: CGFloat, yBase: CGFloat) {
        let y = yBase + 19.8 + 0.35 * sin(time * 2.2)
        let body = CGRect(x: cx - 8.0, y: y, width: 15.5, height: 7.5)
        ctx.fill(Path(roundedRect: body, cornerRadius: 2.0), with: .color(Color(white: 0.16)))
        ctx.stroke(Path(roundedRect: body, cornerRadius: 2.0), with: .color(DaozaiColors.redTop), lineWidth: 1.1)
        ctx.fill(Path(roundedRect: CGRect(x: cx + 8.2, y: y + 2.2, width: 1.7, height: 3.1), cornerRadius: 0.8), with: .color(DaozaiColors.redTop))
        ctx.fill(Path(roundedRect: CGRect(x: cx - 6.2, y: y + 1.6, width: 3.2, height: 4.3), cornerRadius: 0.8), with: .color(DaozaiColors.redTop))
    }

    private func drawFanProp(ctx: inout GraphicsContext, cx: CGFloat, yBase: CGFloat) {
        let x = cx + 13.2
        let y = yBase + 16.8 + 0.5 * sin(time * 2.0)
        let mint = DaozaiColors.mint
        ctx.fill(Path(roundedRect: CGRect(x: x - 1.2, y: y + 4.8, width: 2.4, height: 6.0), cornerRadius: 1.2), with: .color(mint))
        ctx.stroke(Path(ellipseIn: CGRect(x: x - 5.2, y: y - 5.2, width: 10.4, height: 10.4)), with: .color(mint), lineWidth: 1.0)
        for blade in 0..<3 {
            let a = time * 7.5 + Double(blade) * (.pi * 2.0 / 3.0)
            let bx = x + cos(a) * 2.7
            let by = y + sin(a) * 2.7
            ctx.fill(Path(ellipseIn: CGRect(x: bx - 1.6, y: by - 1.6, width: 3.2, height: 3.2)), with: .color(mint))
        }
        drawDroplet(ctx: &ctx, x: cx - 13.5, y: yBase + 9.0 + 0.7 * sin(time * 3.0), r: 2.4, color: DaozaiColors.cyan)
    }

    private func drawBlanketProp(ctx: inout GraphicsContext, cx: CGFloat, yBase: CGFloat) {
        let y = yBase + 19.7 + 0.55 * sin(time * 1.2)
        let lilac = Color(red: 187/255, green: 175/255, blue: 1.0)
        let deep = Color(red: 113/255, green: 100/255, blue: 208/255)
        ctx.fill(Path(roundedRect: CGRect(x: cx - 13.5, y: y, width: 27.0, height: max(4, yBase + 28.0 - y)), cornerRadius: 3.5), with: .color(deep))
        ctx.fill(Path(roundedRect: CGRect(x: cx - 13.5, y: y, width: 27.0, height: 2.8), cornerRadius: 1.4), with: .color(lilac))
        for dx in [-9.0, 5.0] {
            ctx.fill(Path(roundedRect: CGRect(x: cx + dx, y: y - 0.9, width: 4.0, height: 3.2), cornerRadius: 1.6), with: .color(ink))
        }
    }

    private func drawDroplet(ctx: inout GraphicsContext, x: CGFloat, y: CGFloat, r: CGFloat, color: Color) {
        var path = Path()
        path.move(to: CGPoint(x: x, y: y - r * 1.35))
        path.addQuadCurve(to: CGPoint(x: x + r, y: y + r * 0.25), control: CGPoint(x: x + r, y: y - r * 0.4))
        path.addArc(center: CGPoint(x: x, y: y + r * 0.25), radius: r, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
        path.addQuadCurve(to: CGPoint(x: x, y: y - r * 1.35), control: CGPoint(x: x - r, y: y - r * 0.4))
        path.closeSubpath()
        ctx.fill(path, with: .color(color))
    }

    private func smoothstep(_ edge0: Double, _ edge1: Double, _ x: Double) -> Double {
        let t = max(0, min(1, (x - edge0) / (edge1 - edge0)))
        return t * t * (3 - 2 * t)
    }
}
