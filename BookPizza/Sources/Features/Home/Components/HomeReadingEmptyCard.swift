//
//  HomeReadingEmptyCard.swift
//  BookPizza
//
//  Created by JISEOK SONG on 11/2/26.
//

import SwiftUI

/// 완독한 방만 남았을 때, 피자 목록 위에 표시하는 진행 중인 방 안내 카드.
struct HomeReadingEmptyCard: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    let availableWidth: CGFloat
    let onCreateRoom: () -> Void
    let onJoinWithCode: () -> Void

    var body: some View {
        HomeSectionCard(
            title: String(localized: "진행 중인 교환독서"),
            accessibilityTitle: voiceOver("home.section.reading", "진행 중인 교환독서"),
            iconName: "book",
            cornerRadius: 32
        ) {
            VStack(spacing: 20) {
                VStack(spacing: 12) {
                    Image("firepot")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 114, height: 100)
                        .accessibilityHidden(true)

                    Text("진행 중인 교환독서가 없어요.")
                        .font(Font.Pretendard.caption)
                        .foregroundStyle(Color.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(voiceOver("home.reading.empty", "진행 중인 교환독서가 없어요."))
                }
                .frame(maxWidth: .infinity)
                .frame(minHeight: 220)

                // 카드 안에 두 버튼이 들어갈 공간이 있을 때만 가로로 나란히 배치한다.
                let layout = availableWidth - 40 >= 400
                    ? AnyLayout(HStackLayout(spacing: 12))
                    : AnyLayout(VStackLayout(spacing: 12))

                layout {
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
