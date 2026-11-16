import SwiftUI

/// 상자에서 순차적으로 올라오는 피자. 개수가 많으면 이 영역 안에서만 스크롤한다.
struct HomeCompletedPizzasView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @State private var revealedCount = 0
    let rooms: [RoomCardDisplayData]
    let pizzaDiameter: CGFloat
    let maximumHeight: CGFloat
    var maximumWidth: CGFloat? = nil
    let coverAssetName: (String) -> String?
    let onOpenRoom: (String) -> Void

    private var step: CGFloat { max(34, pizzaDiameter * 0.52) }
    private var isHorizontal: Bool { maximumWidth != nil }
    private var height: CGFloat {
        isHorizontal ? pizzaDiameter : Self.height(roomCount: rooms.count, diameter: pizzaDiameter, maximum: maximumHeight)
    }

    static func height(roomCount: Int, diameter: CGFloat, maximum: CGFloat) -> CGFloat {
        min(maximum, diameter + CGFloat(max(0, roomCount - 1)) * max(34, diameter * 0.52) + 16)
    }

    var body: some View {
        ScrollView(isHorizontal ? .horizontal : .vertical) {
            if isHorizontal {
                LazyHStack(spacing: step - pizzaDiameter) { pizzas }
                    .padding(.horizontal, 8)
            } else {
                LazyVStack(spacing: step - pizzaDiameter) { pizzas }
                    .padding(.vertical, 8)
                    .frame(minHeight: height, alignment: .bottom)
            }
        }
        .scrollBounceBehavior(.basedOnSize, axes: [.horizontal, .vertical])
        .scrollIndicators(.hidden)
        .defaultScrollAnchor(isHorizontal ? .leading : .bottom)
        // 목록의 좌우 여백이 작은 상자 전체를 덮지 않아야 모서리를 눌러 닫을 수 있다.
        .frame(width: maximumWidth.map { Self.height(roomCount: rooms.count, diameter: pizzaDiameter, maximum: $0) } ?? pizzaDiameter,
               height: height)
        .accessibilityIdentifier("home.completedPizzas")
        .task(id: RevealKey(roomIDs: rooms.map(\.id), showsImmediately: reduceMotion || voiceOverEnabled)) {
            revealedCount = 0
            guard !rooms.isEmpty else { return }
            guard !reduceMotion && !voiceOverEnabled else { revealedCount = rooms.count; return }
            do {
                // 뚜껑이 먼저 열리고, 화면에 보이는 피자들부터 차례로 등장한다.
                try await Task.sleep(for: .milliseconds(180))
                for count in 1...min(rooms.count, 8) {
                    try Task.checkCancellation()
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { revealedCount = count }
                    try await Task.sleep(for: .milliseconds(75))
                }
                revealedCount = rooms.count
            } catch { /* 닫기·탭 이동·목록 변경 시 이전 등장 작업을 취소한다. */ }
        }
    }

    private var pizzas: some View {
        let entries = Array(rooms.enumerated())
        return ForEach(isHorizontal ? entries : Array(entries.reversed()), id: \.element.id) { index, room in
            if index < revealedCount {
                HomeCompletedPizzaButton(room: room, diameter: pizzaDiameter,
                                         coverAssetName: coverAssetName(room.id), onOpenRoom: onOpenRoom)
                    .transition(reduceMotion || voiceOverEnabled ? .opacity
                        : .offset(x: isHorizontal ? -(CGFloat(index) * step + 12) : 0,
                                  y: isHorizontal ? 0 : CGFloat(index) * step + 12)
                            .combined(with: .scale(scale: 0.8)).combined(with: .opacity))
            }
        }
    }

    private struct RevealKey: Equatable {
        let roomIDs: [String]
        let showsImmediately: Bool
    }
}

