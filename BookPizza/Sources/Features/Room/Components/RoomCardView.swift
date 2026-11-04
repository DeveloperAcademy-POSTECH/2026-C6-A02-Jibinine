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
    let availableWidth: CGFloat
    let onOpenRoom: (String) -> Void
    let onReadBook: (String) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var contentWidth: CGFloat { max(0, availableWidth - 40) }
    private var bookCoverWidth: CGFloat { AppLayout.isPhone ? 64 : 100 }
    private var showsHorizontalContent: Bool {
        !dynamicTypeSize.isAccessibilitySize && contentWidth >= 447
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            header

            if AppLayout.isPhone {
                phoneContent
            } else if showsHorizontalContent {
                horizontalContent
            } else {
                verticalContent
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 16)
                .fill(RoomCardStyle.background)
                .shadow(color: .shadowCard, radius: 10)
        }
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .onTapGesture { onOpenRoom(data.id) }
        .accessibilityAction(named: Text("방 들어가기")) { onOpenRoom(data.id) }
    }

    @ViewBuilder
    private var header: some View {
        if (AppLayout.isPhone && dynamicTypeSize.isAccessibilitySize) || (!AppLayout.isPhone && (contentWidth < 400 || dynamicTypeSize.isAccessibilitySize)) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 12) {
                    roomName.frame(maxWidth: .infinity, alignment: .leading)
                    statusIndicators
                }
                memberAvatars
            }
        } else {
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
                statusIndicators
            }
        }
    }

    private var statusIndicators: some View {
        HStack(spacing: 6) {
            // 알림 내용은 방 상세에서 확인한다. 종은 동작 없는 표시용 이미지다.
            Image(data.hasUnreadNotifications ? "bell" : "alarm-blank")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .foregroundStyle(data.hasUnreadNotifications ? Color.iconAccent : Color.iconSecondary)
                .frame(width: 24, height: 24)
            statusBadge
        }
    }

    private var roomName: some View {
        Text(data.name)
            .font(Font.Pretendard.headline)
            .foregroundStyle(RoomCardStyle.accent)
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : (AppLayout.isPhone ? 1 : 2))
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
        .accessibilityValue(data.members.map(\.nickname).joined(separator: ", "))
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

    private var phoneContent: some View {
        VStack(spacing: 16) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
            layout {
                bookCover
                VStack(alignment: .leading, spacing: 0) {
                    bookInformation
                    Spacer(minLength: 12)
                    progressSummary
                }
                .frame(maxWidth: .infinity, minHeight: BookCoverView.height(forWidth: bookCoverWidth), alignment: .leading)
            }
            actionButtons
        }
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
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var verticalContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            let bookLayout = contentWidth >= 300 && !dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(HStackLayout(alignment: .top, spacing: 20))
                : AnyLayout(VStackLayout(alignment: .leading, spacing: 16))

            bookLayout {
                bookCover
                bookInformation
            }
            progressSummary
                .frame(maxWidth: .infinity, alignment: .trailing)
            actionButtons
        }
    }

    private var bookCover: some View {
        BookCoverView(
            bookID: data.bookId,
            title: data.bookTitle,
            author: data.bookAuthor,
            coverImageURL: data.coverImageURL
        )
        .frame(width: bookCoverWidth, height: BookCoverView.height(forWidth: bookCoverWidth))
        .clipped()
        .accessibilityHidden(true)
    }

    private var bookInformation: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(data.bookTitle)
                .font(AppLayout.isPhone ? Font.Pretendard.title2 : Font.Pretendard.title)
                .tracking(-0.44)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
            Text(data.bookSubtitle)
                .font(AppLayout.isPhone ? Font.Pretendard.caption2 : Font.Pretendard.body)
                .lineLimit(AppLayout.isPhone && !dynamicTypeSize.isAccessibilitySize ? 1 : nil)
        }
        .foregroundStyle(RoomCardStyle.primaryText)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var progressSummary: some View {
        if data.status == .finished {
            RoomPizzaView(roomId: data.id, toppings: teamToppings, progress: 1)
                .frame(width: AppLayout.isPhone ? 32 : 60, height: AppLayout.isPhone ? 32 : 60)
                .accessibilityHidden(true)
        } else {
            let layout = AppLayout.isPhone && dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
            layout {
                RoomProgressView(roomId: data.id, toppings: teamToppings, title: "전체 진도", progress: data.overallProgress, usesInlineLayout: AppLayout.isPhone)
                RoomProgressView(roomId: data.id, toppings: data.myCharacter.map { [$0] } ?? [], title: "내 진도", progress: data.myProgress, usesInlineLayout: AppLayout.isPhone)
            }
            .fixedSize(horizontal: !(AppLayout.isPhone && dynamicTypeSize.isAccessibilitySize), vertical: false)
        }
    }

    private var teamToppings: [RoomCardCharacter] {
        data.members.compactMap(\.character)
    }

    private var actionButtons: some View {
        // 가로 배치에서는 표지와 간격 20pt를 제외한 너비가 버튼에 배정된다.
        let buttonsWidth = contentWidth - (showsHorizontalContent ? bookCoverWidth + 20 : 0)
        let layout = (AppLayout.isPhone || buttonsWidth >= 312) && !dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(HStackLayout(spacing: 12))
            : AnyLayout(VStackLayout(spacing: 12))

        return layout { actions }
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
        .buttonStyle(RoomCardButtonStyle(background: .actionSecondaryBackground, foreground: .textAccent))
        .accessibilityLabel("\(data.name), 방 들어가기")
    }

    private func actionLabel(_ title: String, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(icon)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
            Text(title)
                .lineLimit(1)
        }
    }
}

private struct RoomCardButtonStyle: ButtonStyle {
    let background: Color
    var foreground: Color = .textOnAccent

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Font.Pretendard.headline)
            .foregroundStyle(foreground)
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
    static let primaryText = Color.textPrimary
    static let onAccent = Color.textOnAccent
}

#Preview("방 카드", traits: .sizeThatFitsLayout) {
    let _ = RoomPreviewFonts.registerIfNeeded()

    RoomCardView(
        data: RoomCardPreviewData.reading,
        availableWidth: 565,
        onOpenRoom: { _ in },
        onReadBook: { _ in }
    )
    .frame(width: 565)
    .padding(32)
    .background(Color.surfaceCanvas)
}
