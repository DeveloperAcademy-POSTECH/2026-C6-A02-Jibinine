//
//  BookDetailCoverContainer.swift
//  BookPizza
//

import SwiftUI

/// 전체 화면(fullScreenCover)으로 띄우는 책 상세를 책장 오버레이와 같은 방식으로 보여준다.
/// - 배경 Scrim은 바로 덮고, 시트만 아래에서 올라오고 내려간다.
/// - 커버 자체의 애니메이션은 끄고 띄워야 한다 (`withoutAnimation { selection = ... }`).
/// - 닫을 때는 content에 전달한 dismissSheet를 호출한다. 시트가 내려간 뒤 onDismissed로 커버를 애니메이션 없이 닫는다.
struct BookDetailCoverContainer<Content: View>: View {
    let onDismissed: () -> Void
    @ViewBuilder let content: (_ dismissSheet: @escaping () -> Void) -> Content

    @State private var isSheetVisible = false
    @State private var isDismissing = false

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                Color.overlayScrim
                    .ignoresSafeArea()
                    .contentShape(.rect)
                    .onTapGesture(perform: dismissSheet)
                    .accessibilityHidden(true)

                content(dismissSheet)
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .offset(y: isSheetVisible ? 0 : geometry.size.height)
            }
        }
        // 책장 오버레이처럼 시트가 화면 아래 끝까지 닿게 한다
        .ignoresSafeArea(.container, edges: .bottom)
        .presentationBackground(.clear)
        .onAppear {
            withAnimation(.easeOut(duration: Layout.animationDuration)) {
                isSheetVisible = true
            }
        }
    }

    /// 시트를 내린 뒤 커버를 닫는다. 연속 호출은 무시한다.
    private func dismissSheet() {
        guard !isDismissing else { return }
        isDismissing = true

        withAnimation(.easeIn(duration: Layout.animationDuration)) {
            isSheetVisible = false
        } completion: {
            withoutAnimation(onDismissed)
        }
    }

    private enum Layout {
        static var animationDuration: Double { 0.35 }
    }
}

/// 상태 변경에 따른 화면 전환 애니메이션 없이 실행한다 (전체 화면 커버를 애니메이션 없이 열고 닫을 때 사용).
@MainActor
func withoutAnimation(_ body: () -> Void) {
    var transaction = Transaction()
    transaction.disablesAnimations = true
    withTransaction(transaction, body)
}
