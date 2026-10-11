//
//  RoomCardView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/12/26.
//

import SwiftUI

/// 표시 데이터만 렌더링하고, 화면 이동은 호출하는 쪽에 맡기는 방 카드.
// TODO: 팀 공통 폰트와 적용 방식이 확정되면 카드의 시스템 폰트를 교체한다.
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
        .background(RoomCardStyle.background, in: RoundedRectangle(cornerRadius: 16))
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
            statusBadge
        }
    }

    private var roomName: some View {
        Text(data.name)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(RoomCardStyle.accent)
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var memberAvatars: some View {
        HStack(spacing: -6) {
            ForEach(data.members) { member in
                // TODO: 디자이너가 참여자 토핑 에셋을 추가하면 닉네임 첫 글자 표시를 교체한다.
                Text(String(member.nickname.prefix(1)))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(RoomCardStyle.secondaryText)
                    .frame(width: 24, height: 24)
                    .background(RoomCardStyle.placeholder, in: Circle())
                    .overlay(Circle().stroke(RoomCardStyle.background, lineWidth: 1))
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("참여자 \(data.members.count)명")
        .accessibilityValue(data.members.map(\.nickname).joined(separator: ", "))
    }

    private var statusBadge: some View {
        Text(statusTitle)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(RoomCardStyle.onAccent)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(statusColor, in: Capsule())
            .fixedSize()
    }

    private var statusTitle: String {
        switch data.status {
        case .waiting: "대기 중"
        case .reading: "진행 중"
        case .finished: "완료"
        }
    }

    private var statusColor: Color {
        data.status == .reading ? RoomCardStyle.mutedAccent : RoomCardStyle.secondaryText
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
                    .fill(RoomCardStyle.placeholder)
                    .overlay {
                        Image(systemName: "book.closed")
                            .font(.largeTitle)
                            .foregroundStyle(RoomCardStyle.secondaryText)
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
                .font(.title3.weight(.bold))
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
            Text(data.bookSubtitle)
                .font(.callout)
        }
        .foregroundStyle(RoomCardStyle.primaryText)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var progressSummary: some View {
        if data.status == .finished {
            // TODO: 디자이너가 완독 피자 에셋을 추가하면 완료 아이콘을 교체한다.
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
        // TODO: 디자이너가 읽기·방 입장 아이콘을 추가하면 버튼에 적용한다.
        Button(data.readButtonTitle) { onReadBook(data.id) }
            .buttonStyle(RoomCardButtonStyle(background: RoomCardStyle.accent))
            .accessibilityLabel("\(data.bookTitle), \(data.readButtonTitle)")
        Button("방 들어가기") { onOpenRoom(data.id) }
            .buttonStyle(RoomCardButtonStyle(background: RoomCardStyle.mutedAccent))
            .accessibilityLabel("\(data.name), 방 들어가기")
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
                Text(title).font(.caption2)
                Text(progressText).font(.footnote.weight(.semibold))
            }
            .foregroundStyle(RoomCardStyle.secondaryText)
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
            .font(.callout.weight(.semibold))
            .foregroundStyle(RoomCardStyle.onAccent)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(background, in: RoundedRectangle(cornerRadius: 16))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// 공통 디자인 토큰이 제공되면 교체할 카드 내부 스타일.
private enum RoomCardStyle {
    // TODO: 공통 디자인 토큰이 제공되면 카드 내부 색상 정의를 교체한다.
    static let background = Color(red: 0.985, green: 0.980, blue: 0.975)
    static let accent = Color(red: 0.597, green: 0.410, blue: 0.283)
    // TODO: 공통 디자인 토큰 적용 시 디자이너와 배경·글자색의 대비를 확인한다.
    static let mutedAccent = Color(red: 0.768, green: 0.616, blue: 0.512)
    static let primaryText = Color(red: 0.161, green: 0.141, blue: 0.129)
    static let secondaryText = Color(red: 0.608, green: 0.557, blue: 0.522)
    static let onAccent = Color(red: 0.976, green: 0.969, blue: 0.961)
    static let placeholder = Color(red: 0.92, green: 0.90, blue: 0.88)
}

#if DEBUG
private struct RoomCardPreview: View {
    let data: RoomCardDisplayData
    let width: CGFloat
    @State private var lastAction = "버튼을 눌러 전달되는 방 ID를 확인하세요."

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                RoomCardView(
                    data: data,
                    onOpenRoom: { lastAction = "방 들어가기: \($0)" },
                    onReadBook: { lastAction = "책 읽기: \($0)" }
                )
                Text(lastAction).font(.footnote)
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

#Preview("완료") {
    RoomCardPreview(data: RoomCardPreviewData.finished, width: 565)
}

#Preview("대기 중 · 1명") {
    RoomCardPreview(data: RoomCardPreviewData.waiting, width: 565)
}

#Preview("긴 제목 · 6명 · 내 진도 100%") {
    RoomCardPreview(data: RoomCardPreviewData.longTitle, width: 565)
}

#Preview("큰 글자") {
    RoomCardPreview(data: RoomCardPreviewData.reading, width: 565)
        .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
