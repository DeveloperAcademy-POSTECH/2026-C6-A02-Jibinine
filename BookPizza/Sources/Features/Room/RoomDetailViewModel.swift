//
//  RoomDetailViewModel.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/15/26.
//

import Foundation
import Observation

/// 방 상세의 표시 정보를 보관하고 날짜 문구와 참여자 진도를 구성한다.
@MainActor
@Observable
final class RoomDetailViewModel {
    private(set) var detail: RoomDetailDisplayData

    var readingPeriodText: String {
        let startDate = detail.startDate.formatted(
            .dateTime.year().month(.wide).day().locale(Locale(identifier: "ko_KR"))
        )
        return "\(startDate)부터 읽는 중"
    }

    var myMember: RoomDetailDisplayData.Member? {
        guard let myMemberId = detail.myMemberId else { return nil }
        return detail.members.first { $0.id == myMemberId }
    }

    var myProgress: Double? {
        myMember.flatMap { progress(for: $0) }
    }

    /// 같은 책을 읽는 참여자들의 개인 진도율 평균. 정보가 없으면 0%로 단정하지 않는다.
    var overallProgress: Double? {
        let values = detail.members.compactMap { progress(for: $0) }
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    func progress(for member: RoomDetailDisplayData.Member) -> Double? {
        guard detail.pageCount > 0 else { return nil }
        let value = Double(member.currentPage) / Double(detail.pageCount)
        return min(max(value, 0), 1)
    }

    // TODO: Service 연결 시 방 ID로 조회한 방·책 정보를 표시 데이터로 변환해 주입한다.
    init(detail: RoomDetailDisplayData) {
        self.detail = detail
    }
}
