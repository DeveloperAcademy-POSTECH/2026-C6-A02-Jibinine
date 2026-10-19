//
//  HomeEmptyStateView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/19/26.
//

import SwiftUI

/// 진행 중인 방과 완독한 방이 없는 홈의 기본 구성.
struct HomeEmptyStateView: View {
    let usesLandscapeLayout: Bool
    let onCreateRoom: () -> Void
    let onJoinWithCode: () -> Void

    var body: some View {
        if usesLandscapeLayout {
            HStack(alignment: .top, spacing: 32) {
                VStack(spacing: 32) {
                    introductionCard
                    readingEmptyCard
                }
                .frame(maxWidth: .infinity)

                notificationsEmptyCard
                    .frame(width: 300)
            }
        } else {
            VStack(spacing: 32) {
                introductionCard

                HStack(alignment: .top, spacing: 32) {
                    readingEmptyCard
                    notificationsEmptyCard
                        .frame(width: 300)
                }
            }
        }
    }

    private var introductionCard: some View {
        HomeSectionCard(title: "함께 구운 피자", iconName: "pizza") {
            VStack(spacing: 16) {
                HStack(spacing: 24) {
                    Image("home-pizza-chef")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 110, height: 107)

                    VStack(alignment: .leading, spacing: 20) {
                        Text("함께 읽으면 피자 한 판 완성!")
                            .font(Font.Pretendard.headline)
                            .foregroundStyle(Color.textPrimary)

                        Text("교환독서에 참여해 각자의 생각을 토핑으로 쌓아보세요.\n모두가 책을 끝까지 읽으면, 함께 만든 피자가 여기에 남아요.")
                            .font(Font.Pretendard.body)
                            .foregroundStyle(Color.textSecondary)
                            .lineSpacing(1)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(width: 373, alignment: .leading)
                }
                .frame(maxWidth: .infinity)
                .frame(height: usesLandscapeLayout ? 207 : 202)

                HStack(spacing: 12) {
                    Button(action: onCreateRoom) {
                        buttonLabel("새 방 만들기", iconName: "book")
                    }
                    .buttonStyle(.primary)

                    Button(action: onJoinWithCode) {
                        buttonLabel("초대코드로 참여하기", iconName: "invite")
                    }
                    .buttonStyle(.secondary)
                }
            }
        }
    }

    private var readingEmptyCard: some View {
        HomeSectionCard(title: "진행 중인 교환독서", iconName: "book") {
            VStack(spacing: 20) {
                Image("firepot")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 99, height: 87)

                Text("진행 중인 교환독서가 없어요.")
                    .font(Font.Pretendard.caption)
                    .foregroundStyle(Color.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: usesLandscapeLayout ? 157 : 220)
        }
    }

    private var notificationsEmptyCard: some View {
        HomeSectionCard(title: "알림", iconName: "bell") {
            // TODO: 알림 디자인 확정 후 목록·전체 읽기·읽음 표시를 연결한다.
            Text("새 알림이 없어요.")
                .font(Font.Pretendard.caption)
                .foregroundStyle(Color.textSecondary)
                .frame(maxWidth: .infinity)
                .frame(height: usesLandscapeLayout ? 544 : 220)
        }
    }

    private func buttonLabel(_ title: String, iconName: String) -> some View {
        HStack(spacing: 10) {
            Image(iconName)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)
            Text(title)
        }
    }
}
