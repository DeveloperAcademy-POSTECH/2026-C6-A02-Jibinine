//
//  AnalyticsTracker.swift
//  BookPizza
//
//  Created by kosoobin on 10/24/26.
//

import Clarity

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
