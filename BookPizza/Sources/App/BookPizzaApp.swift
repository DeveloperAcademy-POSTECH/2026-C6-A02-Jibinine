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
        DiscussionPushService.shared.configure()
        // UT 행동 분석 (Release 빌드에서만 수집)
        AnalyticsTracker.start()
        
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        DiscussionPushService.shared.didRegisterAPNsToken(deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        DiscussionPushService.shared.didFailToRegisterAPNs()
    }
}

@main
struct BookPizzaApp: App {
    // register app delegate for Firebase setup
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    
    /// 로그인 상태 (Firebase 없이 작업하려면 .firestore를 .mock으로 변경)
    @State private var session = SessionStore(services: .firestore)
    @Environment(\.scenePhase) private var scenePhase
    
    init() {
        Font.Pretendard.registerFonts()
    }
    
    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
                .environment(\.services, session.services)
                .task(id: session.currentUser) {
                    DiscussionPushService.shared.updateUser(session.currentUser)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        DiscussionPushService.shared.updateUser(session.currentUser)
                    }
                }
        }
    }
}
