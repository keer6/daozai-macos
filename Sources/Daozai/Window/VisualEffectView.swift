import SwiftUI
import AppKit
import DaozaiCore

public struct NativeVisualEffectView: NSViewRepresentable {
    public let material: NSVisualEffectView.Material
    public let blendingMode: NSVisualEffectView.BlendingMode
    public let appearanceName: NSAppearance.Name?

    public init(
        material: NSVisualEffectView.Material,
        blendingMode: NSVisualEffectView.BlendingMode = .behindWindow,
        appearanceName: NSAppearance.Name? = nil
    ) {
        self.material = material
        self.blendingMode = blendingMode
        self.appearanceName = appearanceName
    }

    public func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.state = .active
        view.isEmphasized = true
        updateNSView(view, context: context)
        return view
    }

    public func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = .active
        if let appearanceName {
            nsView.appearance = NSAppearance(named: appearanceName)
        } else {
            nsView.appearance = nil
        }
    }
}

/// Dynamically instantiates Apple's macOS 26+ `NSGlassEffectView` at runtime when present,
/// so the codebase compiles cleanly on both Xcode 16 (macOS 15 SDK) and Xcode 26/27+.
public struct NativeLiquidGlassView: NSViewRepresentable {
    public let cornerRadius: CGFloat
    public let tintColor: NSColor?

    public static var isAvailableAtRuntime: Bool {
        NSClassFromString("NSGlassEffectView") != nil
    }

    public init(cornerRadius: CGFloat, tintColor: NSColor? = nil) {
        self.cornerRadius = cornerRadius
        self.tintColor = tintColor
    }

    public func makeNSView(context: Context) -> NSView {
        guard let glassClass = NSClassFromString("NSGlassEffectView") as? NSView.Type else {
            let fallback = NSVisualEffectView()
            fallback.material = .hudWindow
            fallback.blendingMode = .behindWindow
            fallback.state = .active
            return fallback
        }
        let view = glassClass.init(frame: .zero)
        updateNSView(view, context: context)
        return view
    }

    public func updateNSView(_ nsView: NSView, context: Context) {
        guard let glassClass = NSClassFromString("NSGlassEffectView"),
              nsView.isKind(of: glassClass)
        else { return }
        // NSGlassEffectViewStyleClear == 1
        nsView.setValue(1, forKey: "style")
        nsView.setValue(cornerRadius, forKey: "cornerRadius")
        if let tintColor {
            nsView.setValue(tintColor, forKey: "tintColor")
        }
        if nsView.responds(to: NSSelectorFromString("setEffectIsInteractive:")) {
            let interactive = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            nsView.setValue(interactive, forKey: "effectIsInteractive")
        }
    }
}

public struct IslandSkinBackground: View {
    public let skin: IslandSkin
    public let form: IslandForm
    public let isExpanded: Bool
    public let isMinimal: Bool
    public let dockEdge: IslandDockEdge
    public let mergeCollapsedHardwareNotch: Bool
    public let cloudTint: Color
    public let normalizedCursor: CGPoint // 0..1 inside island
    public let animationTime: Double

    public init(
        skin: IslandSkin,
        form: IslandForm,
        isExpanded: Bool,
        isMinimal: Bool,
        dockEdge: IslandDockEdge = .top,
        mergeCollapsedHardwareNotch: Bool = false,
        cloudTint: Color,
        normalizedCursor: CGPoint,
        animationTime: Double = 0
    ) {
        self.skin = skin
        self.form = form
        self.isExpanded = isExpanded
        self.isMinimal = isMinimal
        self.dockEdge = dockEdge
        self.mergeCollapsedHardwareNotch = mergeCollapsedHardwareNotch
        self.cloudTint = cloudTint
        self.normalizedCursor = normalizedCursor
        self.animationTime = animationTime
    }

