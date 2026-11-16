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
    let roomId: String
    let members: [RoomDetailDisplayData.Member]
    /// 나를 구분해 "나"라고 읽기 위한 내 참여자 ID
    let myMemberId: String?
    let progressForMember: (RoomDetailDisplayData.Member) -> Double?

    var readingPeriodText: String? = nil
    /// VoiceOver용 기간 문장 (화면 표기의 "/"·"~"를 말로 풀어 읽기)
    var readingPeriodAccessibilityText: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: windowLayout.usesCompactLayout ? 16 : 20) {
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
                LazyVGrid(columns: gridColumns, alignment: .leading, spacing: gridRowSpacing) {
                    ForEach(members) { member in
                        RoomParticipantButton(
                            roomId: roomId,
                            member: member,
                            isMe: member.id == myMemberId,
                            progress: progressForMember(member),
                            style: participantStyle
                        )
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background {
            RoundedRectangle(cornerRadius: RoomDetailSectionStyle.cornerRadius)
                .fill(RoomDetailSectionStyle.background)
        }
        // 참여자 섹션을 하나의 묶음(컨테이너)으로 만든다
        // → VoiceOver가 섹션 안(제목 → 참여자)을 다 읽은 뒤에 옆의 대화의 장으로 넘어간다
        // (묶지 않으면 화면 위치 순서로 읽어서, 참여자 줄 다음에 같은 높이에 있는 대화의 장으로 먼저 간다)
        .accessibilityElement(children: .contain)
    }

    /// iPhone: 토핑 아래 이름, 한 줄에 고르게 / iPad: 토핑 오른쪽 이름, 2열
    /// 접근성 글자 크기에서는 이름이 한 글자씩 끊기지 않도록 넓은 칸에 토핑 아래 이름으로 쌓는다
    private var participantStyle: RoomParticipantButton.Style {
        if dynamicTypeSize.isAccessibilitySize { return .stacked(avatarSize: 44) }
        return windowLayout.usesCompactLayout ? .stacked(avatarSize: 34) : .inline
    }

    private var gridColumns: [GridItem] {
        if dynamicTypeSize.isAccessibilitySize {
            return [GridItem(.adaptive(minimum: 120), spacing: 8, alignment: .top)]
        }
        if windowLayout.usesCompactLayout {
            // 최대 6명이 한 줄에 들어가도록 6칸으로 나눈다
            return Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: 6)
        }
        return Array(repeating: GridItem(.flexible(), spacing: 16, alignment: .leading), count: 2)
    }

    private var gridRowSpacing: CGFloat { windowLayout.usesCompactLayout ? 16 : 24 }
}

private struct RoomParticipantButton: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    let roomId: String
    let member: RoomDetailDisplayData.Member
    let isMe: Bool
    let progress: Double?
    let style: Style

    @State private var isProgressPresented = false

    enum Style {
        /// 토핑 아래 이름 (iPhone, 접근성 글자 크기)
        case stacked(avatarSize: CGFloat)
        /// 토핑 오른쪽 이름 (iPad)
        case inline
    }

    private var avatarSize: CGFloat {
        switch style {
        case .stacked(let size): size
        case .inline: 44
        }
    }

    private var isInline: Bool {
        if case .inline = style { return true }
        return false
    }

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
            Group {
                if isInline {
                    HStack(spacing: 8) {
                        avatar
                        nickname
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    VStack(spacing: 8) {
                        avatar
                        nickname
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            // 모든 참여자를 같은 높이로 정렬하고 완독 모자 공간을 확보한다.
            .padding(.top, 10)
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

    private var nickname: some View {
        Text(member.nickname)
            .font(isInline ? Font.Pretendard.caption : Font.Pretendard.caption2)
            .foregroundStyle(Color.textPrimary)
            // 토핑 너비와 분리해 최대 8자 이름도 줄바꿈으로 모두 표시한다.
            .lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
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
        .frame(width: avatarSize, height: avatarSize)
        .overlay(alignment: .top) {
            if member.finishedAt != nil {
                // 모자는 토핑 크기(기준 44)에 맞춰 함께 줄인다
                let hatScale = avatarSize / 44
                Image("chef")
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 27 * hatScale, height: 27 * 45 / 58 * hatScale)
                    .offset(x: 4 * hatScale, y: -11 * hatScale)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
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
