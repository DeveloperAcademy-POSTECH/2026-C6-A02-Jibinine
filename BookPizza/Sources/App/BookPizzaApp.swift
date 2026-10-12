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

    return true
  }
}

@main
struct BookPizzaApp: App {
    // register app delegate for Firebase setup
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate

    init() {
        Font.Pretendard.registerFonts()
    }
    
    var body: some Scene {
        WindowGroup {
            MainTabView()
                // Firebase 없이 작업하려면 .mock으로 변경
                .environment(\.services, .firestore)
        }
    }
}
