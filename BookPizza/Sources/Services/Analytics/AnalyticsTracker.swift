//
//  AnalyticsTracker.swift
//  BookPizza
//
//  Created by kosoobin on 10/24/26.
//

import Clarity
import SwiftUI
import UIKit

/// UT 행동 분석(Microsoft Clarity) 연결을 한 곳에서 관리
/// - 화면 파일에서는 `import Clarity`를 직접 하지 않고 이 타입만 사용 (Firebase를 Service에 모은 것과 같은 원칙)
/// - Clarity API는 메인 스레드에서 불러야 해서, 프로젝트 기본값(MainActor) 그대로 둠
enum AnalyticsTracker {
    /// Clarity RETO 프로젝트 ID (Clarity → Settings → Overview)
    private static let clarityProjectID = "z2n0g7t00v"

    /// Debug 빌드(Xcode에서 바로 실행)는 수집하지 않음 → 개발 중 기록이 UT 데이터에 섞이지 않게
    /// TestFlight · App Store 빌드는 Release라서 수집됨
    static var isEnabled: Bool {
        #if DEBUG
        false
        #else
        true
        #endif
    }

    /// 앱 시작 시 한 번 호출 (AppDelegate의 didFinishLaunching, FirebaseApp.configure() 다음)
    /// - 호출하는 순간부터 화면 기록이 시작되므로, UT 참가자에게는 기록 안내 · 동의를 먼저 받는다
    static func start() {
        guard isEnabled else { return }
        let config = ClarityConfig(projectId: clarityProjectID)
        _ = ClaritySDK.initialize(config: config)
    }
}

// MARK: - 가리기 (녹화에서 내용을 회색 placeholder로 바꿈)

extension AnalyticsTracker {
    /// UIKit 뷰 가리기 (책 위 텍스트 · 사진 메모처럼 UIKit으로 만든 화면)
    /// - 뷰를 만들 때(init) 한 번 호출
    static func mask(_ view: UIView) {
        ClaritySDK.maskView(view)
    }
}

extension View {
    /// SwiftUI 뷰 가리기 (이메일 · 비밀번호 입력, 사용자가 쓴 글)
    /// - SwiftUI 입력창은 자동으로 가려지지 않아서 입력창 · 글마다 직접 붙여야 함
    func analyticsMask() -> some View {
        clarityMask()
    }
}
