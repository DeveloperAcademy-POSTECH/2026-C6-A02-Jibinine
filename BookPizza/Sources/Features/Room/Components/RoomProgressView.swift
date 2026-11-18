//
//  RoomProgressView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/15/26.
//

import SwiftUI

/// 방 목록과 상세에서 함께 사용하는 피자·제목·퍼센트 표시.
struct RoomProgressView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver

    let roomId: String
    let toppings: [RoomCardCharacter]
    let kind: Kind
    let progress: Double?

    var usesInlineLayout = false
    /// 피자 크기. nil이면 배치에 맞는 기본 크기(가로 32, 세로 60)를 쓴다
    var pizzaSize: CGFloat? = nil

    private var resolvedPizzaSize: CGFloat { pizzaSize ?? (usesInlineLayout ? 32 : 60) }

    private var value: Double? {
        guard let progress, progress.isFinite else { return nil }
        return min(max(progress, 0), 1)
    }

    private var progressText: String {
        value.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "—"
    }

    var body: some View {
        let layout = usesInlineLayout
            ? AnyLayout(HStackLayout(spacing: 8))
            : AnyLayout(VStackLayout(spacing: 8))
        layout {
            RoomPizzaView(roomId: roomId, toppings: toppings, progress: value)
                .frame(width: resolvedPizzaSize, height: resolvedPizzaSize)
            VStack(alignment: usesInlineLayout ? .leading : .center, spacing: 2) {
                Text(kind.title)
                    .font(Font.Pretendard.caption2)
                    .foregroundStyle(Color.textTertiary)
                Text(progressText)
                    .font(Font.Pretendard.label)
                    .foregroundStyle(Color.textSecondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityTitle)
        .accessibilityValue(value == nil ? voiceOver("room.progress.unavailable", "정보 없음") : progressText)
    }

    private var accessibilityTitle: String {
        switch kind {
        case .overall: voiceOver("room.progress.overall", "전체 진도")
        case .personal: voiceOver("room.progress.personal", "내 진도")
        }
    }

    enum Kind {
        case overall
        case personal

        var title: String {
            switch self {
            case .overall: String(localized: "전체 진도")
            case .personal: String(localized: "내 진도")
            }
        }
    }
}
