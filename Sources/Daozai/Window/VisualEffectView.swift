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

    public init(
        skin: IslandSkin,
        form: IslandForm,
        isExpanded: Bool,
        isMinimal: Bool,
        dockEdge: IslandDockEdge = .top,
        mergeCollapsedHardwareNotch: Bool = false,
        cloudTint: Color,
        normalizedCursor: CGPoint
    ) {
        self.skin = skin
        self.form = form
        self.isExpanded = isExpanded
        self.isMinimal = isMinimal
        self.dockEdge = dockEdge
        self.mergeCollapsedHardwareNotch = mergeCollapsedHardwareNotch
        self.cloudTint = cloudTint
        self.normalizedCursor = normalizedCursor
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
