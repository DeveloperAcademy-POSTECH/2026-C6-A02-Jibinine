import CoreText
import SwiftUI

extension Font {
    /// Figma에 정의된 Pretendard 텍스트 스타일입니다.
    ///
    /// SwiftUI 뷰에서 다음처럼 사용합니다:
    ///     Text("교환독서")
    ///         .font(Font.Pretendard.display)
    ///
    /// 다른 스타일도 `.title`, `.body`, `.caption2`처럼 선택할 수 있습니다.
    /// 폰트 파일은 앱 시작 시 BookPizzaApp에서 자동으로 등록합니다.
    /// Figma의 Body 줄 높이 20pt는 Font에 포함되지 않으므로 뷰에서 별도로 설정해야 합니다.
    enum Pretendard {
        static let display = Font.custom("Pretendard-Bold", size: 28)
        static let title = Font.custom("Pretendard-Bold", size: 22)
        static let title2 = Font.custom("Pretendard-Bold", size: 18)
        static let headline = Font.custom("Pretendard-SemiBold", size: 16)
        static let body = Font.custom("Pretendard-Regular", size: 16)
        static let bodySmall = Font.custom("Pretendard-Regular", size: 14)
        static let caption = Font.custom("Pretendard-Regular", size: 14)
        static let label = Font.custom("Pretendard-SemiBold", size: 13)
        static let bookTitle = Font.custom("Pretendard-SemiBold", size: 12)
        static let caption2 = Font.custom("Pretendard-Regular", size: 12)
        static let caption3 = Font.custom("Pretendard-Regular", size: 11)

        static func registerFonts() {
            for name in ["Pretendard-Bold", "Pretendard-SemiBold", "Pretendard-Regular"] {
                guard let url = Bundle.main.url(forResource: name, withExtension: "otf") else {
                    assertionFailure("Missing bundled font: \(name).otf")
                    continue
                }

                var error: Unmanaged<CFError>?
                let registered = CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error)
                assert(registered, "Failed to register \(name): \(String(describing: error?.takeRetainedValue()))")
            }
        }
    }
}
