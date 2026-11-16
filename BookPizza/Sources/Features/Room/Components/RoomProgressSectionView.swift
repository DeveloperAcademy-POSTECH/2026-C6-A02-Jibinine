//
//  RoomProgressSectionView.swift
//  BookPizza
//

import SwiftUI

/// 방 상세의 진도율 카드. 전체 진도와 내 진도를 피자 옆에 제목·퍼센트로 보여 준다.
struct RoomProgressSectionView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// 제목 옆 아이콘: 글자와 같이 커지되 1.5배까지
    @CappedScaledMetric private var headerIconSize: CGFloat = 24
    let roomId: String
    let members: [RoomDetailDisplayData.Member]
    let overallProgress: Double?
    let myProgress: Double?
    let myCharacter: RoomCardCharacter?

    /// 피자 크기: iPad 60, iPhone 50 (Figma)
    private var pizzaSize: CGFloat { windowLayout.usesCompactLayout ? 50 : 60 }

    var body: some View {
        VStack(alignment: .leading, spacing: windowLayout.usesCompactLayout ? 16 : 20) {
            HStack(spacing: 6) {
                Image("circle-selected")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(Color.iconAccent)
                    .frame(width: headerIconSize, height: headerIconSize)
                    .accessibilityHidden(true)

                Text("진도율")
                    .font(Font.Pretendard.title2)
                    .tracking(-0.36)
                    .foregroundStyle(Color.textAccent)
                    // 섹션 제목: 로터의 "머리말"로 바로 이동할 수 있게 한다
                    .accessibilityLabel(voiceOver("room.detail.progress.heading", "진도율"))
                    .accessibilityAddTraits(.isHeader)
            }
            .frame(minHeight: 24)

            // 접근성 글자 크기에서는 두 진도를 나란히 두면 글자가 한 글자씩 끊겨서 위아래로 쌓는다
            let progressLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
                : AnyLayout(HStackLayout(spacing: 16))

            progressLayout {
                RoomProgressView(
                    roomId: roomId,
                    toppings: members.compactMap(\.character),
                    kind: .overall,
                    progress: overallProgress,
                    usesInlineLayout: true,
                    pizzaSize: pizzaSize
                )
                .accessibilityHint(voiceOver("room.detail.progress.average", "참여자 진도의 평균이에요"))

                RoomProgressView(
                    roomId: roomId,
                    toppings: myCharacter.map { [$0] } ?? [],
                    kind: .personal,
                    progress: myProgress,
                    usesInlineLayout: true,
                    pizzaSize: pizzaSize
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background {
            RoundedRectangle(cornerRadius: RoomDetailSectionStyle.cornerRadius)
                .fill(RoomDetailSectionStyle.background)
        }
        // 제목 → 전체 진도 → 내 진도를 다 읽은 뒤에 다음 섹션으로 넘어간다
        .accessibilityElement(children: .contain)
    }
}
