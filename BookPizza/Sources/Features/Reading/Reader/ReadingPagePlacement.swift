import CoreGraphics

/// 페이지 비율은 유지하고, 가로 모드에서만 두 종이를 책등 쪽으로 붙인다.
nonisolated enum ReadingPagePlacement {
    case centered, leading, trailing

    func frame(pageSize: CGSize, in bounds: CGRect) -> CGRect {
        guard pageSize.width > 0, pageSize.height > 0,
              bounds.width > 0, bounds.height > 0 else { return .zero }
        let scale = min(bounds.width / pageSize.width, bounds.height / pageSize.height)
        let size = CGSize(width: pageSize.width * scale, height: pageSize.height * scale)
        let x: CGFloat
        switch self {
        case .centered: x = bounds.midX - size.width / 2
        case .leading: x = bounds.minX
        case .trailing: x = bounds.maxX - size.width
        }
        return CGRect(x: x, y: bounds.midY - size.height / 2, width: size.width, height: size.height)
    }
}

@MainActor
protocol ReadingPagePositioning: AnyObject {
    var pagePlacement: ReadingPagePlacement { get set }
}

/// 로딩 중에는 종이에 붙은 장식도 본문과 함께 숨긴다.
@MainActor
protocol ReadingPageReadiness: AnyObject {
    var isPageReady: Bool { get }
    var onPageReadinessChanged: ((Bool) -> Void)? { get set }
}
