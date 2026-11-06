//
//  RoomParticipantsView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/15/26.
//

import SwiftUI

/// 방 상세의 참여자 목록과 전체·개인 진도. 진도 계산은 호출하는 ViewModel에 맡긴다.
struct RoomParticipantsView: View {
    @Environment(\.appWindowLayout) private var windowLayout
    let roomId: String
    let members: [RoomDetailDisplayData.Member]
    let overallProgress: Double?
    let myProgress: Double?
    let myCharacter: RoomCardCharacter?
    let showsProgress: Bool
    let progressForMember: (RoomDetailDisplayData.Member) -> Double?

    var readingPeriodText: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 6) {
                Image("people")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(Color.iconAccent)
                    .frame(width: 24, height: 24)

                Text("참여자")
                    .font(Font.Pretendard.title2)
                    .tracking(-0.36)
                    .foregroundStyle(Color.textAccent)
                if windowLayout.usesCompactLayout, let readingPeriodText {
                    Spacer(minLength: 8)
                    Label(readingPeriodText, systemImage: "flag.fill")
                        .font(Font.Pretendard.caption3)
                        .foregroundStyle(Color.textSecondary)
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if !members.isEmpty {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 44), spacing: windowLayout.usesCompactLayout ? 8 : 30, alignment: .top)],
                    alignment: .leading,
                    spacing: 24
                ) {
                    ForEach(members) { member in
                        RoomParticipantButton(
                            roomId: roomId,
                            member: member,
                            progress: progressForMember(member)
                        )
                    }
                }
            }

            if showsProgress {
                HStack(spacing: 16) {
                    RoomProgressView(
                        roomId: roomId,
                        toppings: members.compactMap(\.character),
                        title: "전체 진도",
                        progress: overallProgress,
                        usesInlineLayout: windowLayout.usesCompactLayout
                    )

                    RoomProgressView(
                        roomId: roomId,
                        toppings: myCharacter.map { [$0] } ?? [],
                        title: "내 진도",
                        progress: myProgress,
                        usesInlineLayout: windowLayout.usesCompactLayout
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background {
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.surfaceCanvas)
                .shadow(color: .shadowCard, radius: 10)
        }
    }
}

private struct RoomParticipantButton: View {
    @Environment(\.appWindowLayout) private var windowLayout
    let roomId: String
    let member: RoomDetailDisplayData.Member
    let progress: Double?

    @State private var isProgressPresented = false

    var body: some View {
        Button { isProgressPresented = true } label: {
            VStack(spacing: 8) {
                avatar

                Text(member.nickname)
                    .font(Font.Pretendard.caption)
                    .foregroundStyle(Color.textPrimary)
                    // 토핑의 44pt 너비와 분리해 최대 8자 이름도 줄바꿈으로 모두 표시한다.
                    .lineLimit(nil)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(member.finishedAt != nil ? "\(member.nickname), 완독" : member.nickname)
        .accessibilityHint("독서 진도 보기")
        .popover(isPresented: $isProgressPresented, attachmentAnchor: .rect(.bounds), arrowEdge: .top) {
            RoomParticipantProgressView(roomId: roomId, member: member, progress: progress)
                // iPhone의 좁은 화면에서도 시트로 전환하지 않고 팝오버를 유지한다.
                .presentationCompactAdaptation(.popover)
                .presentationBackground(Color.surfaceEmphasized)
                .presentationCornerRadius(16)
        }
    }

    private var avatar: some View {
        Group {
            if let character = member.character {
                Image(character.assetName)
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
            } else {
                Text(String(member.nickname.prefix(1)))
                    .font(Font.Pretendard.title2)
                    .foregroundStyle(Color.textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.selectionChipBackgroundDefault, in: Circle())
            }
        }
        .frame(width: 44, height: 44)
        .overlay(alignment: .top) {
            if member.finishedAt != nil {
                Image("chef")
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 27, height: 27 * 45 / 58)
                    .offset(x: 4, y: -11)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        // 모든 참여자의 캐릭터와 이름을 같은 높이로 정렬하고 모자 공간을 확보한다.
        .padding(.top, windowLayout.usesCompactLayout ? 12 : 20)
    }
}

private struct RoomParticipantProgressView: View {
    let roomId: String
    let member: RoomDetailDisplayData.Member
    let progress: Double?

    var body: some View {
        HStack(spacing: 10) {
            RoomPizzaView(
                roomId: roomId,
                toppings: member.character.map { [$0] } ?? [],
                progress: progress
            )
            .frame(width: 34, height: 34)
            .padding(10)
            .background(Color.iconAccentMuted.opacity(0.3), in: Circle())

            Text(member.nickname)
                .font(Font.Pretendard.body)
                .foregroundStyle(Color.textPrimary)

            Text(progress.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "—")
                .font(Font.Pretendard.headline)
                .foregroundStyle(Color.textAccent)
        }
        .padding(16)
        .fixedSize()
    }
}
