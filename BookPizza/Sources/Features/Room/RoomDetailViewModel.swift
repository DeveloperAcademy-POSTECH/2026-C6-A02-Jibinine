//
//  RoomDetailViewModel.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/15/26.
//

import Foundation
import Observation

/// 방 상세의 표시 정보를 보관하고 완독·리뷰 상태, 날짜 문구와 참여자 진도를 구성한다.
@MainActor
@Observable
final class RoomDetailViewModel {
    private(set) var detail: RoomDetailDisplayData
    @ObservationIgnored private var reviewRefreshID = UUID()

    var readingPeriodText: String {
        if isRoomFinished {
            let formatter = DateFormatter()
            formatter.locale = .current
            formatter.calendar = Calendar(identifier: .gregorian)
            formatter.dateFormat = "yyyy/M/d"
            let start = formatter.string(from: detail.startDate)
            guard let endDate = detail.endDate else { return String(localized: "\(start) ~ 종료일 확인 중") }
            if formatter.calendar.isDate(detail.startDate, equalTo: endDate, toGranularity: .year) {
                formatter.dateFormat = "M/d"
            }
            return "\(start)~\(formatter.string(from: endDate))"
        }

        let startDate = detail.startDate.formatted(
            .dateTime.year().month(.wide).day()
        )
        return String(localized: "\(startDate)부터 읽는 중")
    }

    /// VoiceOver로 읽을 기간 문장. 화면 표기("2026/10/25~10/25")는 기호를 그대로 읽어서 말하듯 풀어 쓴다
    /// - 읽는 중: 화면 문구 그대로 ("2026년 11월 1일부터 읽는 중")
    /// - 완독: "2026년 10월 1일부터 10월 25일까지 함께 읽음" / 같은 날이면 "2026년 10월 25일 하루 동안 함께 읽음"
    func readingPeriodAccessibilityText(using voiceOver: VoiceOverLocalization) -> String {
        let locale = voiceOver.locale
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let fullDate = Date.FormatStyle(date: .long, time: .omitted, locale: locale, calendar: calendar)
        let monthDay = Date.FormatStyle(locale: locale, calendar: calendar).month(.wide).day()

        let start = detail.startDate.formatted(fullDate)
        guard isRoomFinished else { return voiceOver("room.detail.period.reading", "\(start)부터 읽는 중") }
        guard let endDate = detail.endDate else {
            return voiceOver("room.detail.period.unknownEnd", "\(start)부터 함께 읽음, 종료일 확인 중")
        }
        if calendar.isDate(detail.startDate, inSameDayAs: endDate) {
            return voiceOver("room.detail.period.singleDay", "\(start) 하루 동안 함께 읽음")
        }
        // 같은 해면 끝나는 날은 연도를 빼고 읽는다 (화면 표기와 같은 규칙)
        let end = calendar.isDate(detail.startDate, equalTo: endDate, toGranularity: .year)
            ? endDate.formatted(monthDay)
            : endDate.formatted(fullDate)
        return voiceOver("room.detail.period.range", "\(start)부터 \(end)까지 함께 읽음")
    }

    var isRoomFinished: Bool { detail.status == .finished }

    var isMyReadingFinished: Bool { myMember?.finishedAt != nil }

    var readButtonTitle: String { isMyReadingFinished ? String(localized: "책 읽기") : String(localized: "책 이어 읽기") }

    var hasReviewedBook: Bool {
        guard let userId = myMember?.userId else { return false }
        return detail.reviews.contains { $0.userId == userId && $0.bookId == detail.bookId }
    }

    var showsReviewButton: Bool { isMyReadingFinished && !hasReviewedBook }

    var showsProgress: Bool { !isRoomFinished }

    /// 대화 작성·댓글 작성 중 더 최근에 활동한 순서로 현재 방의 대화를 최대 3개 표시한다.
    var discussionPreviews: [RoomDiscussionDisplayData] {
        Array(detail.discussions
            .filter { $0.roomId == detail.id }
            .sorted { lhs, rhs in
                let leftDate = max(lhs.createdAt, lhs.lastCommentAt ?? lhs.createdAt)
                let rightDate = max(rhs.createdAt, rhs.lastCommentAt ?? rhs.createdAt)
                return leftDate == rightDate ? lhs.id < rhs.id : leftDate > rightDate
            }
            .prefix(3))
    }

