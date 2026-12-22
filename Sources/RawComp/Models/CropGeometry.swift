import CoreGraphics

/// Crop rects are normalized with y measured from the bottom, matching Core Image.
enum CropGeometry {
    /// The rect spanned by dragging from `start` to `end`. Locking the aspect keeps the image's own
    /// ratio, which in normalized coordinates means equal width and height.
    static func rect(from start: CGPoint, to end: CGPoint, locksAspect: Bool) -> CGRect {
        var width = abs(end.x - start.x)
        var height = abs(end.y - start.y)

        if locksAspect {
            let availableWidth = end.x < start.x ? start.x : 1 - start.x
            let availableHeight = end.y < start.y ? start.y : 1 - start.y
            let side = min(max(width, height), availableWidth, availableHeight)
            width = side
            height = side
        }

        return CGRect(
            x: end.x < start.x ? start.x - width : start.x,
            y: end.y < start.y ? start.y - height : start.y,
            width: width,
            height: height
        ).clampedUnit()
    }

    /// Converts between bottom-origin and top-origin normalized rects.
    static func flippedVertically(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: 1 - rect.maxY, width: rect.width, height: rect.height)
    }
}
