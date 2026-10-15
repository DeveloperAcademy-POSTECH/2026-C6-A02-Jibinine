//
//  RoomDiscussionsView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/15/26.
//

import SwiftUI

/// 방 상세 오른쪽의 대화의 장 미리보기. 정렬·표시 개수는 ViewModel에서 결정한다.
struct RoomDiscussionsView: View {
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
                    .frame(width: 24, height: 24)

                Text("대화의 장")
                    .font(Font.Pretendard.title2)
                    .tracking(-0.36)
                    .foregroundStyle(Color.textAccent)

                Spacer(minLength: 8)

                Button(action: onOpenAllDiscussions) {
                    Text("전체보기")
                        .font(Font.Pretendard.label)
                        .foregroundStyle(Color.textSecondary)
                }
                .buttonStyle(.plain)
            }
            .frame(height: 24)

            if discussions.isEmpty {
                // TODO: 빈 상태 디자인이 확정되면 안내 문구·배치를 맞춘다.
                Text("아직 대화의 장이 없어요.")
                    .font(Font.Pretendard.caption)
                    .foregroundStyle(Color.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 392)
            } else {
                VStack(spacing: 16) {
                    ForEach(discussions) { discussion in
                        RoomDiscussionCardView(data: discussion) {
                            onOpenDiscussion(discussion)
                        }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 392, alignment: .top)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.surfaceEmphasized)
                .shadow(color: .shadowCard, radius: 10)
        }
    }
}
