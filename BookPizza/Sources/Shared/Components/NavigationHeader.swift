//
//  NavigationHeader.swift
//  BookPizza
//

import SwiftUI
import UIKit

/// 밀어 넣은 화면의 상단 줄 (왼쪽 뒤로가기 + 오른쪽 버튼)
/// - 시스템 내비게이션 바는 좌우 여백을 바꿀 수 없어서(iOS 26부터 바 여백 설정을 무시함) 바를 숨기고 직접 그린다
/// - 좌우 여백: 본문 여백과 같다 (iPhone·좁은 iPad 창 20, 넓은 iPad 창 32) → 알림 버튼과 같은 세로선
/// - 세로 위치: iPhone은 시스템 내비게이션 바 버튼 자리(안전 영역 바로 아래), iPad는 상태 막대 아래 12를 띄운 44 높이 줄
/// - 뒤로가기: 스택에 밀어 넣은 화면이거나 onBack이 있을 때만 보인다
/// - 닫기: close가 있으면 뒤로가기 대신 왼쪽에 닫기(x) 버튼 (방 만들기처럼 흐름 전체를 닫는 화면)
/// - 스와이프 뒤로가기는 NavigationSwipeBackSupport가 유지한다 (닫기 화면은 기존처럼 스와이프로 돌아가지 않음)
private struct NavigationHeaderModifier<Trailing: View>: ViewModifier {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isPresented) private var isPresented
    @Environment(\.voiceOverLocalization) private var voiceOver

    let onBack: (() -> Void)?
    var close: NavigationHeaderClose?
    /// 뒤로가기가 단순 뒤로가기가 아닐 때(로그아웃 등) 읽어 줄 문구
    var backAccessibilityLabel: String?
    var backAccessibilityHint: String?
    let trailing: Trailing

    private var showsBackButton: Bool { onBack != nil || isPresented }

    func body(content: Content) -> some View {
        AppLayoutReader { layout in
            content
                .toolbar(.hidden, for: .navigationBar)
                .navigationHeaderBar {
                    HStack(spacing: 12) {
                        if let close {
                            Button(action: close.action) {
                                Image("x")
                                    .renderingMode(.template)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: TabHeaderMetrics.iconSize, height: TabHeaderMetrics.iconSize)
                                    .foregroundStyle(Color.iconPrimary)
                                    .navigationHeaderCircle()
                            }
                            .buttonStyle(.plain)
                            .disabled(close.isDisabled)
                            .accessibilityLabel(close.accessibilityLabel)
                        } else if showsBackButton {
                            Button {
                                if let onBack { onBack() } else { dismiss() }
                            } label: {
                                Image(systemName: "chevron.backward")
                                    .font(.system(size: 20, weight: .medium))
                                    .foregroundStyle(Color.iconPrimary)
                                    .navigationHeaderCircle()
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(backAccessibilityLabel ?? voiceOver("reading.toolbar.back", "뒤로"))
                            .accessibilityHint(backAccessibilityHint ?? "")
                        }
                        Spacer(minLength: 0)
                        trailing
                    }
                    .frame(height: TabHeaderMetrics.touchSize)
                    .padding(.horizontal, layout.horizontalPadding)
                    // 상태 막대(시간·배터리)와 버튼 사이 간격
                    .padding(.top, NavigationHeaderMetrics.topSpacing)
                    // 시스템 바는 버튼 줄 아래에 여백이 더 있어서(iOS 26부터 바 높이 54), 본문 시작 위치를 그대로 둔다
                    .padding(.bottom, NavigationHeaderMetrics.bottomSpacing)
                }
                .background {
                    if close == nil {
                        NavigationSwipeBackSupport()
                            .frame(width: 0, height: 0)
                    }
                }
        }
    }
}

/// 상단 줄 왼쪽 닫기 버튼
struct NavigationHeaderClose {
    let accessibilityLabel: String
    var isDisabled = false
    let action: () -> Void
}

enum NavigationHeaderMetrics {
    /// 상태 막대 아래에서 버튼 줄까지
    /// - iPhone: 0 = 시스템 내비게이션 바 버튼 자리 (다이내믹 아일랜드 영역이 커서 따로 띄우지 않음)
    /// - iPad: 12 (상태 막대가 얇아서 시간·배터리와 간격을 둔다)
    static var topSpacing: CGFloat { AppLayout.isPhone ? 0 : 12 }
    /// 버튼 줄(44) 아래 여백 = 시스템 내비게이션 바 높이 - 44
    static var bottomSpacing: CGFloat {
        if #available(iOS 26.0, *) { 10 } else { 0 }
    }
}

