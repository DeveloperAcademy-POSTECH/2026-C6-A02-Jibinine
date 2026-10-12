//
//  RoomCardView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/12/26.
//

import SwiftUI

/// 표시 데이터만 렌더링하고, 화면 이동은 호출하는 쪽에 맡기는 방 카드.
struct RoomCardView: View {
    let data: RoomCardDisplayData
    let onOpenRoom: (String) -> Void
    let onReadBook: (String) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            header

            if dynamicTypeSize.isAccessibilitySize {
                verticalContent
            } else {
                ViewThatFits(in: .horizontal) {
                    horizontalContent
                    verticalContent
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 16)
                .fill(RoomCardStyle.background)
                .shadow(color: .shadowCard, radius: 10)
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    roomName.fixedSize(horizontal: true, vertical: false)
                    memberAvatars
                }
                VStack(alignment: .leading, spacing: 8) {
                    roomName
                    memberAvatars
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                // 알림 내용은 방 상세에서 확인한다. 종은 동작 없는 표시용 이미지다.
                Image("bell")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(Color.iconAccentMuted)
                    .frame(width: 24, height: 24)
                    .accessibilityHidden(true)
                statusBadge
            }
        }
    }

    private var roomName: some View {
        Text(data.name)
            .font(Font.Pretendard.headline)
            .foregroundStyle(RoomCardStyle.accent)
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var memberAvatars: some View {
        HStack(spacing: -5.7) {
            ForEach(data.members) { member in
                Group {
                    if let character = member.character {
                        Image(character.assetName)
                            .renderingMode(.original)
                            .resizable()
                            .scaledToFit()
                    } else {
                        Text(String(member.nickname.prefix(1)))
                            .font(Font.Pretendard.caption3)
                            .foregroundStyle(Color.textSecondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color.selectionChipBackgroundDefault, in: Circle())
                    }
                }
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("참여자 \(data.members.count)명")
        .accessibilityValue(data.members.map { member in
            if let character = member.character {
                "\(member.nickname), \(character.title)"
            } else {
                member.nickname
            }
        }.joined(separator: ", "))
    }

    private var statusBadge: some View {
        Text(statusTitle)
            .font(Font.Pretendard.label)
            .foregroundStyle(RoomCardStyle.onAccent)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(statusColor, in: Capsule())
            .fixedSize()
    }

    private var statusTitle: String {
        data.status == .finished ? "완독" : "진행 중"
    }

    private var statusColor: Color {
        data.status == .finished ? Color.iconSecondary : Color.iconAccentMuted
    }

    private var horizontalContent: some View {
        HStack(alignment: .top, spacing: 20) {
            bookCover
            VStack(alignment: .leading, spacing: 32) {
                HStack(alignment: .top, spacing: 16) {
                    bookInformation
                    progressSummary
                }
                .frame(minHeight: 108, alignment: .top)
                actionButtons
            }
            .frame(minWidth: 300, maxWidth: .infinity, alignment: .leading)
        }
        .frame(minWidth: 447, idealWidth: 447, maxWidth: .infinity, alignment: .leading)
    }

    private var verticalContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            bookCover
            bookInformation
            progressSummary
            actionButtons
        }
    }

    private var bookCover: some View {
        AsyncImage(url: data.coverImageURL) { phase in
            if let image = phase.image {
                image.resizable().scaledToFit()
            } else {
                Rectangle()
                    .fill(Color.surfaceInput)
                    .overlay {
                        Image("book")
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                            .foregroundStyle(Color.iconSecondary)
                            .frame(width: 40, height: 40)
                    }
            }
        }
        .frame(width: 127, height: 186)
        .clipped()
        .accessibilityHidden(true)
    }

    private var bookInformation: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(data.bookTitle)
                .font(Font.Pretendard.title)
                .tracking(-0.44)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
            Text(data.bookSubtitle)
                .font(Font.Pretendard.body)
        }
        .foregroundStyle(RoomCardStyle.primaryText)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var progressSummary: some View {
        if data.status == .finished {
            // TODO: 진도·완독 피자 표현을 합의한 뒤 임시 완료 아이콘을 교체한다.
            Image(systemName: "checkmark.circle.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(RoomCardStyle.mutedAccent)
                .frame(width: 60, height: 60)
                .accessibilityHidden(true)
        } else {
            HStack(alignment: .top, spacing: 16) {
                RoomCardProgressView(title: "전체 진도", progress: data.overallProgress)
                RoomCardProgressView(title: "내 진도", progress: data.myProgress)
            }
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 12) { actions }
        } else {
            HStack(spacing: 12) { actions }
        }
    }

    @ViewBuilder
    private var actions: some View {
        Button { onReadBook(data.id) } label: {
            actionLabel(data.readButtonTitle, icon: "book")
        }
        .buttonStyle(RoomCardButtonStyle(background: .actionPrimaryBackground))
        .accessibilityLabel("\(data.bookTitle), \(data.readButtonTitle)")
        Button { onOpenRoom(data.id) } label: {
            actionLabel("방 들어가기", icon: "room")
        }
        .buttonStyle(RoomCardButtonStyle(background: .actionSecondaryBackground))
        .accessibilityLabel("\(data.name), 방 들어가기")
    }

    private func actionLabel(_ title: String, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(icon)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .foregroundStyle(Color.iconOnAccent)
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
            Text(title)
        }
    }
}

