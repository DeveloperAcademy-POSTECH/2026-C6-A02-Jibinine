import Foundation

/// 홈의 큐레이션 문구. 책 자체의 소개(summary)와 별도로 관리한다.
nonisolated struct HomeBookRecommendation: Identifiable {
    /// 캐릭터 내에서 사용할 안정적인 식별자. 서버 책 ID가 없는 항목도 유지한다.
    var id: String { title }
    let title: String
    let bookID: String?
    let description: String

    init(_ title: String, bookID: String? = nil, description: String) {
        self.title = title
        self.bookID = bookID
        self.description = description
    }

    /// 표지·서지정보·상세 시트는 실제 카탈로그의 Book을 사용한다.
    /// 로컬 manifest에 ID가 없는 책은 제목으로 연결하되, 없거나 중복이면 임의의 책을 고르지 않는다.
    func resolve(in books: [Book]) -> Book? {
        let visibleBooks = books.filter(\.isVisibleInCatalog)
        if let bookID, let book = visibleBooks.first(where: { $0.id == bookID }) {
            return book
        }
        let matches = visibleBooks.filter { Self.normalized($0.title) == Self.normalized(title) }
        return matches.count == 1 ? matches.first : nil
    }

    private static func normalized(_ title: String) -> String {
        title.precomposedStringWithCanonicalMapping
            .components(separatedBy: .whitespacesAndNewlines)
            .joined()
    }
}

nonisolated struct HomeCharacterContent {
    let title: String
    let subtitle: String
    let speech: String
    let recommendations: [HomeBookRecommendation]
}

