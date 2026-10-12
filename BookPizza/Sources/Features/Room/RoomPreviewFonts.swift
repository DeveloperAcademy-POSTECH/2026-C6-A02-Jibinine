//
//  RoomPreviewFonts.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/12/26.
//

#if DEBUG
import CoreText
import Foundation

/// 앱 시작 경로를 거치지 않는 Preview에서도 공통 폰트를 중복 없이 등록한다.
enum RoomPreviewFonts {
    static func registerIfNeeded() {
        for name in ["Pretendard-Bold", "Pretendard-SemiBold", "Pretendard-Regular"] {
            let font = CTFontCreateWithName(name as CFString, 16, nil)
            guard CTFontCopyPostScriptName(font) as String != name else { continue }

            guard let url = Bundle.main.url(forResource: name, withExtension: "otf") else {
                assertionFailure("Missing preview font: \(name).otf")
                continue
            }

            let registered = CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            assert(registered, "Failed to register preview font: \(name)")
        }
    }
}
#endif
