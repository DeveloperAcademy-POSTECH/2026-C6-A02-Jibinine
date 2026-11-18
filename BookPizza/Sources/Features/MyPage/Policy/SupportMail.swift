//
//  SupportMail.swift
//  BookPizza
//
//  Created by kosoobin on 10/23/26.
//

import UIKit

/// 마이페이지 "문의하기": 팀 이메일로 보낼 메일 초안 (mailto 링크)
/// - 메일 앱이 열리면서 받는 사람, 제목, 본문(앱 버전·기기 정보)이 미리 채워짐
@MainActor
enum SupportMail {
    static let subject = String(localized: "[\(PolicyInfo.appName)] 문의")

    /// mailto:팀이메일?subject=...&body=... 형태의 URL
    static func makeURL() -> URL? {
        var components = URLComponents() // URL을 부품별로 조립
        components.scheme = "mailto" // 메일을 쓰라는 링크는 mailto:로 시작함. 이런걸 URL 스킴이라고 부름
        components.path = PolicyInfo.contactEmail
        components.queryItems = [
            URLQueryItem(name: "subject", value: subject),
            URLQueryItem(name: "body", value: body)
        ]
        return components.url
    }
    // 문자열을 직접 이어 붙이지 않는 이유: 한글이나 공백, 줄바꿈 등 깨질 수가 있어서 (퍼센트 인코딩으로 또 바꿔줘야 됨) URLComponents는 자동으로 인코딩 해준다 개꿀

    /// 메일 앱을 열 수 없을 때(메일 계정 미설정, 시뮬레이터 등) 주소만 복사
    static func copyAddress() {
        // UIPasteboard: iOS의 클립보드
        UIPasteboard.general.string = PolicyInfo.contactEmail
    }

    /// 본문: 문의 작성 칸 + 문제 확인에 필요한 앱/기기 정보
    private static var body: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "-"
        let build = info?["CFBundleVersion"] as? String ?? "-"
        let device = UIDevice.current

        return String(localized: """
        문의 내용을 아래에 적어 주세요.



        --------------------
        앱 버전: \(version) (\(build))
        OS: \(device.systemName) \(device.systemVersion)
        기기: \(device.model)
        """)
    }
}