    public var body: some View {
        let shape = AnyIslandShape(
            form: form,
            isExpanded: isExpanded,
            isMinimal: isMinimal,
            dockEdge: dockEdge
        )
        let palette = SkinPalette(skin: skin)
        let reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let effectiveCursor = reduceMotion
            ? CGPoint(x: 0.5, y: 0.5)
            : CGPoint(
                x: max(0.1, min(0.9, normalizedCursor.x)),
                y: max(0.1, min(0.9, normalizedCursor.y))
            )

        // On notched MacBooks, keeping the collapsed top notch pure OLED black avoids a bright glass seam around the physical camera cutout.
        if dockEdge == .top && mergeCollapsedHardwareNotch && !isExpanded {
            Color.black
                .clipShape(shape)
                .shadow(color: Color.black.opacity(0.18), radius: 6, x: 0, y: 2)
        } else {
            ZStack {
                switch skin {
                case .classicBlack:
                    Color.black

                case .cream:
                    LinearGradient(
                        colors: [
                            Color(red: 252/255, green: 248/255, blue: 241/255),
                            Color(red: 246/255, green: 240/255, blue: 229/255)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )

                case .frostedLight:
                    if reduceTransparency {
                        Color(red: 242/255, green: 242/255, blue: 247/255)
                    } else {
                        ZStack {
                            NativeVisualEffectView(
                                material: .hudWindow,
                                blendingMode: .behindWindow,
                                appearanceName: .aqua
                            )
                            LinearGradient(
                                colors: [Color.white.opacity(0.62), Color.white.opacity(0.36)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        }
                    }

                case .frostedDark:
                    if reduceTransparency {
                        Color(red: 28/255, green: 28/255, blue: 32/255)
                    } else {
                        ZStack {
                            NativeVisualEffectView(
                                material: .hudWindow,
                                blendingMode: .behindWindow,
                                appearanceName: .darkAqua
                            )
                            LinearGradient(
                                colors: [Color.black.opacity(0.55), Color.black.opacity(0.38)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        }
                    }

                case .liquidGlass:
                    if reduceTransparency {
                        Color(red: 24/255, green: 26/255, blue: 32/255)
                    } else if NativeLiquidGlassView.isAvailableAtRuntime, form == .capsule {
                        ZStack {
                            NativeLiquidGlassView(
                                cornerRadius: isExpanded ? 26 : 15,
                                tintColor: NSColor.black.withAlphaComponent(0.22)
                            )
                            LinearGradient(
                                colors: [Color.white.opacity(0.16), Color.clear, Color.black.opacity(0.18)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        }
                    } else {
                        // Flared notch silhouette or macOS 14–15 fallback: crisp behind-window blur + glass specular sheen
                        ZStack {
                            NativeVisualEffectView(
                                material: .hudWindow,
                                blendingMode: .behindWindow,
                                appearanceName: .darkAqua
                            )
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.18),
                                    Color.black.opacity(0.32),
                                    Color.black.opacity(0.46)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        }
                    }

                case .floatingCloud:
                    ZStack {
                        if !reduceTransparency {
                            NativeVisualEffectView(
                                material: .hudWindow,
                                blendingMode: .behindWindow,
                                appearanceName: .darkAqua
                            )
                        }
                        Color.black.opacity(reduceTransparency ? 0.92 : 0.42)
                        RadialGradient(
                            colors: [
                                cloudTint.opacity(0.46),
                                cloudTint.opacity(0.18),
                                Color.clear
                            ],
                            center: UnitPoint(x: effectiveCursor.x, y: effectiveCursor.y),
                            startRadius: 12,
                            endRadius: isExpanded ? 260 : 120
                        )
                        RadialGradient(
                            colors: [
                                DaozaiColors.cyan.opacity(0.18),
                                Color.clear
                            ],
                            center: .topTrailing,
                            startRadius: 8,
                            endRadius: 200
                        )
                    }

                case .snowfall:
                    ZStack {
                        if !reduceTransparency {
                            NativeVisualEffectView(
                                material: .hudWindow,
                                blendingMode: .behindWindow,
                                appearanceName: .darkAqua
                            )
                        }
                        LinearGradient(
                            colors: [
                                Color(red: 12/255, green: 20/255, blue: 38/255).opacity(reduceTransparency ? 0.96 : 0.84),
                                Color(red: 18/255, green: 30/255, blue: 52/255).opacity(reduceTransparency ? 0.96 : 0.78)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        RadialGradient(
                            colors: [Color(red: 150/255, green: 198/255, blue: 1.0).opacity(0.16), Color.clear],
                            center: .topTrailing,
                            startRadius: 6,
                            endRadius: isExpanded ? 240 : 120
                        )
                        SnowfallAtmosphereCanvas(
                            time: reduceMotion ? 1.8 : animationTime,
                            isExpanded: isExpanded
                        )
                    }

                case .gentleRain:
                    ZStack {
                        if !reduceTransparency {
                            NativeVisualEffectView(
                                material: .hudWindow,
                                blendingMode: .behindWindow,
                                appearanceName: .darkAqua
                            )
                        }
                        LinearGradient(
                            colors: [
                                Color(red: 11/255, green: 24/255, blue: 31/255).opacity(reduceTransparency ? 0.96 : 0.85),
                                Color(red: 16/255, green: 34/255, blue: 42/255).opacity(reduceTransparency ? 0.96 : 0.79)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        RadialGradient(
                            colors: [Color(red: 90/255, green: 202/255, blue: 218/255).opacity(0.14), Color.clear],
                            center: .topLeading,
                            startRadius: 8,
                            endRadius: isExpanded ? 240 : 120
                        )
                        GentleRainAtmosphereCanvas(
                            time: reduceMotion ? 1.2 : animationTime,
                            isExpanded: isExpanded
                        )
                    }
                }
            }
            .clipShape(shape)
            .overlay(
                shape
                    .stroke(palette.strokeBorder, lineWidth: skin == .classicBlack ? 0.6 : 1.0)
            )
            .shadow(
                color: Color.black.opacity(isExpanded ? 0.34 : (form == .capsule ? 0.25 : 0.16)),
                radius: isExpanded ? 18 : 8,
                x: dockEdge == .left ? (isExpanded ? 6 : 2) : (dockEdge == .right ? (isExpanded ? -6 : -2) : 0),
                y: dockEdge == .top ? (isExpanded ? 8 : 3) : 2
            )
        }
    }
}

// MARK: - Dynamic Atmospheric Canvases (Snowfall & Gentle Rain)

private struct SnowfallAtmosphereCanvas: View {
    let time: Double
    let isExpanded: Bool

    var body: some View {
        Canvas { ctx, size in
            guard size.width > 10, size.height > 10 else { return }
            let count = isExpanded ? 36 : 16
            // 2D R2 low-discrepancy quasi-random sequence (uncorrelated X/Y distribution)
            let alphaX = 0.7548776662466927
            let alphaY = 0.5698402909980532
            for i in 0..<count {
                let idx = Double(i + 1)
                let layer = Double(i % 3) // 0=far, 1=mid, 2=near
                let speed = 13.0 + layer * 8.5 + (idx * 0.317).truncatingRemainder(dividingBy: 1.0) * 6.5
                let baseX = (idx * alphaX).truncatingRemainder(dividingBy: 1.0) * Double(size.width)
                let sway = sin(time * (0.85 + layer * 0.32) + idx * 1.9) * (5.0 + layer * 3.5)
                let x = (baseX + sway).truncatingRemainder(dividingBy: Double(size.width))
                let wrappedX = x < 0 ? x + Double(size.width) : x

                let initialY = (idx * alphaY).truncatingRemainder(dividingBy: 1.0) * Double(size.height + 16)
                let y = (initialY + time * speed).truncatingRemainder(dividingBy: Double(size.height + 16)) - 8.0

                let radius = CGFloat(1.0 + layer * 0.75)
                let alpha = 0.24 + layer * 0.17
                let rect = CGRect(x: CGFloat(wrappedX) - radius, y: CGFloat(y) - radius, width: radius * 2, height: radius * 2)
                ctx.fill(Path(ellipseIn: rect), with: .color(Color.white.opacity(alpha)))
            }
        }
        .allowsHitTesting(false)
    }
}

private struct GentleRainAtmosphereCanvas: View {
    let time: Double
    let isExpanded: Bool

    var body: some View {
        Canvas { ctx, size in
            guard size.width > 10, size.height > 10 else { return }
            let count = isExpanded ? 36 : 16
            for i in 0..<count {
                let layer = Double(i % 3)
                let speed = 88.0 + layer * 42.0 + Double((i * 19) % 23)
                let baseX = (Double(i) * 0.7548776662).truncatingRemainder(dividingBy: 1.0) * Double(size.width + 40) - 10
                let initialY = (Double(i) * 0.5698402909).truncatingRemainder(dividingBy: 1.0) * Double(size.height + 30)
                let y = (initialY + time * speed).truncatingRemainder(dividingBy: Double(size.height + 30)) - 15.0
                let x = baseX - (y * 0.16)

                let length = CGFloat(7.0 + layer * 4.5)
                var drop = Path()
                drop.move(to: CGPoint(x: CGFloat(x), y: CGFloat(y)))
                drop.addLine(to: CGPoint(x: CGFloat(x) - length * 0.18, y: CGFloat(y) + length))
                let alpha = 0.14 + layer * 0.10
                ctx.stroke(
                    drop,
                    with: .color(Color(red: 168/255, green: 230/255, blue: 244/255).opacity(alpha)),
                    style: StrokeStyle(lineWidth: 0.75 + CGFloat(layer) * 0.25, lineCap: .round)
                )
            }

            // Soft bottom-edge rain mist glint when expanded
            if isExpanded {
                let mistRect = CGRect(x: 0, y: size.height - 26, width: size.width, height: 26)
                ctx.fill(
                    Path(mistRect),
                    with: .linearGradient(
                        Gradient(colors: [Color.clear, Color(red: 132/255, green: 216/255, blue: 232/255).opacity(0.08)]),
                        startPoint: CGPoint(x: size.width / 2, y: size.height - 26),
                        endPoint: CGPoint(x: size.width / 2, y: size.height)
                    )
                )
            }
        }
        .allowsHitTesting(false)
    }
}