/// 시스템 내비게이션 바를 숨기면 스와이프 뒤로가기가 멈춰서, 뒤로 갈 화면이 있을 때 다시 켠다
/// - 상단 줄을 쓰는 화면이 나타날 때 그 화면의 UINavigationController 제스처에 붙는다
private struct NavigationSwipeBackSupport: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> ObserverViewController {
        ObserverViewController()
    }

    func updateUIViewController(_ uiViewController: ObserverViewController, context: Context) {}

    final class ObserverViewController: UIViewController {
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard let navigationController = findNavigationController() else { return }
            SwipeBackGestureDelegate.shared.attach(to: navigationController)
        }

        private func findNavigationController() -> UINavigationController? {
            var viewController = parent
            while let current = viewController {
                if let navigationController = current.navigationController { return navigationController }
                viewController = current.parent
            }
            return nil
        }
    }
}

/// 스와이프 뒤로가기 제스처의 시작 조건: 스택에 뒤로 갈 화면이 있을 때만
private final class SwipeBackGestureDelegate: NSObject, UIGestureRecognizerDelegate {
    static let shared = SwipeBackGestureDelegate()

    func attach(to navigationController: UINavigationController) {
        guard let gesture = navigationController.interactivePopGestureRecognizer,
              gesture.delegate !== self else { return }
        gesture.delegate = self
        gesture.isEnabled = true
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let navigationController = findNavigationController(from: gestureRecognizer.view) else { return false }
        return navigationController.viewControllers.count > 1
            && navigationController.transitionCoordinator == nil
    }

    private func findNavigationController(from view: UIView?) -> UINavigationController? {
        var responder: UIResponder? = view
        while let current = responder {
            if let navigationController = current as? UINavigationController { return navigationController }
            responder = current.next
        }
        return nil
    }
}

private extension View {
    /// iOS 26부터는 스크롤 가장자리 효과가 있는 safeAreaBar, 그 전에는 safeAreaInset
    @ViewBuilder
    func navigationHeaderBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        if #available(iOS 26.0, *) {
            safeAreaBar(edge: .top, spacing: 0, content: bar)
        } else {
            safeAreaInset(edge: .top, spacing: 0, content: bar)
        }
    }
}

extension View {
    /// 상단 줄에 뒤로가기 + 오른쪽 버튼을 둔다 (시스템 내비게이션 바 대신)
    /// - onBack: 뒤로가기 동작을 바꿀 때 (nil이면 dismiss)
    func navigationHeader<Trailing: View>(
        onBack: (() -> Void)? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        modifier(NavigationHeaderModifier(onBack: onBack, trailing: trailing()))
    }

    /// 상단 줄 왼쪽에 닫기(x) 버튼을 둔다 (뒤로가기 대신)
    func navigationHeader(close: NavigationHeaderClose) -> some View {
        modifier(NavigationHeaderModifier(onBack: nil, close: close, trailing: EmptyView()))
    }

    /// 상단 줄에 뒤로가기만 두고, 누르면 하는 일을 VoiceOver로 따로 알린다 (로그아웃·가입 취소처럼 단순 뒤로가기가 아닐 때)
    func navigationHeader(onBack: @escaping () -> Void, accessibilityLabel: String, accessibilityHint: String) -> some View {
        modifier(NavigationHeaderModifier(
            onBack: onBack,
            backAccessibilityLabel: accessibilityLabel,
            backAccessibilityHint: accessibilityHint,
            trailing: EmptyView()
        ))
    }

    /// 상단 줄에 뒤로가기만 둔다
    func navigationHeader(onBack: (() -> Void)? = nil) -> some View {
        navigationHeader(onBack: onBack) { EmptyView() }
    }

    /// 상단 줄 버튼 모양: 44 유리 원형 (시스템 내비게이션 바 버튼과 같은 크기)
    func navigationHeaderCircle() -> some View {
        modifier(NavigationHeaderCircle())
    }
}

/// 상단 줄 버튼의 유리 원형 배경 (iOS 26 전에는 반투명 머티리얼)
private struct NavigationHeaderCircle: ViewModifier {
    func body(content: Content) -> some View {
        let diameter = TabHeaderMetrics.touchSize
        if #available(iOS 26.0, *) {
            content
                .frame(width: diameter, height: diameter)
                .contentShape(Circle())
                .glassEffect(.regular.interactive(), in: Circle())
        } else {
            content
                .frame(width: diameter, height: diameter)
                .background(.regularMaterial, in: Circle())
                .overlay(Circle().strokeBorder(Color.white.opacity(0.6), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
                .contentShape(Circle())
        }
    }
}
