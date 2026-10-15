//
//  RoomListPreviewData.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/12/26.
//

/// 목록 Preview에서만 사용하는 카드 데이터. 각 방 ID는 서로 달라야 한다.
enum RoomListPreviewData {
    static let cards: [RoomCardDisplayData] = [
        RoomCardPreviewData.reading,
        RoomCardPreviewData.finished,
        longTitle
    ]

    private static let longTitle: RoomCardDisplayData = {
        let card = RoomCardPreviewData.longTitle
        return RoomCardDisplayData(
            id: "room-preview-long-title",
            name: card.name,
            bookTitle: card.bookTitle,
            bookSubtitle: card.bookSubtitle,
            coverImageURL: card.coverImageURL,
            members: card.members,
            status: card.status,
            overallProgress: card.overallProgress,
            myProgress: card.myProgress,
            readButtonTitle: card.readButtonTitle,
            myMemberId: card.myMemberId,
            hasUnreadNotifications: card.hasUnreadNotifications
        )
    }()
}