nonisolated extension RoomCardCharacter {
    /// 첫 홈 화면에서 왼쪽부터 보이는 순서. 스와이프도 이 순서로 순환한다.
    static let homeDisplayOrder: [Self] = [.tomato, .mushroom, .basil, .olive, .pineapple, .shrimp]

    var homeUnselectedAssetName: String { "home-\(rawValue)" }
    var homeTitleIconAssetName: String { "\(rawValue)-eyeoff" }

    var homeContent: HomeCharacterContent {
        switch self {
        case .tomato:
            HomeCharacterContent(
                title: String(localized: "토미의 따뜻한 한 조각"),
                subtitle: String(localized: "토마토처럼 친숙하고 다정한 토미는 인물과 관계에 먼저 마음이 가는 책을 골라요."),
                speech: String(localized: "넌 누구한테 제일 마음이 갔어?"),
                recommendations: [
                    .init("만년 샤쓰", bookID: "book-1", description: String(localized: "해진 옷을 입고도 친구들부터 웃겨 주는 창남이를 보고 있으면, 내 곁의 다정한 사람에게도 이 이야기를 건네고 싶어져요.")),
                    .init("동백꽃", bookID: "book-32", description: String(localized: "점순이는 감자까지 건네는데 소년은 그 마음을 영 몰라주니, 친구랑 누가 먼저 눈치챘는지 얘기해 봐요.")),
                    .init("로미오와 줄리엣", bookID: "book-44", description: String(localized: "서로 원수인 집안에서 자란 두 사람이 몰래 마음을 나누는 장면을 읽다 보면, 둘만의 밤이 조금만 더 길었으면 싶어요."))
                ]
            )
        case .shrimp:
            HomeCharacterContent(
                title: String(localized: "깡의 톡 튀는 한 조각"),
                subtitle: String(localized: "통통 튀는 행동파 깡은 사건이나 모험을 따라가며 다음 장면을 짐작하고 싶어지는 책을 골라요."),
                speech: String(localized: "잠깐, 다음에 무슨 일이 생길 것 같아?"),
                recommendations: [
                    .init("그들의 형제", bookID: "book-35", description: String(localized: "형이 쌍둥이 동생의 말버릇까지 따라 하기 시작하는데, 그걸로 뭘 꾸미려는지 친구보다 먼저 맞혀 봐요!")),
                    .init("운수 좋은 날", bookID: "book-16", description: String(localized: "비 오는 날 인력거꾼 김 첨지에게 손님이 줄줄이 붙는데, 이 행운이 어디까지 갈지 궁금해서 자꾸 다음 장을 넘기게 돼요.")),
                    .init("피터팬", bookID: "book-42", description: String(localized: "피터 팬을 따라 네버랜드로 날아가면 후크 선장이 기다리고 있으니, 웬디 일행이 이번엔 무슨 수로 해적들을 따돌릴지 같이 따라가 봐요!"))
                ]
            )
        case .pineapple:
            HomeCharacterContent(
                title: String(localized: "파인의 새콤한 한 조각"),
                subtitle: String(localized: "파인애플처럼 뜻밖의 조합을 좋아하는 파인은 해학, 풍자, 낯선 표현으로 평범해 보이던 장면을 다르게 보게 하는 책을 골라요."),
                speech: String(localized: "너도 이 장면이 웃겼어? 어디서?"),
                recommendations: [
                    .init("봄봄", bookID: "book-25", description: String(localized: "점순이 키가 더 커야 혼인할 수 있다며 일만 시키는 장인이라니, 그럴듯한 핑계에 피식 웃다가도 슬슬 얄미워져요.")),
                    .init("태평천하", bookID: "book-13", description: String(localized: "식민지에서도 제 살림이 편하다고 태평천하를 외치는 윤직원 영감을 보고 있으면, 대체 누구한테만 태평한 세상인지 제목부터 다시 보게 돼요.")),
                    .init("최저낙원", bookID: "book-14", description: String(localized: "달빛과 은화가 뒤섞이고 막다른 골목이 뚫려 있다니, 제일 낯설었던 문장을 골라 친구 눈엔 뭐가 보였는지 물어봐요."))
                ]
            )
        case .mushroom:
            HomeCharacterContent(
                title: String(localized: "머쉬의 깊은 한 조각"),
                subtitle: String(localized: "버섯의 깊은 감칠맛처럼, 머쉬는 한 장면에 물음표를 달고 인물의 말과 행동을 곱씹는 책을 골라요."),
                speech: String(localized: "이 사람은 왜 하필 그때 그런 말을 했을까?"),
                recommendations: [
                    .init("날개", bookID: "book-33", description: String(localized: "방 안에서 지내던 화자가 거리로 나서는 순간을 따라가며, 그가 벗어나고 싶었던 게 무엇인지 천천히 짚어 봐요.")),
                    .init("사랑인가", bookID: "book-24", description: String(localized: "미사오가 모습을 보이지 않자 분키치의 기다림이 의심으로 바뀌는데, 어느 문장에서 그 마음이 달라졌는지 친구와 비교해 봐요.")),
                    .init("병상 이후", bookID: "book-3", description: String(localized: "병상에 누운 사람이 옆방 의사의 웃음소리 하나에도 마음이 흔들리는 모습을 보며, 그가 정말 두려워하는 게 무엇인지 들여다봐요."))
                ]
            )
        case .basil:
            HomeCharacterContent(
                title: String(localized: "바질의 향긋한 한 조각"),
                subtitle: String(localized: "향이 남는 바질처럼, 한 줄이나 한 장면을 골라 밑줄 긋고 서로 다르게 읽은 부분을 나누기 좋은 책이에요."),
                speech: String(localized: "너는 어디에 밑줄 그었어?"),
                recommendations: [
                    .init("들", bookID: "book-31", description: String(localized: "초록 들판을 걷는 화자를 따라가다 바람이 느껴지는 문장을 만나면, 거기 잠깐 머물렀다가 그 한 줄을 친구에게 건네 봐요.")),
                    .init("우린 모두 시인", bookID: "book-39", description: String(localized: "윤동주와 정지용의 시를 한 줄씩 옮겨 쓰다 보면, 눈으로 읽을 때는 지나쳤던 말이 손끝에 오래 남아요.")),
                    .init("회", bookID: "book-10", description: String(localized: "붐비는 서울 거리에 옛 시절의 기억이 겹쳐지는 문장을 따라 읽다 보면, 나도 한때 자주 걷던 길을 다시 걸어 보고 싶어져요."))
                ]
            )
        case .olive:
            HomeCharacterContent(
                title: String(localized: "올리의 짭짤한 한 조각"),
                subtitle: String(localized: "맛이 선명한 올리브처럼, 올리는 인물의 선택과 그 선택을 만든 사회적 조건을 두고 할 말이 생기는 책을 골라요."),
                speech: String(localized: "너라면 어떻게 했을까?\n다른 선택이 가능했을까?"),
                recommendations: [
                    .init("도시와 유령", bookID: "book-4", description: String(localized: "화려한 도시 한복판에 하룻밤 누울 곳조차 없는 사람들이 있다면, 누가 그들을 유령처럼 보이지 않게 했는지 같이 생각해 봐요.")),
                    .init("우린 모두 시인", bookID: "book-39", description: String(localized: "같은 시를 읽고 각자의 경험으로 새 시를 써 보면, 내게 위로였던 한 줄이 친구에겐 어떻게 들렸는지 묻게 돼요")),
                    .init("곧, 그 밤이 또 온다", bookID: "book-40", description: String(localized: "소행성을 둘러싼 소문이 걷잡을 수 없이 퍼지는 짧은 이야기를 읽고, 나라면 그 말을 믿었을지, 남에게 옮겼을지 친구와 얘기해 봐요."))
                ]
            )
        }
    }
}
