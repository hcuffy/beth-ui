import Foundation

public struct RowArrangement: Sendable, Equatable {
    public let origins: [CGPoint]
    public let size: CGSize

    public init(sizes: [CGSize], width: CGFloat, spacing: CGFloat) {
        var origins: [CGPoint] = []
        var cursor = CGPoint.zero
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for size in sizes {
            if cursor.x > 0, cursor.x + size.width > width {
                cursor = CGPoint(x: 0, y: cursor.y + rowHeight + spacing)
                rowHeight = 0
            }
            origins.append(cursor)
            widest = max(widest, cursor.x + size.width)
            cursor.x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        self.origins = origins
        self.size = CGSize(width: widest, height: cursor.y + rowHeight)
    }
}