private struct HomeCompletedPizzaButton: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @State private var showsInformation = false
    @State private var opensRoomAfterDismiss = false
    @AccessibilityFocusState private var isFocused: Bool
    let room: RoomCardDisplayData
    let diameter: CGFloat
    let coverAssetName: String?
    let onOpenRoom: (String) -> Void

    var body: some View {
        Button { showsInformation = true } label: {
            RoomPizzaView(roomId: room.id, toppings: room.members.compactMap(\.character), progress: 1)
                .frame(width: diameter * 0.82, height: diameter * 0.82)
                .frame(width: diameter, height: diameter)
                .contentShape(Circle())
                .accessibilityHidden(true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(voiceOver("room.card.title", "교환독서 방: \(room.name)"))
        .accessibilityValue(room.accessibilityDetails(using: voiceOver))
        .accessibilityHint(voiceOver("home.pizzas.informationHint", "함께 구운 피자의 방 정보를 확인해요."))
        .accessibilityFocused($isFocused)
        .popover(isPresented: $showsInformation, arrowEdge: .top) {
            HomeCompletedPizzaInformation(room: room, coverAssetName: coverAssetName) {
                opensRoomAfterDismiss = true
                showsInformation = false
            }
            .presentationCompactAdaptation(.popover)
            .presentationBackground(Color.surfaceEmphasized)
            .presentationCornerRadius(20)
            .accessibilityAction(.escape) { showsInformation = false }
            .onDisappear {
                guard opensRoomAfterDismiss else { isFocused = true; return }
                opensRoomAfterDismiss = false
                onOpenRoom(room.id)
            }
        }
    }
}

private struct HomeCompletedPizzaInformation: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var expandedHeight = 160
    let room: RoomCardDisplayData
    let coverAssetName: String?
    let onOpenRoom: () -> Void
    @AccessibilityFocusState private var focusesTitle: Bool

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                ScrollView { information }
                    .frame(width: 280, height: min(320, expandedHeight))
            } else {
                information
                    .frame(width: 280)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .task { focusesTitle = true }
    }

    private var information: some View {
        Button(action: onOpenRoom) {
            HomePizzaInformationLayout(usesLargeText: dynamicTypeSize.isAccessibilitySize) {
                BookCoverView(bookID: room.bookId, title: room.bookTitle, author: room.bookAuthor,
                              coverImageURL: room.coverImageURL, coverAssetName: coverAssetName)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .center, spacing: 8) {
                        Text(room.name).font(Font.Pretendard.headline)
                            .foregroundStyle(Color.textAccent)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image("chevron-right").renderingMode(.template).resizable().scaledToFit()
                            .frame(width: 24, height: 24)
                            .foregroundStyle(Color.iconAccent)
                            .frame(width: 44, height: 44)
                            .accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(room.bookTitle).font(Font.Pretendard.headline).foregroundStyle(Color.textPrimary)
                        Text(room.bookAuthor).font(Font.Pretendard.caption)
                            .foregroundStyle(Color.textSecondary)
                    }
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(voiceOver("room.action.open", "방 들어가기"))
        .accessibilityIdentifier("home.pizza.openRoom")
        .accessibilityFocused($focusesTitle)
    }
}

private struct HomePizzaInformationLayout: Layout {
    let usesLargeText: Bool
    private let spacing: CGFloat = 12

    private func measurements(width: CGFloat, subviews: Subviews) -> (cover: CGSize, information: CGSize) {
        var cover = CGSize(width: 66, height: 99)
        var information = CGSize.zero
        // 큰 글씨에서는 정보의 읽기 폭을 유지하고, 일반 크기에서는 표지와 정보 높이를 맞춘다.
        for _ in 0..<(usesLargeText ? 1 : 12) {
            information = subviews[1].sizeThatFits(
                ProposedViewSize(width: max(44, width - cover.width - spacing), height: nil)
            )
            guard !usesLargeText else { break }
            let nextCover = CGSize(width: BookCoverView.width(forHeight: information.height), height: information.height)
            let converged = abs(nextCover.width - cover.width) < 0.1
            cover = nextCover
            if converged { break }
        }
        return (cover, information)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 226
        let measured = measurements(width: width, subviews: subviews)
        return CGSize(width: width, height: max(measured.cover.height, measured.information.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let measured = measurements(width: bounds.width, subviews: subviews)
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(measured.cover))
        subviews[1].place(at: CGPoint(x: bounds.minX + measured.cover.width + spacing, y: bounds.minY),
                          anchor: .topLeading, proposal: ProposedViewSize(measured.information))
    }
}

private struct HomePizzaInformationPreview: View {
    var roomIndex = 0
    var showsPopover = false

    init(roomIndex: Int = 0, showsPopover: Bool = false) {
        self.roomIndex = roomIndex
        self.showsPopover = showsPopover
        RoomPreviewFonts.registerIfNeeded()
    }

    var body: some View {
        let room = HomePreviewData.completedRooms[roomIndex]
        Group {
            if showsPopover {
                HomeCompletedPizzaButton(room: room, diameter: 90,
                                         coverAssetName: HomePreviewData.coverAssetName(for: room.id),
                                         onOpenRoom: { _ in })
                    .padding(60)
            } else {
                HomeCompletedPizzaInformation(room: room,
                                              coverAssetName: HomePreviewData.coverAssetName(for: room.id),
                                              onOpenRoom: {})
                    .background(Color.surfaceEmphasized, in: RoundedRectangle(cornerRadius: 20))
                    .padding(24)
            }
        }
        .preferredColorScheme(.light)
    }
}

#Preview("피자 상세 · 기본", traits: .sizeThatFitsLayout) {
    HomePizzaInformationPreview()
}

#Preview("피자 상세 · 긴 방 이름", traits: .sizeThatFitsLayout) {
    HomePizzaInformationPreview(roomIndex: 1)
}

#Preview("피자 상세 · 큰 글씨", traits: .sizeThatFitsLayout) {
    HomePizzaInformationPreview()
        .dynamicTypeSize(.accessibility3)
}

#Preview("피자 탭 → 팝오버") {
    HomePizzaInformationPreview(showsPopover: true)
}
