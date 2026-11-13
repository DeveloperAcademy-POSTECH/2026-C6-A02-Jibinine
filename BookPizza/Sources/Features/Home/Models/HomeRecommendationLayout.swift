import CoreGraphics

nonisolated enum HomeRecommendationLayout {
    /// 내용 폭이 아니라 앱 공통 창 크기 판정과 기기 종류를 따른다.
    static func usesCoverOnly(isPhone: Bool, isCompactWindow: Bool) -> Bool {
        isPhone || isCompactWindow
    }

    static func descriptionColumnCount(availableWidth: CGFloat, isAccessibilitySize: Bool) -> Int {
        if isAccessibilitySize { return 1 }
        return availableWidth >= 1000 ? 3 : (availableWidth >= 650 ? 2 : 1)
    }

    static func coverHeight(availableWidth: CGFloat) -> CGFloat {
        min(165, max(0, availableWidth - 32) / 3 * 1.5)
    }

    static func recommendationHeight(availableWidth: CGFloat) -> CGFloat {
        coverHeight(availableWidth: availableWidth) + 16
    }

    static func stageHeight(containerWidth: CGFloat, coversOnly: Bool, isSelected: Bool, availableHeight: CGFloat = 740) -> CGFloat {
        // 작은 화면에서는 선택·해제 때도 같은 높이를 유지해 캐릭터 영역이 밀리지 않는다.
        if coversOnly { return min(560, max(340, availableHeight * 0.52)) }
        if !isSelected { return min(400, max(240, containerWidth * 0.33)) }
        return max(210, min(280, containerWidth * 0.22))
    }
}
