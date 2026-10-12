//
//  ReadingStyleCard.swift
//  BookPizza
//
//  Created by kosoobin on 10/13/26.
//

import SwiftUI

/// 독서 스타일 선택 카드 (프로필 설정, 마이페이지 설정에서 재사용 가능)
struct ReadingStyleCard: View {
    let speed: ReadingSpeed
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                Image(imageName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 56, height: 56)

                Spacer(minLength: 12)

                Text(speed.title)
                    .font(Font.Pretendard.headline)
                Text(speed.summary)
                    .font(Font.Pretendard.caption)
                    .padding(.top, 4)
            }
            .foregroundStyle(isSelected ? Color.selectionCardTextSelected : Color.selectionCardTextDefault)
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 144, alignment: .leading)
            .background(
                isSelected ? Color.selectionCardBackgroundSelected : Color.selectionCardBackgroundDefault,
                in: RoundedRectangle(cornerRadius: 16)
            )
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.15), value: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// 선택되면 컬러, 아니면 흑백 피자
    private var imageName: String {
        "pizza-\(speed.rawValue)-\(isSelected ? "color" : "mono")"
    }
}

#Preview {
    HStack(spacing: 16) {
        ReadingStyleCard(speed: .slow, isSelected: true) {}
        ReadingStyleCard(speed: .normal, isSelected: false) {}
        ReadingStyleCard(speed: .fast, isSelected: false) {}
    }
    .padding()
}
