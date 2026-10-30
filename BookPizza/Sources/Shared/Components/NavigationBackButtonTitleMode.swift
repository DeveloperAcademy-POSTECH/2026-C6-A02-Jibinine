//
//  NavigationBackButtonTitleMode.swift
//  BookPizza
//

import SwiftUI
import UIKit

/// NavigationStack의 시스템 뒤로가기 버튼에서 이전 화면 제목을 숨긴다.
/// 버튼을 커스텀하지 않아 시스템 아이콘·스와이프 pop·iOS 26 Glass 표현은 그대로 유지한다.
private struct NavigationBackButtonTitleMode: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> ObserverViewController {
        ObserverViewController()
    }

    func updateUIViewController(_ uiViewController: ObserverViewController, context: Context) {
        uiViewController.applyMinimalBackButtonDisplayMode()
    }

    final class ObserverViewController: UIViewController {
        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            applyMinimalBackButtonDisplayMode()
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            applyMinimalBackButtonDisplayMode()
        }

        func applyMinimalBackButtonDisplayMode() {
            var viewController = parent

            while let current = viewController {
                if current.navigationController != nil {
                    current.navigationItem.backButtonDisplayMode = .minimal
                    return
                }
                viewController = current.parent
            }
        }
    }
}

extension View {
    /// 현재 화면에서 다음 화면으로 push했을 때 뒤로가기를 아이콘만 표시한다.
    func minimalNavigationBackButtonTitle() -> some View {
        background {
            NavigationBackButtonTitleMode()
                .frame(width: 0, height: 0)
        }
    }
}
