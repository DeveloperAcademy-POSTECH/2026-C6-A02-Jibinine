//
//  RoomCardDisplayData+Detail.swift
//  BookPizza
//
//  Created by kosoobin on 10/20/26.
//

import Foundation

extension RoomCardDisplayData {
    /// 방 상세 표시 정보 → 방 카드 (홈·교환독서 탭 공용)
    /// - 진도율, 내 캐릭터, 버튼 문구는 RoomDetailViewModel의 계산을 그대로 사용
    /// - hasUnreadNotifications: 알림 연결 전까지는 기존 카드 값을 넘겨 유지
    @MainActor
    init(detail: RoomDetailDisplayData, hasUnreadNotifications: Bool = false) {
        let detailViewModel = RoomDetailViewModel(detail: detail)
        self.init(
            id: detail.id,
            name: detail.name,
            bookId: detail.bookId,
            bookTitle: detail.bookTitle,
            bookAuthor: detail.bookAuthor,
            bookSubtitle: detail.bookSubtitle,
            coverImageURL: detail.coverImageURL,
            members: detail.members.map {
                .init(id: $0.userId, nickname: $0.nickname, character: $0.character)
            },
            status: detail.status,
            mode: detail.mode,
            overallProgress: detailViewModel.overallProgress,
            myProgress: detailViewModel.myProgress,
            readButtonTitle: detailViewModel.isMyReadingFinished ? "책 읽기" : "책 이어 읽기",
            myMemberId: detailViewModel.myMember?.userId,
            hasUnreadNotifications: hasUnreadNotifications
        )
    }
}
