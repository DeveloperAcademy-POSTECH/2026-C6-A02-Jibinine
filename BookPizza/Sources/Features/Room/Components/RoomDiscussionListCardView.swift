//
//  RoomDiscussionListCardView.swift
//  BookPizza
//
//  Created by kosoobin on 10/20/26.
//

import SwiftUI

/// 대화의 장 전체보기의 대화 카드. 카드 전체를 누르면 그 대화가 있는 쪽을 펼치고 대화를 연다.
/// - 방 상세 미리보기 카드(RoomDiscussionCardView)와 달리 제목을 크게, 본문 한 줄을 함께 보여준다.
struct RoomDiscussionListCardView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// 캐릭터·화살표·투표/댓글 아이콘 배율: 글자와 같이 커지되 1.5배까지
    @CappedScaledMetric private var iconScale: CGFloat = 1
    /// 제목·본문 줄 수: 기본 한 줄, 접근성 글자 크기에서는 두 줄까지
    private var contentLineLimit: Int { dynamicTypeSize.isAccessibilitySize ? 2 : 1 }
    let data: RoomDiscussionDisplayData
    let onOpenDiscussion: () -> Void

    var body: some View {
        Button(action: onOpenDiscussion) {
            VStack(alignment: .leading, spacing: 16) {
                header

                VStack(alignment: .leading, spacing: 8) {
                    Text(data.title)
                        .font(Font.Pretendard.title2)
                        .tracking(-0.36)
                        .foregroundStyle(Color.textPrimary)
                        .lineLimit(contentLineLimit)

                    if !data.body.isEmpty {
                        Text(data.body)
                            .font(Font.Pretendard.body)
                            .foregroundStyle(Color.textPrimary)
                            .lineLimit(contentLineLimit)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                footer
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.surfaceDiscussionInset, in: RoundedRectangle(cornerRadius: 16))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        // children: .combine은 안의 아이콘 이름(chevron-right, vote, comments)까지 이어 읽어서, 라벨을 직접 정한다
        .accessibilityLabel(data.accessibilitySummary(using: voiceOver, includesBody: true))
        .accessibilityHint(voiceOver("room.discussion.open.hint", "이 대화가 있는 쪽을 펼쳐요"))
    }

    private var header: some View {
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
    }

    private var footer: some View {
        HStack(spacing: 20) {
            Text("\(data.page)쪽")
                .font(Font.Pretendard.caption)
                .foregroundStyle(Color.textTertiary)

            Spacer(minLength: 0)

            HStack(spacing: 20) {
                if let voteCount = data.voteCount {
                    counter(icon: "vote", count: voteCount)
                }
                counter(icon: "comments", count: data.commentCount)
            }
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
