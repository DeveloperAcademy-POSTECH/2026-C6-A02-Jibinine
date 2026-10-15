//
//  RoomDetailViewModel.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/15/26.
//

import Foundation
import Observation

/// 방 상세의 표시 정보를 보관하고 날짜 문구를 구성한다.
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

    // TODO: Service 연결 시 방 ID로 조회한 방·책 정보를 표시 데이터로 변환해 주입한다.
    init(detail: RoomDetailDisplayData) {
        self.detail = detail
    }
}