    var myMember: RoomDetailDisplayData.Member? {
        guard let myMemberId = detail.myMemberId else { return nil }
        return detail.members.first { $0.id == myMemberId }
    }

    var myProgress: Double? {
        myMember.flatMap { progress(for: $0) }
    }

    /// 내가 완독했어도 방 전체가 완독하기 전에는 마지막 제작 단계를 유지한다.
    var readingIllustrationStage: RoomReadingIllustrationStage? {
        isMyReadingFinished ? .baked : RoomReadingIllustrationStage(progress: myProgress)
    }

    /// 같은 책을 읽는 참여자들의 개인 진도율 평균. 정보가 없으면 0%로 단정하지 않는다.
    var overallProgress: Double? {
        let values = detail.members.compactMap { progress(for: $0) }
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    func progress(for member: RoomDetailDisplayData.Member) -> Double? {
        // currentPage는 다시 읽던 위치로 바뀔 수 있으므로, 저장된 완독 상태를 우선한다.
        if member.finishedAt != nil { return 1 }
        guard detail.pageCount > 0 else { return nil }
        let value = Double(member.currentPage) / Double(detail.pageCount)
        return min(max(value, 0), 1)
    }

    init(detail: RoomDetailDisplayData) {
        self.detail = detail
    }

    /// 새로 불러온 상세로 교체한다 (당겨서 새로고침·자동 갱신). 진행 중이던 리뷰 조회 결과는 버린다
    func updateDetail(_ detail: RoomDetailDisplayData) {
        reviewRefreshID = UUID()
        self.detail = detail
    }

    /// 참여자 구독으로 받은 최신 참여자 목록에서 진도·완독만 반영한다
    /// - 나간 멤버는 목록에서 뺀다 (나가기에는 알림이 없어서 여기서만 알 수 있음)
    /// - 새 멤버는 닉네임·캐릭터(users 정보)가 필요해서 여기서 추가하지 않는다 → 입장 알림 → 저장소 갱신 경로가 추가
    /// - Returns: 바뀐 게 있으면 true (없으면 화면·저장소를 건드리지 않게)
    @discardableResult
    func applyParticipants(_ participants: [Participant]) -> Bool {
        let latestByUserId = Dictionary(participants.map { ($0.userId, $0) }, uniquingKeysWith: { first, _ in first })
        var members = detail.members
        var changed = false

        let countBefore = members.count
        members.removeAll { latestByUserId[$0.userId] == nil }
        if members.count != countBefore { changed = true }

        for index in members.indices {
            guard let latest = latestByUserId[members[index].userId] else { continue }
            if members[index].currentPage != latest.currentPage || members[index].finishedAt != latest.finishedAt {
                members[index].currentPage = latest.currentPage
                members[index].finishedAt = latest.finishedAt
                changed = true
            }
        }

        guard changed else { return false }
        detail.members = members
        return true
    }

    func applyReview(_ review: Review) {
        guard review.bookId == detail.bookId, review.userId == myMember?.userId else { return }
        // 저장 전 시작된 조회가 늦게 끝나더라도 방금 작성한 리뷰를 덮지 않는다.
        reviewRefreshID = UUID()
        detail.reviews.removeAll { $0.userId == review.userId && $0.bookId == review.bookId }
        detail.reviews.append(review)
    }

    /// 같은 책을 다른 방에서 평가했을 수 있으므로 상세에 다시 들어올 때 리뷰 상태를 갱신한다.
    func refreshReviews(using service: any ReviewService) async {
        let requestID = UUID()
        reviewRefreshID = requestID
        let bookId = detail.bookId
        do {
            let reviews = try await service.fetchReviews(bookId: bookId)
            try Task.checkCancellation()
            guard reviewRefreshID == requestID, detail.bookId == bookId else { return }
            detail.reviews = reviews.filter { $0.bookId == bookId }
        } catch {
            // 표시 중인 상태는 유지한다. 작성 시에는 Service에서 기존 리뷰를 한 번 더 확인한다.
        }
    }

    func updateRoomName(roomId: String, name: String) {
        guard detail.id == roomId else { return }
        detail.name = name
    }

    func updateCharacter(roomId: String, userId: String, character: RoomCardCharacter) {
        guard detail.id == roomId,
              let index = detail.members.firstIndex(where: { $0.userId == userId }) else { return }
        detail.members[index].character = character
    }
}
