//
//  BookPizzaApp.swift
//  BookPizza
//
//  Created by kosoobin on 9/28/26.
//

import SwiftUI
import FirebaseCore

class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {
        FirebaseApp.configure()
        // UT 행동 분석 (Release 빌드에서만 수집)
        AnalyticsTracker.start()
        
        return true
    }
}

@main
struct BookPizzaApp: App {
    // register app delegate for Firebase setup
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    
    /// 로그인 상태 (Firebase 없이 작업하려면 .firestore를 .mock으로 변경)
    @State private var session = SessionStore(services: .firestore)
    
    init() {
        Font.Pretendard.registerFonts()
    }
    
    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
                .environment(\.services, session.services)
        }
    }
}
