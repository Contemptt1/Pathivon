import SwiftUI

struct SplitVDiagonalMask: Shape {
    enum Half {
        case leftTop
        case rightBottom
    }

    struct Seam {
        let start: CGPoint
        let end: CGPoint

        func x(at y: CGFloat) -> CGFloat {
            let safeDeltaY = max(end.y - start.y, 1)
            let slope = (end.x - start.x) / safeDeltaY
            return start.x + ((y - start.y) * slope)
        }
    }

    let half: Half
    let seam: Seam
    var seamOverlap: CGFloat = 1.5

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let overlap = min(seamOverlap, rect.width * 0.02)
        let topPoint = CGPoint(x: seam.x(at: rect.minY), y: rect.minY)
        let bottomPoint = CGPoint(x: seam.x(at: rect.maxY), y: rect.maxY)

        switch half {
        case .leftTop:
            // This panel covers the splash above and to the left of the v seam.
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: topPoint.x + overlap, y: topPoint.y))
            path.addLine(to: CGPoint(x: bottomPoint.x + overlap, y: bottomPoint.y))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        case .rightBottom:
            // This panel covers the splash below and to the right of the v seam.
            path.move(to: CGPoint(x: topPoint.x - overlap, y: topPoint.y))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: bottomPoint.x - overlap, y: bottomPoint.y))
        }

        path.closeSubpath()
        return path
    }
}

#Preview("Left Panel") {
    ZStack {
        LinearGradient(colors: [.white, .blue.opacity(0.25)], startPoint: .topLeading, endPoint: .bottomTrailing)
        Text("Pathivon")
            .font(.system(size: 36, weight: .semibold, design: .rounded))
    }
    .frame(width: 240, height: 240)
    .mask(
        SplitVDiagonalMask(
            half: .leftTop,
            seam: .init(
                start: CGPoint(x: 112, y: 72),
                end: CGPoint(x: 128, y: 176)
            )
        )
    )
}

#Preview("Right Panel") {
    ZStack {
        LinearGradient(colors: [.white, .blue.opacity(0.25)], startPoint: .topLeading, endPoint: .bottomTrailing)
        Text("Pathivon")
            .font(.system(size: 36, weight: .semibold, design: .rounded))
    }
    .frame(width: 240, height: 240)
    .mask(
        SplitVDiagonalMask(
            half: .rightBottom,
            seam: .init(
                start: CGPoint(x: 112, y: 72),
                end: CGPoint(x: 128, y: 176)
            )
        )
    )
}
