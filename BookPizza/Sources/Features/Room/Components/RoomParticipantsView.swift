//
//  RoomParticipantsView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/15/26.
//

import SwiftUI

/// 방 상세의 참여자 목록과 전체·개인 진도. 진도 계산은 호출하는 ViewModel에 맡긴다.
struct RoomParticipantsView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// 제목 옆 사람 아이콘: 글자와 같이 커지되 1.5배까지
    @CappedScaledMetric private var headerIconSize: CGFloat = 24
    /// 참여자 칸 최소 폭: 기본 44(토핑 크기), 접근성 글자 크기에서는 이름이 한 글자씩 끊기지 않도록 넓힌다
    private var participantColumnWidth: CGFloat { dynamicTypeSize.isAccessibilitySize ? 120 : 44 }
    let roomId: String
    let members: [RoomDetailDisplayData.Member]
    /// 나를 구분해 "나"라고 읽기 위한 내 참여자 ID
    let myMemberId: String?
    let overallProgress: Double?
    let myProgress: Double?
    let myCharacter: RoomCardCharacter?
    let showsProgress: Bool
    let progressForMember: (RoomDetailDisplayData.Member) -> Double?

    var readingPeriodText: String? = nil
    /// VoiceOver용 기간 문장 (화면 표기의 "/"·"~"를 말로 풀어 읽기)
    var readingPeriodAccessibilityText: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 6) {
                Image("people")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(Color.iconAccent)
                    .frame(width: headerIconSize, height: headerIconSize)
                    .accessibilityHidden(true)

                Text("참여자")
                    .font(Font.Pretendard.title2)
                    .tracking(-0.36)
                    .foregroundStyle(Color.textAccent)
                    // 섹션 제목: 로터의 "머리말"로 바로 이동할 수 있게, 인원수도 함께 읽는다
                    .accessibilityLabel(voiceOver("room.card.sidebar.participantCount", "참여자 \(members.count)명"))
                    .accessibilityAddTraits(.isHeader)
                if windowLayout.usesCompactLayout, let readingPeriodText {
                    Spacer(minLength: 8)
                    // 좁은 화면에서는 기간이 상단이 아니라 여기에만 표시된다 → 상단과 같은 문구로 읽는다
                    Label(readingPeriodText, systemImage: "flag.fill")
                        .font(Font.Pretendard.caption3)
                        .foregroundStyle(Color.textSecondary)
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(voiceOver("room.detail.period", "교환독서 기간: \(readingPeriodAccessibilityText ?? readingPeriodText)"))
                }
            }

            if !members.isEmpty {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: participantColumnWidth), spacing: windowLayout.usesCompactLayout ? 8 : 30, alignment: .top)],
                    alignment: .leading,
                    spacing: 24
                ) {
                    ForEach(members) { member in
                        RoomParticipantButton(
                            roomId: roomId,
                            member: member,
                            isMe: member.id == myMemberId,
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
                        kind: .overall,
                        progress: overallProgress,
                        usesInlineLayout: windowLayout.usesCompactLayout
                    )
                    .accessibilityHint(voiceOver("room.detail.progress.average", "참여자 진도의 평균이에요"))

                    RoomProgressView(
                        roomId: roomId,
                        toppings: myCharacter.map { [$0] } ?? [],
                        kind: .personal,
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
        // 참여자 섹션을 하나의 묶음(컨테이너)으로 만든다
        // → VoiceOver가 섹션 안(제목 → 참여자 → 전체·내 진도)을 다 읽은 뒤에 옆의 대화의 장으로 넘어간다
        // (묶지 않으면 화면 위치 순서로 읽어서, 참여자 줄 다음에 같은 높이에 있는 대화의 장으로 먼저 간다)
        .accessibilityElement(children: .contain)
    }
}

private struct RoomParticipantButton: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.appWindowLayout) private var windowLayout
    let roomId: String
    let member: RoomDetailDisplayData.Member
    let isMe: Bool
    let progress: Double?

    @State private var isProgressPresented = false

    /// 예) "수빈, 나, 진도 42%" / "지석, 완독"
    /// - 진도를 라벨에 바로 넣어서 팝오버를 열지 않아도 들을 수 있게 한다
    private var accessibilityText: String {
        var parts = [member.nickname]
        if isMe { parts.append(voiceOver("room.detail.participant.me", "나")) }
        if member.finishedAt != nil {
            parts.append(voiceOver("room.detail.participant.finished", "완독"))
        } else if let progress {
            parts.append(voiceOver("room.detail.participant.progress", "진도 \(progress.formatted(.percent.precision(.fractionLength(0))))"))
        } else {
            parts.append(voiceOver("room.detail.participant.noProgress", "진도 정보 없음"))
        }
        return parts.joined(separator: ", ")
    }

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
        .accessibilityLabel(accessibilityText)
        // 진도는 라벨에서 이미 읽으므로 "진도 보기" 힌트는 빼고, 버튼 성질만 남긴다 (두 번 탭하면 팝오버는 그대로 열림)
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
    @Environment(\.voiceOverLocalization) private var voiceOver
    let roomId: String
    let member: RoomDetailDisplayData.Member
    let progress: Double?

    private var progressAccessibilityText: String {
        guard let progress else { return voiceOver("room.detail.participant.noProgress", "진도 정보 없음") }
        return voiceOver("room.detail.participant.progress", "진도 \(progress.formatted(.percent.precision(.fractionLength(0))))")
    }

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
        // 팝오버가 열리면 "닉네임, 진도 42%"를 한 번에 읽는다 ("—"를 "대시"로 읽지 않게)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(member.nickname), \(progressAccessibilityText)")
    }
}
