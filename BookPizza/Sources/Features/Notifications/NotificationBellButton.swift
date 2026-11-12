//
//  NotificationBellButton.swift
//  BookPizza
//
//  Created by kosoobin on 11/13/26.
//

import SwiftUI

/// 탭 상단 우측의 알림 버튼
/// - 안 읽은 알림이 있으면 아이콘 오른쪽 위에 점을 찍는다
/// - 누르면 알림 목록: iPad는 버튼 아래 팝오버, iPhone은 아래에서 올라오는 시트
///   (.popover는 화면이 좁으면 스스로 시트로 바뀐다. 시트일 때 쓸 높이는 presentationDetents로 정한다)
/// - 알림함은 로그인했을 때만 있다 (MainTabView가 환경값으로 내려줌) → 게스트면 버튼을 그리지 않는다
/// - 알림을 누르면 목록을 먼저 닫고 나서 @Environment(\.openNotification)으로 이동한다
///   (목록이 떠 있는 채로 화면을 바꾸면 팝오버·시트가 이동한 화면 위에 남거나 전환이 꼬일 수 있다)
struct NotificationBellButton: View {
    @Environment(NotificationInbox.self) private var inbox: NotificationInbox?
    @Environment(\.openNotification) private var openNotification
    @Environment(\.voiceOverLocalization) private var voiceOver
    @State private var isPresented = false
    /// 목록에서 고른 알림의 갈 곳 (목록이 닫힌 뒤 이동)
    @State private var pendingDestination: HomeNotificationDestination?

    var body: some View {
        if let inbox {
            Button {
                isPresented = true
            } label: {
                Image("alarm")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(Color.iconPrimary)
                    .frame(width: 24, height: 24)
                    .overlay(alignment: .topTrailing) {
                        if inbox.unreadCount > 0 {
                            Circle()
                                .fill(Color.iconAccent)
                                .frame(width: 8, height: 8)
                                .offset(x: 2, y: -2)
                        }
                    }
                    .frame(width: 44, height: 44) // 누르기 쉬운 최소 크기
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(voiceOver("notifications.button", "알림"))
            .accessibilityValue(inbox.unreadCount > 0
                ? voiceOver("notifications.button.unread", "읽지 않은 알림 \(inbox.unreadCount)개")
                : voiceOver("notifications.button.none", "새 알림 없음"))
            .popover(isPresented: $isPresented, arrowEdge: .top) {
                NotificationListView(inbox: inbox) { destination in
                    pendingDestination = destination
                    isPresented = false
                }
                // iPad 팝오버 크기
                .frame(idealWidth: 420, idealHeight: 560)
                // iPhone 시트 높이 (팝오버일 때는 무시된다)
                .presentationDetents([.medium, .large])
            }
            // 목록을 닫은 다음에 이동한다 (isPresented가 false로 바뀌는 시점)
            .onChange(of: isPresented) { _, isPresented in
                guard !isPresented, let destination = pendingDestination else { return }
                pendingDestination = nil
                openNotification(destination)
            }
        }
    }
}
