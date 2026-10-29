//
//  ReadingPenSettings.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/28/26.
//

import CoreFoundation
import Foundation

/// 방·계정과 관계없이 이 기기에서 사용하는 펜 굵기. 필기 데이터는 기존 메모 저장 경로를 사용한다.
nonisolated struct ReadingPenSettings {
    // TODO: Apple Pencil 실기기 확인 후 기본 굵기와 조절 범위를 확정한다.
    static let defaultWidth = 1.0
    static let widthRange = 0.5...4.0

    private static let widthKey = "readingPenWidth"
    private let defaults: UserDefaults?

    /// defaults가 nil인 프리뷰는 실제 기기 설정을 읽거나 변경하지 않는다.
    init(defaults: UserDefaults? = .standard) {
        self.defaults = defaults
    }

    func loadWidth() -> Double {
        // UserDefaults의 Bool도 NSNumber로 읽히므로 굵기 값에서는 제외한다.
        guard let stored = defaults?.object(forKey: Self.widthKey) as? NSNumber,
              CFGetTypeID(stored) != CFBooleanGetTypeID(),
              let width = Self.validatedWidth(stored.doubleValue) else { return Self.defaultWidth }
        return width
    }

    func saveWidth(_ width: Double) {
        guard let width = Self.validatedWidth(width) else { return }
        defaults?.set(width, forKey: Self.widthKey)
    }

    /// 저장된 범위 밖 값은 현재 범위로 맞추고, 계산할 수 없는 값은 적용하지 않는다.
    static func validatedWidth(_ width: Double) -> Double? {
        guard width.isFinite else { return nil }
        return min(max(width, widthRange.lowerBound), widthRange.upperBound)
    }
}
