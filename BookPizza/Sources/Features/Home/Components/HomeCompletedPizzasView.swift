//
//  HomeCompletedPizzasView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/19/26.
//

import SwiftUI

/// 전원 완독 방을 피자로 표시하고, 항목을 누르면 해당 방 상세 열기를 요청한다.
struct HomeCompletedPizzasView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    let rooms: [RoomCardDisplayData]
    let onOpenRoom: (String) -> Void

    var body: some View {
        if rooms.isEmpty {
            VStack(spacing: 24) {
                RestingDoughView()
                    .frame(width: 110, height: 107)
                    .accessibilityHidden(true)

                Text("아직 구워진 피자가 없어요.")
                    .font(Font.Pretendard.caption)
                    .foregroundStyle(Color.textSecondary)
                    .accessibilityLabel(voiceOver("home.pizzas.empty", "아직 구워진 피자가 없어요."))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 413)
        } else {
            // 330pt 카드에서는 3열이고, 카드가 넓어지면 피자 크기를 유지하며 열 수만 늘린다.
            // 개수 제한이나 내부 스크롤을 두지 않아 홈을 스크롤하면 모든 완독 방을 볼 수 있다.
            // 긴 이름으로 행 높이가 늘어나도 같은 행의 피자는 위쪽에 맞춘다.
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 78), spacing: 20, alignment: .top)], spacing: 24) {
                ForEach(rooms) { room in
                    Button {
                        onOpenRoom(room.id)
                    } label: {
                        VStack(spacing: 12) {
                            RoomPizzaView(
                                roomId: room.id,
                                toppings: room.members.compactMap(\.character),
                                progress: 1
                            )
                            .frame(width: 60, height: 60)

                            VStack(spacing: 4) {
                                Text(room.name)
                                    .font(Font.Pretendard.label)
                                    .foregroundStyle(Color.textPrimary)
                                Text(room.bookTitle)
                                    .font(Font.Pretendard.caption3)
                                    .foregroundStyle(Color.textSecondary)
                            }
                            .lineLimit(nil)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(
                        voiceOver("room.card.title", "교환독서 방: \(room.name)")
                            + ". " + room.accessibilityDetails(using: voiceOver)
                    )
                    .accessibilityHint(voiceOver("room.detail.hint", "방 상세 보기"))
                }
            }
            .padding(.horizontal, 8)
        }
    }
}
