import SwiftUI

/// 홈 하단의 교환독서 카드. 방 선택과 화면 이동은 기존 홈의 콜백을 사용한다.
struct HomeExchangeBar: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.voiceOverLocalization) private var voiceOver
    let room: RoomCardDisplayData?
    let rooms: [RoomCardDisplayData]
    let availableWidth: CGFloat
    var isGuest = false
    let coverAssetName: String?
    let onSelectRoom: (String) -> Void
    let onReadBook: (String) -> Void
    let onOpenRoom: (String) -> Void
    let onCreateRoom: () -> Void
    let onJoinWithCode: () -> Void

    private var isWide: Bool { availableWidth >= (room == nil ? 900 : 720) && !dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        let layout = isWide
            ? AnyLayout(HStackLayout(alignment: .bottom, spacing: 24))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 20))
        layout {
            information
                .frame(maxWidth: .infinity, alignment: .leading)
            actions
                .frame(width: isWide ? (room == nil && !isGuest ? 416 : 243) : nil)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surfaceEmphasized, in: RoundedRectangle(cornerRadius: 32))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.exchangeBar")
    }

    @ViewBuilder private var information: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 20))
        layout {
            if let room {
                let bookLayout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
                    : AnyLayout(HomeExchangeBookLayout())
                bookLayout {
                    BookCoverView(bookID: room.bookId, title: room.bookTitle, author: room.bookAuthor,
                              coverImageURL: room.coverImageURL, coverAssetName: coverAssetName)
                        .frame(width: dynamicTypeSize.isAccessibilitySize ? BookCoverView.width(forHeight: 89) : nil,
                               height: dynamicTypeSize.isAccessibilitySize ? 89 : nil)
                        .clipped()
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 8) {
                        roomPicker(room)
                        Text(room.bookTitle)
                            .font(Font.Pretendard.title)
                            .foregroundStyle(Color.textPrimary)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(room.bookSubtitle)
                            .font(Font.Pretendard.body)
                            .foregroundStyle(Color.textSecondary)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else {
                Image(isGuest ? "home-pizza-cheese" : "home-pizza-introduction")
                    .resizable().scaledToFit()
                    .frame(width: 108, height: 80)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 18) {
                    Text("함께 읽으면 피자 한 판 완성!")
                        .font(Font.Pretendard.title2)
                        .foregroundStyle(Color.textPrimary)
                    Text("교환독서에 참여해 각자의 생각을 토핑으로 쌓아보세요.\n모두가 책을 끝까지 읽으면, 우리만의 피자 한 판이 완성돼요.")
                        .font(Font.Pretendard.body)
                        .foregroundStyle(Color.textSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func roomPicker(_ room: RoomCardDisplayData) -> some View {
        Menu {
            Picker(selection: Binding(get: { room.id }, set: onSelectRoom)) {
                ForEach(rooms) { Text($0.name).tag($0.id) }
            } label: { Text("교환독서 방") }
        } label: {
            HStack(spacing: 6) {
                Text(room.name).font(Font.Pretendard.headline)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                icon("chevron-down")
            }
            .foregroundStyle(Color.textSecondary)
            .frame(minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(voiceOver("room.card.title", "교환독서 방: \(room.name)"))
        .accessibilityHint(voiceOver("home.roomPicker.hint", "진행 중인 교환독서 방을 선택할 수 있어요."))
    }

    private var actions: some View {
        let layout = room != nil || (availableWidth >= 460 && !dynamicTypeSize.isAccessibilitySize)
            ? AnyLayout(HStackLayout(spacing: 16))
            : AnyLayout(VStackLayout(spacing: 12))
        return layout {
            if let room {
                Button { onReadBook(room.id) } label: {
                    actionLabel(room.readButtonTitle, icon: "book")
                }
                .buttonStyle(HomeFooterButtonStyle(isPrimary: true))
                .accessibilityLabel(room.accessibilityReadAction(using: voiceOver))
                Button { onOpenRoom(room.id) } label: {
                    icon("room").frame(maxWidth: .infinity)
                }
                .buttonStyle(HomeFooterButtonStyle(isPrimary: false, isRoomEntry: true))
                .frame(width: 52)
                .accessibilityLabel(voiceOver("room.action.open", "방 들어가기"))
            } else if isGuest {
                Button(action: onCreateRoom) { actionLabel(String(localized: "로그인하고 함께읽기"), icon: "book") }
                    .buttonStyle(HomeFooterButtonStyle(isPrimary: true))
            } else {
                Button(action: onCreateRoom) { actionLabel(String(localized: "새 방 만들기"), icon: "book") }
                    .buttonStyle(HomeFooterButtonStyle(isPrimary: true))
                Button(action: onJoinWithCode) { actionLabel(String(localized: "초대코드로 참여하기"), icon: "invite") }
                    .buttonStyle(HomeFooterButtonStyle(isPrimary: false))
            }
        }
    }

    private func actionLabel(_ title: String, icon name: String) -> some View {
        HStack(spacing: 10) { icon(name); Text(title).fixedSize(horizontal: false, vertical: true) }
    }

    private func icon(_ name: String) -> some View {
        Image(name).renderingMode(.template).resizable().scaledToFit()
            .frame(width: 24, height: 24).accessibilityHidden(true)
    }
}

/// 오른쪽 정보 높이를 측정한 뒤 표지를 같은 높이와 2:3 비율로 배치한다.
private struct HomeExchangeBookLayout: Layout {
    private let spacing: CGFloat = 20

    private func sizes(width: CGFloat, subviews: Subviews) -> (cover: CGSize, information: CGSize, stacked: Bool) {
        guard subviews.count == 2 else { return (.zero, .zero, false) }
        var coverWidth: CGFloat = 0
        var information = CGSize.zero
        for _ in 0..<12 {
            information = subviews[1].sizeThatFits(ProposedViewSize(width: max(1, width - coverWidth - spacing), height: nil))
            let nextWidth = BookCoverView.width(forHeight: information.height)
            // 긴 제목으로 가로 배치가 불가능하면 정보를 읽을 수 있도록 세로로 배치한다.
            if nextWidth > width * 0.45 {
                return (CGSize(width: 66, height: 99),
                        subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil)), true)
            }
            if abs(nextWidth - coverWidth) < 0.1 {
                return (CGSize(width: nextWidth, height: information.height), information, false)
            }
            coverWidth = nextWidth
        }
        return (CGSize(width: coverWidth, height: information.height), information, false)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let proposedWidth = proposal.width ?? 320
        let width = proposedWidth.isFinite ? max(1, proposedWidth) : 320
        let measured = sizes(width: width, subviews: subviews)
        return CGSize(width: width, height: measured.stacked
                      ? measured.cover.height + spacing + measured.information.height : measured.information.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let measured = sizes(width: bounds.width, subviews: subviews)
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(measured.cover))
        subviews[1].place(at: CGPoint(x: bounds.minX + (measured.stacked ? 0 : measured.cover.width + spacing),
                                    y: bounds.minY + (measured.stacked ? measured.cover.height + spacing : 0)),
                          anchor: .topLeading, proposal: ProposedViewSize(measured.information))
    }
}

private struct HomeFooterButtonStyle: ButtonStyle {
    let isPrimary: Bool
    var isRoomEntry = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Font.Pretendard.headline)
            .foregroundStyle(isPrimary ? Color.textOnAccent : Color.textAccent)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12).padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(isPrimary ? Color.actionPrimaryBackground : (isRoomEntry ? Color.actionRoomEntryBackground : Color.actionSecondaryBackground),
                        in: RoundedRectangle(cornerRadius: 12))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
