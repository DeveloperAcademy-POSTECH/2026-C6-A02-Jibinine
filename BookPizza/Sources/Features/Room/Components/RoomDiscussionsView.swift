//
//  RoomDiscussionsView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/15/26.
//

import SwiftUI

/// 방 상세 오른쪽의 대화의 장 미리보기. 정렬·표시 개수는 ViewModel에서 결정한다.
struct RoomDiscussionsView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.appWindowLayout) private var windowLayout
    /// 제목 옆 말풍선 아이콘: 글자와 같이 커지되 1.5배까지
    @CappedScaledMetric private var headerIconSize: CGFloat = 24
    let discussions: [RoomDiscussionDisplayData]
    let onOpenAllDiscussions: () -> Void
    let onOpenDiscussion: (RoomDiscussionDisplayData) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 6) {
                Image("comment")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(Color.iconAccent)
                    .frame(width: headerIconSize, height: headerIconSize)
                    .accessibilityHidden(true)

                Text("대화의 장")
                    .font(Font.Pretendard.title2)
                    .tracking(-0.36)
                    .foregroundStyle(Color.textAccent)
                    // 섹션 제목: 로터의 "머리말"로 방 이름 → 참여자 → 대화의 장을 바로 이동
                    .accessibilityLabel(voiceOver("room.discussion.heading", "대화의 장"))
                    .accessibilityAddTraits(.isHeader)

                Spacer(minLength: 8)

                Button(action: onOpenAllDiscussions) {
                    Text("전체보기")
                        .font(Font.Pretendard.label)
                        .foregroundStyle(Color.textSecondary)
                }
                .buttonStyle(.plain)
                // "전체보기"만 들으면 무엇의 전체인지 알기 어려워서 대상을 함께 읽는다
                .accessibilityLabel(voiceOver("room.discussion.all", "대화의 장 전체보기"))
                .accessibilityHint(voiceOver("room.discussion.all.hint", "이 방의 모든 대화를 최근 활동 순으로 보여줘요"))
            }
            // 줄 높이를 고정하면 글자가 커질 때 제목이 아래 카드와 겹친다 → 최소 높이만
            .frame(minHeight: 24)

            if discussions.isEmpty {
                // TODO: 빈 상태 디자인이 확정되면 안내 문구·배치를 맞춘다.
                Text("아직 대화의 장이 없어요.")
                    .accessibilityLabel(voiceOver("room.discussion.empty", "아직 대화의 장이 없어요."))
                    .font(Font.Pretendard.caption)
                    .foregroundStyle(Color.textSecondary)
                    // 좁은 화면에서는 빈 영역이 화면 밖까지 이어지지 않도록 높이를 줄여 문구가 카드 가운데에 보이게 한다
                    .frame(maxWidth: .infinity, minHeight: windowLayout.usesCompactLayout ? Layout.compactEmptyHeight : Layout.contentMinHeight)
            } else {
                VStack(spacing: 16) {
                    ForEach(discussions) { discussion in
                        RoomDiscussionCardView(data: discussion) {
                            onOpenDiscussion(discussion)
                        }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: Layout.contentMinHeight, alignment: .top)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 32)
                .fill(Color.surfaceEmphasized)
                .shadow(color: .shadowCard, radius: 10)
        }
        // 참여자 섹션처럼 하나의 묶음으로: 제목 → 전체보기 → 대화 카드를 다 읽은 뒤에 다음으로 넘어간다
        .accessibilityElement(children: .contain)
    }
}

private extension RoomDiscussionsView {
    enum Layout {
        static let contentMinHeight: CGFloat = 392
        static let compactEmptyHeight: CGFloat = 160
    }
}
