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
    let availableWidth: CGFloat
    let onCreateRoom: () -> Void
    let onJoinWithCode: () -> Void

    /// 소개 카드 안쪽 폭 (카드 좌우 여백 20씩)
    private var introductionContentWidth: CGFloat {
        max(0, availableWidth - 40)
    }

    // 알림은 탭 바 줄의 알림 버튼으로 옮겨서, 소개 카드와 진행 중 카드만 위아래로 둔다
    var body: some View {
        VStack(spacing: 32) {
            introductionCard
            readingEmptyCard
        }
    }

    private var introductionCard: some View {
        HomeSectionCard(
            title: String(localized: "함께 구운 피자"),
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
                .frame(minHeight: 202)

                let buttonLayout = introductionContentWidth >= 400
                    ? AnyLayout(HStackLayout(spacing: 12))
                    : AnyLayout(VStackLayout(spacing: 12))

                buttonLayout {
                    Button(action: onCreateRoom) {
                        buttonLabel(String(localized: "새 방 만들기"), iconName: "book")
                    }
                    .buttonStyle(.primary(cornerRadius: 12))
                    .accessibilityLabel(voiceOver("room.list.add.create", "새 방 만들기"))

                    Button(action: onJoinWithCode) {
                        buttonLabel(String(localized: "초대코드로 참여하기"), iconName: "invite")
                    }
                    .buttonStyle(.secondary(cornerRadius: 12))
                    .accessibilityLabel(voiceOver("room.list.add.join", "초대코드로 참여하기"))
                }
            }
        }
    }

    private var readingEmptyCard: some View {
        HomeSectionCard(
            title: String(localized: "진행 중인 교환독서"),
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
            .frame(height: 220)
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
