import Foundation

/// The geometry of the square board seen from above at an angle (F5-122): the `side` × `side` grid of
/// `BoardLayout` turned a quarter so it lies as a diamond, De Poort (the bottom-left cell, row `side − 1`, column 0) at
/// the front. The hero walks up the left edge of the diamond away from the player, along the back, and down the right
/// edge towards the front. Points are in view coordinates (y down), relative to the view's top-left corner.
/// Geometry only: which tile lies where comes from `BoardLayout`, what a tile does from the engine.
nonisolated struct IsoBoard: Equatable, Sendable {
    let side: Int
    let size: CGSize

    /// The height of a tile's top relative to its width: how far the board is tilted towards the player.
    static let squash: CGFloat = 0.56
    /// The fraction of the view's height above the board: room for the figure behind it.
    static let headroom: CGFloat = 0.27

    /// Half the width of one cell's diamond.
    var halfWidth: CGFloat {
        let n = CGFloat(max(side, 2))
        let byWidth = size.width * 0.94 / (2 * n)
        let byHeight = size.height * (1 - Self.headroom - 0.05) / (2 * n * Self.squash + 0.6)
        return max(4, min(byWidth, byHeight))
    }

    /// Half the height of one cell's diamond.
    var halfHeight: CGFloat { halfWidth * Self.squash }

    /// The thickness of a tile stone, drawn below its top.
    var thickness: CGFloat { halfWidth * 0.32 }

    /// The centre of the board.
    var centre: CGPoint {
        let n = CGFloat(max(side, 2))
        let boardHeight = 2 * n * halfHeight
        let top = size.height * Self.headroom
        let free = max(0, size.height - top - boardHeight - thickness * 2)
        return CGPoint(x: size.width / 2, y: top + free * 0.5 + boardHeight / 2)
    }

    private var middle: CGFloat { CGFloat(side - 1) / 2 }

    /// The centre of the top of the cell in `row` (from the top of the grid) and `column` (from the left).
    func point(row: Int, column: Int) -> CGPoint { point(row: CGFloat(row), column: CGFloat(column)) }

    /// The same for a point between cells (a pawn on its way).
    func point(row: CGFloat, column: CGFloat) -> CGPoint {
        let p = column, q = CGFloat(side - 1) - row
        return CGPoint(x: centre.x + (p - q) * halfWidth,
                       y: centre.y + (2 * middle - p - q) * halfHeight)
    }

    /// The four corners of a cell's top (left, back, right, front), `inset` as a fraction of the cell.
    func diamond(row: Int, column: Int, inset: CGFloat = 0.08) -> [CGPoint] {
        let c = point(row: row, column: column)
        let w = halfWidth * (1 - inset), h = halfHeight * (1 - inset)
        return [CGPoint(x: c.x - w, y: c.y), CGPoint(x: c.x, y: c.y - h),
                CGPoint(x: c.x + w, y: c.y), CGPoint(x: c.x, y: c.y + h)]
    }

    /// The four corners of the whole board's top, grown by `margin` cells (left, back, right, front).
    func outline(margin: CGFloat) -> [CGPoint] {
        let low = -0.5 - margin, high = CGFloat(side - 1) + 0.5 + margin
        return [point(row: low, column: low), point(row: low, column: high),
                point(row: high, column: high), point(row: high, column: low)]
    }

    /// The cell under a point, if it lies on the grid: the inverse of `point(row:column:)`.
    func cell(at point: CGPoint) -> (row: Int, column: Int)? {
        guard halfWidth > 0, halfHeight > 0 else { return nil }
        let a = (point.x - centre.x) / halfWidth          // p − q
        let b = 2 * middle - (point.y - centre.y) / halfHeight   // p + q
        let p = ((a + b) / 2).rounded(), q = ((b - a) / 2).rounded()
        let row = CGFloat(side - 1) - q
        guard p >= 0, q >= 0, p < CGFloat(side), q < CGFloat(side) else { return nil }
        return (Int(row), Int(p))
    }

    /// Draw order: a cell further back lies under one in front.
    func depth(row: Int, column: Int) -> CGFloat { point(row: row, column: column).y }
}
