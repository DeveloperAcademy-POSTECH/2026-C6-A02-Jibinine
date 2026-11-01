import SwiftUI

/// 실제 방 상세 컴포넌트를 쓰고, 화면 바깥 조작부에서 내 진도만 바꾸는 프리뷰.
private struct RoomReadingProgressPreview: View {
    private let finishedOtherMemberCount: Int
    @State private var percent: Double
    @State private var personallyFinished: Bool
    @State private var roomFinished: Bool
    @State private var viewModel: RoomDetailViewModel
    @State private var services: AppServices

    init(percent: Double = 10, personallyFinished: Bool = false, roomFinished: Bool = false,
         finishedOtherMemberCount: Int = 0) {
        self.finishedOtherMemberCount = finishedOtherMemberCount
        RoomPreviewFonts.registerIfNeeded()
        let detail = Self.detail(percent: percent, personallyFinished: personallyFinished,
                                 roomFinished: roomFinished, finishedOtherMemberCount: finishedOtherMemberCount)
        assert(detail.pageCount > 0, "진도별 프리뷰에는 전체 쪽수가 필요합니다.")
        let model = RoomDetailViewModel(detail: detail)
        if !personallyFinished, !roomFinished {
            assert(abs((model.myProgress ?? -1) - percent / 100) <= 1 / Double(detail.pageCount),
                   "프리뷰에서 지정한 진도율이 화면 데이터와 일치하지 않습니다.")
        }
        _percent = State(initialValue: percent)
        _personallyFinished = State(initialValue: personallyFinished)
        _roomFinished = State(initialValue: roomFinished)
        _viewModel = State(initialValue: model)
        _services = State(initialValue: RoomListPreviewData.makeServices(for: detail))
    }

    var body: some View {
        VStack(spacing: 0) {
            NavigationStack {
                RoomDetailView(
                    viewModel: viewModel,
                    coverAssetName: RoomDetailPreviewData.readingCoverAssetName,
                    onReadBook: { _ in },
                    onOpenAllDiscussions: { _ in },
                    onOpenDiscussion: { _, _ in },
                    onRoomLeft: { _ in }
                )
            }
            VStack(spacing: 8) {
                Text(roomFinished ? "방 전체 완독 · 피자박스" :
                     "내 진도 \(Int(((viewModel.myProgress ?? 0) * 100).rounded()))% · \(viewModel.readingIllustrationStage?.title ?? "정보 없음")")
                    .font(.caption)
                Slider(value: $percent, in: 0...100, step: 1)
                    .accessibilityLabel("프리뷰 내 진도율")
                    .disabled(personallyFinished || roomFinished)
                HStack {
                    Toggle("나만 완독", isOn: $personallyFinished)
                        .disabled(roomFinished)
                    Toggle("전체 완독", isOn: $roomFinished)
                }
                .font(.caption)
            }
            .padding(12)
            .background(.regularMaterial)
        }
        .environment(\.services, services)
        .onChange(of: percent) { _, _ in update() }
        .onChange(of: personallyFinished) { _, _ in update() }
        .onChange(of: roomFinished) { _, _ in update() }
    }

    private func update() {
        let detail = Self.detail(percent: percent, personallyFinished: personallyFinished,
                                 roomFinished: roomFinished, finishedOtherMemberCount: finishedOtherMemberCount)
        viewModel.updateDetail(detail)
        services = RoomListPreviewData.makeServices(for: detail)
    }

    private static func detail(percent: Double, personallyFinished: Bool,
                               roomFinished: Bool, finishedOtherMemberCount: Int) -> RoomDetailDisplayData {
        var detail = RoomDetailPreviewData.detail(for: roomFinished ? .allFinished :
                                                    personallyFinished ? .personallyFinished : .reading)
        if !roomFinished, !personallyFinished,
           let index = detail.members.firstIndex(where: { $0.id == detail.myMemberId }) {
            let member = detail.members[index]
            detail.members[index] = RoomDetailDisplayData.Member(
                id: member.id, userId: member.userId, nickname: member.nickname,
                character: member.character,
                currentPage: Int((Double(detail.pageCount) * percent / 100).rounded()),
                finishedAt: nil
            )
        }
        if !roomFinished {
            let others = Set(detail.members.filter { $0.id != detail.myMemberId }
                .prefix(max(0, finishedOtherMemberCount)).map(\.id))
            detail.members = detail.members.map { member in
                guard others.contains(member.id) else { return member }
                return RoomDetailDisplayData.Member(
                    id: member.id, userId: member.userId, nickname: member.nickname,
                    character: member.character, currentPage: detail.pageCount,
                    finishedAt: detail.startDate.addingTimeInterval(86_400)
                )
            }
        }
        return detail
    }
}

#Preview("방 상세 · 내 진도 10% · 도우 회전", traits: .portrait) {
    RoomReadingProgressPreview(percent: 10)
}

#Preview("방 상세 · 내 진도 30% · 소스 바르기", traits: .portrait) {
    RoomReadingProgressPreview(percent: 30)
}

#Preview("방 상세 · 내 진도 50% · 토핑 올리기", traits: .portrait) {
    RoomReadingProgressPreview(percent: 50)
}

#Preview("방 상세 · 내 진도 70% · 화덕", traits: .portrait) {
    RoomReadingProgressPreview(percent: 70)
}

#Preview("방 상세 · 내 진도 90% · 구운 피자", traits: .portrait) {
    RoomReadingProgressPreview(percent: 90)
}

#Preview("방 상세 · 나만 완독 · 접시 피자", traits: .portrait) {
    RoomReadingProgressPreview(percent: 100, personallyFinished: true)
}

#Preview("방 상세 · 전체 완독 · 피자박스", traits: .portrait) {
    RoomReadingProgressPreview(percent: 100, roomFinished: true)
}

#Preview("방 상세 · 도우 회전 · 가로", traits: .landscapeRight) {
    RoomReadingProgressPreview(percent: 10)
}

#Preview("방 상세 · 3명 완독 · 토핑과 모자", traits: .portrait) {
    RoomReadingProgressPreview(percent: 100, personallyFinished: true, finishedOtherMemberCount: 2)
}
