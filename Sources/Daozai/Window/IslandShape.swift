import SwiftUI
import DaozaiCore

/// Exact SwiftUI port of Daozai's signature flared-shoulder notch silhouette (`src/shape.rs`).
///
/// The top shoulders flare smoothly outward with `(1 - t)^2.4`, meeting the top edge flush,
/// then descend vertically and round into generous bottom corners.
public struct DaozaiNotchShape: Shape {
    public var flare: CGFloat
    public var flareHeight: CGFloat
    public var bottomRadius: CGFloat

    public init(flare: CGFloat = 15, flareHeight: CGFloat = 14, bottomRadius: CGFloat = 28) {
        self.flare = flare
        self.flareHeight = flareHeight
        self.bottomRadius = bottomRadius
    }

    public var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(flare, AnimatablePair(flareHeight, bottomRadius)) }
        set {
            flare = newValue.first
            flareHeight = newValue.second.first
            bottomRadius = newValue.second.second
        }
    }

    public func path(in rect: CGRect) -> Path {
        let f = max(0, min(flare, rect.width * 0.22))
        let fh = max(1, min(flareHeight, rect.height * 0.5))
        let bodyLeft = rect.minX + f
        let bodyRight = rect.maxX - f
        let bodyWidth = max(1, bodyRight - bodyLeft)
        let r = max(0, min(bottomRadius, min(rect.height * 0.5, bodyWidth * 0.5)))

        let steps = 16
        var path = Path()
        // Start at top-left wing tip
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        // Top straight edge flush with screen top
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))

        // Right shoulder curve: wing = f * (1 - t)^2.4
        for i in 1...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let wing = f * pow(1.0 - t, 2.4)
            path.addLine(to: CGPoint(x: bodyRight + wing, y: rect.minY + fh * t))
        }

        // Right vertical side down to bottom-right corner arc
        path.addLine(to: CGPoint(x: bodyRight, y: rect.maxY - r))
        path.addArc(
            center: CGPoint(x: bodyRight - r, y: rect.maxY - r),
            radius: r,
            startAngle: .degrees(0),
            endAngle: .degrees(90),
            clockwise: false
        )

        // Bottom straight edge
        path.addLine(to: CGPoint(x: bodyLeft + r, y: rect.maxY))
        path.addArc(
            center: CGPoint(x: bodyLeft + r, y: rect.maxY - r),
            radius: r,
            startAngle: .degrees(90),
            endAngle: .degrees(180),
            clockwise: false
        )

        // Left vertical side up to shoulder bottom
        path.addLine(to: CGPoint(x: bodyLeft, y: rect.minY + fh))

        // Left shoulder curve ascending to top-left wing tip
        for i in stride(from: steps - 1, through: 0, by: -1) {
            let t = CGFloat(i) / CGFloat(steps)
            let wing = f * pow(1.0 - t, 2.4)
            path.addLine(to: CGPoint(x: bodyLeft - wing, y: rect.minY + fh * t))
        }

        path.closeSubpath()
        return path
    }
}

public struct AnyIslandShape: Shape {
    public let form: IslandForm
    public let isExpanded: Bool
    public let isMinimal: Bool

    public init(form: IslandForm, isExpanded: Bool, isMinimal: Bool) {
        self.form = form
        self.isExpanded = isExpanded
        self.isMinimal = isMinimal
    }

    public func path(in rect: CGRect) -> Path {
        switch form {
        case .notch:
            let flare: CGFloat = isExpanded ? 16 : (isMinimal ? 4 : 7)
            let flareH: CGFloat = isExpanded ? 15 : (isMinimal ? 4 : 9)
            let radius: CGFloat = isExpanded ? 28 : (isMinimal ? 3 : 13)
            return DaozaiNotchShape(flare: flare, flareHeight: flareH, bottomRadius: radius).path(in: rect)
        case .capsule:
            let radius: CGFloat = isExpanded ? 26 : rect.height / 2
            return RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect)
        }
    }
}
