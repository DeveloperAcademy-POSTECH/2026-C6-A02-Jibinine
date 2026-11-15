import SwiftUI

/// 본체와 꼬리를 하나의 윤곽으로 그려 접합선과 날카로운 삼각형을 없앤다.
struct HomeSpeechBubbleShape: Shape {
    var pointsRight: Bool
    var pointsDown = false

    func path(in rect: CGRect) -> Path {
        if pointsDown {
            let rotatedBounds = CGRect(origin: .zero, size: CGSize(width: rect.height, height: rect.width))
            let outline = Self(pointsRight: true).path(in: rotatedBounds)
            return outline.applying(CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: rect.maxX, ty: rect.minY))
        }
        let tail: CGFloat = 12
        let right = rect.maxX - tail
        let radius = min(40, rect.height / 2, (rect.width - tail) / 2)
        let middle = rect.midY
        let shoulder = min(12, rect.height * 0.16)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + radius, y: rect.minY))
        path.addLine(to: CGPoint(x: right - radius, y: rect.minY))
        path.addCurve(to: CGPoint(x: right - 1, y: middle - shoulder),
                      control1: CGPoint(x: right - radius * 0.35, y: rect.minY),
                      control2: CGPoint(x: right - 3, y: middle - shoulder * 1.6))
        path.addCurve(to: CGPoint(x: rect.maxX - 2, y: middle - 1),
                      control1: CGPoint(x: right + 1, y: middle - shoulder * 0.5),
                      control2: CGPoint(x: right + 7, y: middle - 4))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - 3, y: middle + 3),
                          control: CGPoint(x: rect.maxX + 1, y: middle + 1))
        path.addCurve(to: CGPoint(x: right - 1, y: middle + shoulder),
                      control1: CGPoint(x: right + 5, y: middle + 5),
                      control2: CGPoint(x: right + 1, y: middle + shoulder * 0.5))
        path.addCurve(to: CGPoint(x: right - radius, y: rect.maxY),
                      control1: CGPoint(x: right - 3, y: middle + shoulder * 1.6),
                      control2: CGPoint(x: right - radius * 0.35, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + radius, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - radius),
                          control: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        path.addQuadCurve(to: CGPoint(x: rect.minX + radius, y: rect.minY),
                          control: CGPoint(x: rect.minX, y: rect.minY))
        path.closeSubpath()
        if !pointsRight {
            return path.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: rect.minX + rect.maxX, ty: 0))
        }
        return path
    }
}
