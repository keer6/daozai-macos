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

public struct DaozaiSideNotchShape: Shape {
    public let isRightEdge: Bool
    public var flare: CGFloat
    public var flareWidth: CGFloat
    public var outerRadius: CGFloat

    public init(
        isRightEdge: Bool = false,
        flare: CGFloat = 14,
        flareWidth: CGFloat = 13,
        outerRadius: CGFloat = 26
    ) {
        self.isRightEdge = isRightEdge
        self.flare = flare
        self.flareWidth = flareWidth
        self.outerRadius = outerRadius
    }

    public var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(flare, AnimatablePair(flareWidth, outerRadius)) }
        set {
            flare = newValue.first
            flareWidth = newValue.second.first
            outerRadius = newValue.second.second
        }
    }

    public func path(in rect: CGRect) -> Path {
        let f = max(0, min(flare, rect.height * 0.22))
        let fw = max(1, min(flareWidth, rect.width * 0.5))
        let bodyTop = rect.minY + f
        let bodyBottom = rect.maxY - f
        let bodyHeight = max(1, bodyBottom - bodyTop)
        let r = max(0, min(outerRadius, min(rect.width * 0.5, bodyHeight * 0.5)))

        let steps = 16
        var path = Path()

        if !isRightEdge {
            // Left screen edge flush: top-left tip -> flared top shoulder -> top-right arc -> right side -> bottom-right arc -> flared bottom shoulder -> left edge
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            for i in 1...steps {
                let t = CGFloat(i) / CGFloat(steps)
                let wing = f * pow(1.0 - t, 2.4)
                path.addLine(to: CGPoint(x: rect.minX + fw * t, y: bodyTop - wing))
            }

            path.addLine(to: CGPoint(x: rect.maxX - r, y: bodyTop))
            path.addArc(
                center: CGPoint(x: rect.maxX - r, y: bodyTop + r),
                radius: r,
                startAngle: .degrees(-90),
                endAngle: .degrees(0),
                clockwise: false
            )

            path.addLine(to: CGPoint(x: rect.maxX, y: bodyBottom - r))
            path.addArc(
                center: CGPoint(x: rect.maxX - r, y: bodyBottom - r),
                radius: r,
                startAngle: .degrees(0),
                endAngle: .degrees(90),
                clockwise: false
            )

            path.addLine(to: CGPoint(x: rect.minX + fw, y: bodyBottom))
            for i in stride(from: steps - 1, through: 0, by: -1) {
                let t = CGFloat(i) / CGFloat(steps)
                let wing = f * pow(1.0 - t, 2.4)
                path.addLine(to: CGPoint(x: rect.minX + fw * t, y: bodyBottom + wing))
            }
            path.closeSubpath()
        } else {
            // Right screen edge flush: clockwise perimeter starting at top-left corner -> top edge -> flared right top shoulder -> right edge -> flared right bottom shoulder -> bottom edge -> bottom-left arc -> left edge -> top-left arc
            path.move(to: CGPoint(x: rect.minX + r, y: bodyTop))
            path.addLine(to: CGPoint(x: rect.maxX - fw, y: bodyTop))
            for i in stride(from: steps - 1, through: 0, by: -1) {
                let t = CGFloat(i) / CGFloat(steps)
                let wing = f * pow(1.0 - t, 2.4)
                path.addLine(to: CGPoint(x: rect.maxX - fw * t, y: bodyTop - wing))
            }

            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            for i in 1...steps {
                let t = CGFloat(i) / CGFloat(steps)
                let wing = f * pow(1.0 - t, 2.4)
                path.addLine(to: CGPoint(x: rect.maxX - fw * t, y: bodyBottom + wing))
            }

            path.addLine(to: CGPoint(x: rect.minX + r, y: bodyBottom))
            path.addArc(
                center: CGPoint(x: rect.minX + r, y: bodyBottom - r),
                radius: r,
                startAngle: .degrees(90),
                endAngle: .degrees(180),
                clockwise: false
            )

            path.addLine(to: CGPoint(x: rect.minX, y: bodyTop + r))
            path.addArc(
                center: CGPoint(x: rect.minX + r, y: bodyTop + r),
                radius: r,
                startAngle: .degrees(180),
                endAngle: .degrees(270),
                clockwise: false
            )
            path.closeSubpath()
        }

        return path
    }
}

public struct AnyIslandShape: Shape {
    public let form: IslandForm
    public let isExpanded: Bool
    public let isMinimal: Bool
    public let dockEdge: IslandDockEdge

    public init(form: IslandForm, isExpanded: Bool, isMinimal: Bool, dockEdge: IslandDockEdge = .top) {
        self.form = form
        self.isExpanded = isExpanded
        self.isMinimal = isMinimal
        self.dockEdge = dockEdge
    }

    public func path(in rect: CGRect) -> Path {
        switch (dockEdge, form) {
        case (.top, .notch):
            let flare: CGFloat = isExpanded ? 16 : (isMinimal ? 4 : 7)
            let flareH: CGFloat = isExpanded ? 15 : (isMinimal ? 4 : 9)
            let radius: CGFloat = isExpanded ? 28 : (isMinimal ? 3 : 13)
            return DaozaiNotchShape(flare: flare, flareHeight: flareH, bottomRadius: radius).path(in: rect)

        case (.left, .notch), (.right, .notch):
            let flare: CGFloat = isExpanded ? 14 : (isMinimal ? 4 : 7)
            let flareW: CGFloat = isExpanded ? 13 : (isMinimal ? 4 : 8)
            let radius: CGFloat = isExpanded ? 26 : (isMinimal ? 3 : 14)
            return DaozaiSideNotchShape(
                isRightEdge: dockEdge == .right,
                flare: flare,
                flareWidth: flareW,
                outerRadius: radius
            ).path(in: rect)

        case (_, .capsule):
            let radius: CGFloat = isExpanded ? 26 : min(rect.width, rect.height) / 2
            return RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect)
        }
    }
}
