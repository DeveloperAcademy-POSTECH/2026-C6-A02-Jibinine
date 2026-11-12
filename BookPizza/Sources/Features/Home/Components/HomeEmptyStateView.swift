//
//  HomeEmptyStateView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/19/26.
//

import SwiftUI

/// 진행 중인 방과 완독한 방이 없는 홈의 기본 구성.
struct HomeEmptyStateView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.isDuoDevice) private var isDuoDevice
    @Environment(\.isDuoFolded) private var isDuoFolded
    let availableWidth: CGFloat
    let notifications: [HomeNotificationDisplayData]
    @Binding var isNotificationMenuPresented: Bool
    let onMarkAllAsRead: () -> Void
    let onClearAll: () -> Void
    var onOpenNotification: (HomeNotificationDisplayData) -> Void = { _ in }
    let onCreateRoom: () -> Void
    let onJoinWithCode: () -> Void

    // 방향이 같아도 창 너비는 달라질 수 있으므로 실제 사용할 수 있는 폭으로 배치를 정한다.
    private var showsSideNotifications: Bool { !isDuoDevice && availableWidth >= 1_000 }

    private var showsBottomColumns: Bool {
        availableWidth >= 650 || (isDuoDevice && !isDuoFolded && availableWidth >= 500)
    }

    private var introductionContentWidth: CGFloat {
        max(0, availableWidth - (showsSideNotifications ? 332 : 0) - 40)
    }

    var body: some View {
        if AppLayout.isPhone && !isDuoDevice {
            VStack(spacing: 32) {
                introductionCard
                readingEmptyCard
                HomeNotificationsView(
                    notifications: notifications,
                    contentHeight: 220,
                    isMenuPresented: $isNotificationMenuPresented,
                    onMarkAllAsRead: onMarkAllAsRead,
                    onClearAll: onClearAll,
                    onOpenNotification: onOpenNotification
                )
            }
        } else if showsSideNotifications {
            HStack(alignment: .top, spacing: 32) {
                VStack(spacing: 32) {
                    introductionCard
                    readingEmptyCard
                }
                .frame(maxWidth: .infinity)

                HomeNotificationsView(
                    notifications: notifications,
                    contentHeight: 544,
                    isMenuPresented: $isNotificationMenuPresented,
                    onMarkAllAsRead: onMarkAllAsRead,
                    onClearAll: onClearAll,
                    onOpenNotification: onOpenNotification
                )
                    .frame(maxWidth: 300)
            }
        } else {
            VStack(spacing: 32) {
                introductionCard

                let layout = showsBottomColumns
                    ? AnyLayout(HStackLayout(alignment: .top, spacing: 32))
                    : AnyLayout(VStackLayout(alignment: .leading, spacing: 32))

                layout {
                    readingEmptyCard
                    HomeNotificationsView(
                        notifications: notifications,
                        contentHeight: 220,
                        isMenuPresented: $isNotificationMenuPresented,
                        onMarkAllAsRead: onMarkAllAsRead,
                        onClearAll: onClearAll,
                        onOpenNotification: onOpenNotification
                    )
                }
            }
        }
    }

    private var introductionCard: some View {
        HomeSectionCard(
            title: "함께 구운 피자",
            accessibilityTitle: voiceOver("home.section.pizzas", "함께 구운 피자"),
            iconName: "pizza",
            cornerRadius: 32
        ) {
            VStack(spacing: 16) {
                let introductionLayout = introductionContentWidth >= 450
                    ? AnyLayout(HStackLayout(spacing: 24))
                    : AnyLayout(VStackLayout(spacing: 24))

                introductionLayout {
                    Image("home-pizza-chef")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 110, height: 107)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 20) {
                        Text("함께 읽으면 피자 한 판 완성!")
                            .font(Font.Pretendard.headline)
                            .foregroundStyle(Color.textPrimary)
                            .accessibilityLabel(voiceOver("home.introduction.title", "함께 읽으면 피자 한 판 완성!"))

                        Text("교환독서에 참여해 각자의 생각을 토핑으로 쌓아보세요.\n모두가 책을 끝까지 읽으면, 함께 만든 피자가 여기에 남아요.")
                            .font(Font.Pretendard.body)
                            .foregroundStyle(Color.textSecondary)
                            .lineSpacing(1)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityLabel(voiceOver(
                                "home.introduction.message",
                                "교환독서에 참여해 각자의 생각을 토핑으로 쌓아보세요.\n모두가 책을 끝까지 읽으면, 함께 만든 피자가 여기에 남아요."
                            ))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity)
                .frame(minHeight: showsSideNotifications ? 207 : 202)

                let buttonLayout = introductionContentWidth >= 400
                    ? AnyLayout(HStackLayout(spacing: 12))
                    : AnyLayout(VStackLayout(spacing: 12))

                buttonLayout {
                    Button(action: onCreateRoom) {
                        buttonLabel("새 방 만들기", iconName: "book")
                    }
                    .buttonStyle(.primary(cornerRadius: 12))
                    .accessibilityLabel(voiceOver("room.list.add.create", "새 방 만들기"))

                    Button(action: onJoinWithCode) {
                        buttonLabel("초대코드로 참여하기", iconName: "invite")
                    }
                    .buttonStyle(.secondary(cornerRadius: 12))
                    .accessibilityLabel(voiceOver("room.list.add.join", "초대코드로 참여하기"))
                }
            }
        }
    }

    private var readingEmptyCard: some View {
        HomeSectionCard(
            title: "진행 중인 교환독서",
            accessibilityTitle: voiceOver("home.section.reading", "진행 중인 교환독서"),
            iconName: "book"
        ) {
            VStack(spacing: 20) {
                Image("firepot")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 99, height: 87)
                    .accessibilityHidden(true)

                Text("진행 중인 교환독서가 없어요.")
                    .font(Font.Pretendard.caption)
                    .foregroundStyle(Color.textSecondary)
                    .accessibilityLabel(voiceOver("home.reading.empty", "진행 중인 교환독서가 없어요."))
            }
            .frame(maxWidth: .infinity)
            .frame(height: showsSideNotifications ? 157 : 220)
        }
    }

    private func buttonLabel(_ title: String, iconName: String) -> some View {
        HStack(spacing: 10) {
            Image(iconName)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
            Text(title)
                .lineLimit(1)
        }
    }
}
