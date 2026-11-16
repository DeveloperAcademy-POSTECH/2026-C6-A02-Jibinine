//
//  RoomDiscussionCardView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/15/26.
//

import SwiftUI

/// 대화의 장 미리보기 카드. 카드 전체를 눌러 해당 대화를 선택한다.
struct RoomDiscussionCardView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// 캐릭터·화살표·투표/댓글 아이콘 배율: 글자와 같이 커지되 1.5배까지
    @CappedScaledMetric private var iconScale: CGFloat = 1
    /// 접근성 글자 크기에서는 대화 제목을 두 줄까지 보여준다
    private var titleLineLimit: Int { dynamicTypeSize.isAccessibilitySize ? 2 : 1 }
    let data: RoomDiscussionDisplayData
    let onOpenDiscussion: () -> Void

    var body: some View {
        Button(action: onOpenDiscussion) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    avatar

                    Text(data.authorName)
                        .font(Font.Pretendard.body)
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(1)

                    Spacer(minLength: 8)

                    icon("chevron-right", size: 24)
                        .foregroundStyle(Color.iconSecondary)
                }

                Text(data.title)
                    .font(Font.Pretendard.body)
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(titleLineLimit)
                    // 줄 높이를 고정하면 글자가 커질 때 아래 쪽수와 겹친다 → 최소 높이만
                    .frame(minHeight: 20, alignment: .leading)

                ViewThatFits(in: .horizontal) {
                    HStack {
                        pageLabel.fixedSize()
                        Spacer(minLength: 8)
                        counters.fixedSize()
                    }
                    .frame(minHeight: 20)

                    VStack(alignment: .leading, spacing: 8) {
                        pageLabel
                        counters
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.surfaceDiscussionInset, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        // Button에 라벨만 덮어써서 아이콘·캐릭터 에셋 이름 대신 의미를 읽고, 두 번 탭 동작은 그대로 둔다
        .accessibilityLabel(data.accessibilitySummary(using: voiceOver))
        .accessibilityHint(voiceOver("room.discussion.open.hint", "이 대화가 있는 쪽을 펼쳐요"))
    }

    private var pageLabel: some View {
        Text("\(data.page)쪽")
            .font(Font.Pretendard.caption)
            .foregroundStyle(Color.textTertiary)
    }

    private var counters: some View {
        HStack(spacing: 20) {
            if let voteCount = data.voteCount {
                counter(icon: "vote", count: voteCount)
            }

            counter(icon: "comments", count: data.commentCount)
        }
    }

    private var avatar: some View {
        Group {
            if let character = data.authorCharacter {
                Image(character.assetName)
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
            } else {
                Text(String(data.authorName.prefix(1)))
                    .font(Font.Pretendard.caption)
                    .foregroundStyle(Color.textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.selectionChipBackgroundDefault, in: Circle())
            }
        }
        .frame(width: 24 * iconScale, height: 24 * iconScale)
    }

    private func counter(icon name: String, count: Int) -> some View {
        HStack(spacing: 6) {
            icon(name, size: 20)
                .foregroundStyle(Color.iconAccent)

            Text(count.formatted())
                .font(Font.Pretendard.caption)
                .foregroundStyle(Color.textSecondary)
        }
    }

    private func icon(_ name: String, size: CGFloat) -> some View {
        Image(name)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size * iconScale, height: size * iconScale)
    }
}
