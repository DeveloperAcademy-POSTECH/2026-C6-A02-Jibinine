import SwiftUI

/// 제목 띠의 색을 연하게 사용하고, 그림을 가장자리에서 잘라 채운 공통 일러스트.
struct BookCoverArtworkView: View {
    let bookID: String
    let title: String
    let tint: Color

    var body: some View {
        let entry = BookCoverArtwork.entry(bookID: bookID, title: title)
        GeometryReader { geometry in
            let size = geometry.size
            ZStack {
                Color.white
                tint.opacity(0.3)
                ForEach(entry.motifs.indices, id: \.self) { index in
                    let placement = entry.layout.placement(at: index)
                    tint
                        .frame(width: size.width * placement.width,
                               height: size.height * placement.height)
                        .mask {
                            // 흰 눈·빈 선은 투명하게 남기고 검은 그림에만 띠 색을 입힌다.
                            Image("book-cover-" + entry.motifs[index].rawValue)
                                .renderingMode(.original)
                                .resizable().scaledToFit()
                                // 투명 배경까지 반전되어 네모 마스크가 되지 않도록 흰색에 먼저 합성한다.
                                .background(.white)
                                .compositingGroup()
                                .colorInvert()
                                .luminanceToAlpha()
                        }
                        .opacity(entry.layout == .enclosed && index == 0 ? 0.16 : 0.2)
                        .rotationEffect(.degrees(placement.rotation))
                        .position(x: size.width * placement.x, y: size.height * placement.y)
                }
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        }
        .accessibilityHidden(true)
    }
}

nonisolated enum BookCoverArtwork {
    enum Motif: String { case person, house, foot, leaf, heart, coin, bubble, fire }
    struct Entry: Identifiable {
        let id: String
        let title: String
        let motifs: [Motif]
        let layout: Layout
    }
    struct Placement {
        let x: Double, y: Double, width: Double, height: Double
        var rotation: Double = 0
    }
    enum Layout {
        case single, paired, separated, offering, above, enclosed, departing, divided

        func placement(at index: Int) -> Placement {
            switch self {
            case .single: Placement(x: 0.50, y: 0.62, width: 1.00, height: 1.50)
            case .paired:
                Placement(x: index == 0 ? 0.20 : 0.84, y: index == 0 ? 0.60 : 0.42,
                          width: 0.68, height: 1.32)
            case .separated:
                Placement(x: index == 0 ? 0.08 : 0.95, y: index == 0 ? 0.72 : 0.28,
                          width: 0.66, height: 1.20)
            case .offering:
                index == 0 ? Placement(x: 0.24, y: 0.78, width: 0.78, height: 1.50)
                    : Placement(x: 0.76, y: 0.28, width: 0.68, height: 1.22)
            case .above:
                index == 0 ? Placement(x: 0.42, y: 0.90, width: 1.05, height: 1.65)
                    : Placement(x: 0.85, y: 0.10, width: 0.75, height: 1.25)
            case .enclosed:
                index == 0 ? Placement(x: 0.45, y: 0.52, width: 1.24, height: 2.00)
                    : Placement(x: 0.74, y: 0.70, width: 0.47, height: 0.90)
            case .departing:
                index == 0 ? Placement(x: 0.22, y: 0.73, width: 0.90, height: 1.60)
                    : Placement(x: 0.83, y: 0.14, width: 0.62, height: 1.22, rotation: 20)
            case .divided:
                index == 0 ? Placement(x: 0.20, y: 0.66, width: 0.90, height: 1.55)
                    : Placement(x: 0.85, y: 0.19, width: 0.65, height: 1.25)
            }
        }
    }

    private static func key(_ title: String) -> String {
        title.filter { !$0.isWhitespace && $0 != "·" }
    }
    static func entry(bookID: String, title: String) -> Entry {
        byTitle[key(title)] ?? byID[bookID]
            ?? Entry(id: bookID, title: title, motifs: [.leaf], layout: .single)
    }
    private static let byTitle = Dictionary(uniqueKeysWithValues: entries.map { (key($0.title), $0) })
    private static let byID = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })

    // 줄거리에서 고른 소재와 배치는 고정한다. 다시 진입하거나 정렬해도 변하지 않는다.
    static let entries: [Entry] = [
        Entry(id: "book-1", title: "만년 샤쓰", motifs: [.person, .heart], layout: .offering),
        Entry(id: "book-2", title: "사호 일단", motifs: [.house], layout: .single),
        Entry(id: "book-3", title: "병상 이후", motifs: [.person, .bubble], layout: .above),
        Entry(id: "book-4", title: "도시와 유령", motifs: [.house, .person], layout: .separated),
        Entry(id: "book-5", title: "민족의 죄인", motifs: [.person, .bubble], layout: .paired),
        Entry(id: "book-6", title: "여수", motifs: [.foot, .bubble], layout: .divided),
        Entry(id: "book-7", title: "일설 춘향전", motifs: [.person, .heart], layout: .separated),
        Entry(id: "book-8", title: "미정고", motifs: [.person, .foot], layout: .paired),
        Entry(id: "book-9", title: "미치광이", motifs: [.person, .coin], layout: .separated),
        Entry(id: "book-10", title: "회", motifs: [.person, .bubble], layout: .divided),
        Entry(id: "book-11", title: "환희", motifs: [.heart, .heart], layout: .paired),
        Entry(id: "book-12", title: "향수", motifs: [.house, .foot], layout: .separated),
        Entry(id: "book-13", title: "태평천하", motifs: [.house, .coin], layout: .above),
        Entry(id: "book-14", title: "최저낙원", motifs: [.house, .coin], layout: .divided),
        Entry(id: "book-15", title: "종로의 주민", motifs: [.house, .person], layout: .above),
        Entry(id: "book-16", title: "운수 좋은 날", motifs: [.foot, .coin], layout: .divided),
        Entry(id: "book-17", title: "약령기", motifs: [.person, .leaf], layout: .paired),
        Entry(id: "book-18", title: "십삼원", motifs: [.coin, .house], layout: .offering),
        Entry(id: "book-19", title: "슬픈 이야기", motifs: [.bubble, .bubble], layout: .separated),
        Entry(id: "book-20", title: "순정", motifs: [.person, .heart], layout: .paired),
        Entry(id: "book-21", title: "선풍시대", motifs: [.person, .fire], layout: .paired),
        Entry(id: "book-22", title: "선도자", motifs: [.person, .foot], layout: .departing),
        Entry(id: "book-23", title: "상록수", motifs: [.leaf, .bubble], layout: .above),
        Entry(id: "book-24", title: "사랑인가", motifs: [.heart, .person], layout: .enclosed),
        Entry(id: "book-25", title: "봄 · 봄", motifs: [.house, .heart], layout: .separated),
        Entry(id: "book-26", title: "보석반지", motifs: [.heart, .coin], layout: .divided),
        Entry(id: "book-27", title: "반점", motifs: [.person, .person], layout: .enclosed),
        Entry(id: "book-28", title: "무정", motifs: [.person, .bubble], layout: .offering),
        Entry(id: "book-29", title: "무정 (단편)", motifs: [.house, .heart], layout: .divided),
        Entry(id: "book-30", title: "매월", motifs: [.house, .person], layout: .divided),
        Entry(id: "book-31", title: "들", motifs: [.leaf, .foot], layout: .paired),
        Entry(id: "book-32", title: "동백꽃", motifs: [.leaf, .heart], layout: .paired),
        Entry(id: "book-33", title: "날개", motifs: [.house, .foot], layout: .departing),
        Entry(id: "book-34", title: "기아", motifs: [.house, .coin], layout: .separated),
        Entry(id: "book-35", title: "그들의 형제", motifs: [.person, .person], layout: .paired),
        Entry(id: "book-36", title: "광염 소나타", motifs: [.bubble, .fire], layout: .paired),
        Entry(id: "book-37", title: "개척자", motifs: [.bubble, .foot], layout: .departing),
        Entry(id: "book-38", title: "감자", motifs: [.person, .coin], layout: .divided),
    ]
}