private struct RoomCardProgressView: View {
    let title: String
    let progress: Double?

    private var value: Double? {
        guard let progress, progress.isFinite else { return nil }
        return min(max(progress, 0), 1)
    }

    private var progressText: String {
        value.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "—"
    }

    var body: some View {
        VStack(spacing: 8) {
            // TODO: 진도별 피자 표현과 에셋이 확정되면 임시 진도 링을 교체한다.
            Circle()
                .stroke(RoomCardStyle.placeholder, lineWidth: 5)
                .overlay {
                    Circle()
                        .trim(from: 0, to: value ?? 0)
                        .stroke(RoomCardStyle.mutedAccent, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 60, height: 60)
            VStack(spacing: 2) {
                Text(title)
                    .font(Font.Pretendard.caption2)
                    .foregroundStyle(Color.textTertiary)
                Text(progressText)
                    .font(Font.Pretendard.label)
                    .foregroundStyle(Color.textSecondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value == nil ? "정보 없음" : progressText)
    }
}

private struct RoomCardButtonStyle: ButtonStyle {
    let background: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Font.Pretendard.headline)
            .foregroundStyle(RoomCardStyle.onAccent)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(background, in: RoundedRectangle(cornerRadius: 16))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// 공통 시맨틱 컬러를 사용하는 카드 내부 스타일.
private enum RoomCardStyle {
    static let background = Color.surfaceEmphasized
    static let accent = Color.textAccent
    static let mutedAccent = Color.iconAccentMuted
    static let primaryText = Color.textPrimary
    static let onAccent = Color.textOnAccent
    // TODO: 진도 피자 작업 전까지 임시 링의 기존 바탕색을 유지한다.
    static let placeholder = Color(red: 0.92, green: 0.90, blue: 0.88)
}

#if DEBUG
private struct RoomCardPreview: View {
    let data: RoomCardDisplayData
    let width: CGFloat
    @State private var lastAction = "버튼을 눌러 전달되는 방 ID를 확인하세요."

    init(data: RoomCardDisplayData, width: CGFloat) {
        RoomPreviewFonts.registerIfNeeded()
        self.data = data
        self.width = width
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                RoomCardView(
                    data: data,
                    onOpenRoom: { lastAction = "방 들어가기: \($0)" },
                    onReadBook: { lastAction = "책 읽기: \($0)" }
                )
                Text(lastAction).font(Font.Pretendard.caption)
            }
            .frame(width: width)
            .padding(24)
        }
    }
}

#Preview("진행 중 · 세로 카드") {
    RoomCardPreview(data: RoomCardPreviewData.reading, width: 770)
}

#Preview("진행 중 · 가로 카드") {
    RoomCardPreview(data: RoomCardPreviewData.reading, width: 565)
}

#Preview("완독") {
    RoomCardPreview(data: RoomCardPreviewData.finished, width: 565)
}

#Preview("긴 제목 · 6명 · 내 진도 100%") {
    RoomCardPreview(data: RoomCardPreviewData.longTitle, width: 565)
}

#Preview("큰 글자") {
    RoomCardPreview(data: RoomCardPreviewData.reading, width: 565)
        .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
