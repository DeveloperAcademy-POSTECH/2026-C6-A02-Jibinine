//
//  NotificationListView.swift
//  BookPizza
//
//  Created by kosoobin on 11/13/26.
//

import SwiftUI

/// 알림 목록 (알림 버튼을 누르면 iPad 팝오버 / iPhone 시트로 뜬다)
/// - 기능은 예전 홈 알림 섹션과 같다: 알림을 누르면 그 방·대화로 이동, 모두 읽기, 모두 지우기
/// - 알림을 열면 갈 곳만 onOpen으로 넘긴다 (실제 이동은 목록이 닫힌 뒤 NotificationBellButton이 한다)
struct NotificationListView: View {
    /// 앱 단위 알림함 (@Observable이라 목록·읽음 상태가 바뀌면 화면이 따라 바뀐다)
    let inbox: NotificationInbox
    let onOpen: (HomeNotificationDestination) -> Void

    @Environment(\.voiceOverLocalization) private var voiceOver
    @State private var isConfirmingClear = false
    @State private var errorMessage: String?
    /// 알림을 여는 중 (서버 확인 중에 다른 알림을 또 누르지 않게)
    @State private var isOpening = false

    private var notifications: [HomeNotificationDisplayData] { inbox.visibleNotifications }

    var body: some View {
        NavigationStack {
            Group {
                if notifications.isEmpty {
                    emptyView
                } else {
                    notificationList
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.surfaceCanvas)
            .voiceOverNavigationTitle(String(localized: "알림"), accessibilityTitle: voiceOver("home.section.notifications", "알림"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    menu
                }
            }
        }
        .alert(voiceOver("alert.clearNotifications.title", "알림을 모두 지울까요?"), isPresented: $isConfirmingClear) {
            Button(voiceOver("alert.cancel", "취소"), role: .cancel) {}
            Button(voiceOver("alert.clearNotifications.clear", "지우기"), role: .destructive) {
                inbox.hideAll()
            }
        } message: {
            Text(voiceOver("alert.clearNotifications.message", "이 기기의 알림 목록에서 모두 지워요. 새로 도착하는 알림은 계속 표시돼요."))
        }
        .alert(
            voiceOver("alert.notice", "안내"),
            isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )
        ) {
            Button(voiceOver("alert.ok", "확인"), role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: - 목록

    private var emptyView: some View {
        Text("새 알림이 없어요.")
            .font(Font.Pretendard.caption)
            .foregroundStyle(Color.textSecondary)
            .accessibilityLabel(voiceOver("home.notifications.empty", "새 알림이 없어요."))
    }

    private var notificationList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(notifications) { notification in
                    Button { open(notification) } label: {
                        NotificationRow(data: notification)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isOpening)
                    .accessibilityLabel(notification.accessibilityLabel(using: voiceOver))
                    .accessibilityValue(notification.isRead
                        ? voiceOver("home.notification.read", "읽음 상태: 읽음")
                        : voiceOver("home.notification.unread", "읽음 상태: 읽지 않음"))
                    .accessibilityHint(notification.kind == .roomJoined
                        ? voiceOver("room.detail.hint", "방 상세 보기")
                        : voiceOver("home.notification.discussionHint", "대화의 장 보기"))
                    .padding(.vertical, 16)

                    if notification.id != notifications.last?.id {
                        Divider()
                            .overlay(Color.borderList)
                    }
                }
            }
            .padding(.horizontal, 20)
        }
    }

    // MARK: - 메뉴 (모두 읽기 / 모두 지우기)

    private var menu: some View {
        Menu {
            Button(voiceOver("home.notifications.markAllRead", "모두 읽기"), action: markAllAsRead)
                .disabled(inbox.unreadCount == 0)
            Button(voiceOver("home.notifications.clearAll", "모두 지우기"), role: .destructive) {
                isConfirmingClear = true
            }
        } label: {
            Image("more")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .foregroundStyle(Color.iconPrimary)
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
        }
        .disabled(notifications.isEmpty)
        .accessibilityLabel(voiceOver("home.notifications.menu", "알림 메뉴"))
    }

    // MARK: - 동작

    /// 갈 곳을 서버에서 확인하고 읽음 처리한 뒤 넘긴다 (방에서 나갔거나 삭제된 대화면 안내)
    private func open(_ notification: HomeNotificationDisplayData) {
        guard !isOpening else { return }
        isOpening = true
        Task {
            defer { isOpening = false }
            do {
                let destination = try await inbox.open(notification)
                onOpen(destination)
            } catch {
                errorMessage = openErrorMessage(for: error)
            }
        }
    }

    private func markAllAsRead() {
        Task {
            do { try await inbox.markAllAsRead() }
            catch {
                errorMessage = voiceOver("notifications.error.markReadFailed", "알림을 읽음 처리하지 못했어요. 잠시 후 다시 시도해 주세요.")
            }
        }
    }

    /// 알림을 열지 못한 이유 (VoiceOver 영어 설정이면 영어로 읽히도록 VoiceOver 문구로 만든다)
    private func openErrorMessage(for error: Error) -> String {
        switch error as? HomeNotificationError {
        case .unavailable:
            voiceOver("notifications.error.unavailable", "삭제된 대화이거나 더 이상 참여 중인 방이 아니에요.")
        case .roomUnavailable:
            voiceOver("notifications.error.roomUnavailable", "삭제된 방이거나 더 이상 참여 중인 방이 아니에요.")
        case nil:
            voiceOver("notifications.error.openFailed", "알림을 열지 못했어요. 잠시 후 다시 시도해 주세요.")
        }
    }
}
