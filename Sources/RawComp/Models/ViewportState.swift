import CoreGraphics

enum ZoomMode: String, Equatable, Sendable, Codable {
    case fit
    case actual
    case manual
}

struct ViewportState: Equatable, Sendable, Codable {
    var zoomMode: ZoomMode = .fit
    var zoomScale: CGFloat = 1.0
    var normalizedCenter: CGPoint = CGPoint(x: 0.5, y: 0.5)
    var visibleRectNormalized: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)
    var rotationQuarterTurns: Int = 0

    func clamped() -> ViewportState {
        ViewportState(
            zoomMode: zoomMode,
            zoomScale: min(max(zoomScale, 0.05), 20.0),
            normalizedCenter: normalizedCenter.clampedUnit(),
            visibleRectNormalized: visibleRectNormalized.clampedUnit(),
            rotationQuarterTurns: rotationQuarterTurns
        )
    }

    /// The visible rect in the coordinates of the unrotated image (origin at the top left).
    var visibleImageRectNormalized: CGRect {
        let rect = visibleRectNormalized.clampedUnit()
        switch ((rotationQuarterTurns % 4) + 4) % 4 {
        case 1:
            return CGRect(x: rect.minY, y: 1 - rect.maxX, width: rect.height, height: rect.width)
        case 2:
            return CGRect(x: 1 - rect.maxX, y: 1 - rect.maxY, width: rect.width, height: rect.height)
        case 3:
            return CGRect(x: 1 - rect.maxY, y: rect.minX, width: rect.height, height: rect.width)
        default:
            return rect
        }
    }

    /// Equality that ignores floating-point noise from layout.
    func isNearlyEqual(to other: ViewportState) -> Bool {
        func close(_ lhs: CGFloat, _ rhs: CGFloat) -> Bool {
            abs(lhs - rhs) < 0.0005
        }

        let rect = visibleRectNormalized
        let otherRect = other.visibleRectNormalized
        return zoomMode == other.zoomMode
            && rotationQuarterTurns == other.rotationQuarterTurns
            && close(zoomScale, other.zoomScale)
            && close(normalizedCenter.x, other.normalizedCenter.x)
            && close(normalizedCenter.y, other.normalizedCenter.y)
            && close(rect.minX, otherRect.minX)
            && close(rect.minY, otherRect.minY)
            && close(rect.width, otherRect.width)
            && close(rect.height, otherRect.height)
    }
}

private extension CGPoint {
    func clampedUnit() -> CGPoint {
        CGPoint(
            x: min(max(x, 0), 1),
            y: min(max(y, 0), 1)
        )
    }
}

extension CGRect {
    func clampedUnit() -> CGRect {
        let minX = min(max(origin.x, 0), 1)
        let minY = min(max(origin.y, 0), 1)
        let maxX = min(max(origin.x + size.width, minX), 1)
        let maxY = min(max(origin.y + size.height, minY), 1)
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}
