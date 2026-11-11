import SwiftUI

struct ReadingActiveReader: Identifiable, Equatable {
    let id: String
    let nickname: String
    let color: ParticipantColor
    let currentPage: Int
}

/// 현재 독서 중인 참여자의 캐릭터. 상세 말풍선은 독서 화면 전체의 오버레이에서 표시한다.
struct ReadingActiveReadersView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    let readers: [ReadingActiveReader]
    let selectedID: String?
    let onSelect: (String) -> Void

    static func width(for count: Int) -> CGFloat {
        count == 0 ? 0 : 42 + CGFloat(count - 1) * 32
    }

    var body: some View {
        HStack(spacing: -10) {
            ForEach(readers) { reader in
                if let character = RoomCardCharacter(participantColor: reader.color) {
                    Button { onSelect(reader.id) } label: {
                        Image(character.assetName)
                            .resizable().scaledToFit().frame(width: 30, height: 30)
                            .frame(width: 42, height: 42)
                            .background(Color(reader.color.annotationBackgroundUIColor), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .contentShape(Circle())
                    .anchorPreference(key: ReadingPresenceAnchorKey.self, value: .bounds) { [reader.id: $0] }
                    .accessibilityLabel(voiceOver("reading.presence.currentPage", "\(reader.nickname), 현재 \(reader.currentPage)쪽 읽는 중"))
                    .accessibilityRemoveTraits(.isButton)
                    .accessibilityAddTraits(selectedID == reader.id ? .isSelected : [])
                }
            }
        }
        .fixedSize()
    }
}

struct ReadingPresencePopover: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    let reader: ReadingActiveReader
    var pointerOffset: CGFloat = 0
    let onNavigate: () -> Void

    var body: some View {
        VStack(spacing: -14) {
            Image("reading-presence-pointer")
                .resizable().scaledToFit().frame(width: 20.7314, height: 18.75)
                .frame(width: 29, height: 29, alignment: .top)
                .offset(x: pointerOffset, y: 3)
                .foregroundStyle(Color.surfaceEmphasized)
                .accessibilityHidden(true)
            HStack(spacing: 10) {
                Text(reader.nickname)
                    .font(Font.Pretendard.headline)
                    .foregroundStyle(Color(reader.color.annotationUIColor))
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Text("\(reader.currentPage)쪽").font(Font.Pretendard.caption)
                        .foregroundStyle(Color.textPrimary).monospacedDigit()
                        // 좁은 화면에서도 쪽수가 세로로 줄바꿈되지 않고 한 줄로 보이게 한다
                        .lineLimit(1)
                        .fixedSize()
                        .accessibilityLabel(voiceOver("reading.presence.page", "\(reader.currentPage)쪽"))
                    Button(action: onNavigate) {
                        Image("chevron-right").renderingMode(.template)
                            .resizable().scaledToFit().frame(width: 18, height: 18)
                            .foregroundStyle(Color.iconPrimary)
                            .padding(8).contentShape(Rectangle()).padding(-8)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(voiceOver("reading.presence.goToPage", "\(reader.nickname)님이 읽는 \(reader.currentPage)쪽으로 이동"))
                }
            }
            .padding(16)
            .background(Color.surfaceEmphasized, in: RoundedRectangle(cornerRadius: 16))
        }
        .fixedSize(horizontal: true, vertical: true)
        .shadow(color: .black.opacity(0.15), radius: 10)
    }
}

nonisolated struct ReadingPresenceAnchorKey: PreferenceKey {
    static var defaultValue: [String: Anchor<CGRect>] { [:] }

    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}
