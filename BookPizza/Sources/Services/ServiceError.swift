//
//  ServiceError.swift
//  BookPizza
//
//  Created by kosoobin on 10/5/26.
//

import Foundation

/// Service 공통 에러
nonisolated enum ServiceError: Error {
    /// 요청한 데이터가 없음
    case notFound
    /// 방 인원이 가득 참 (Room.maxMembers)
    case roomFull
    /// 같은 방에서 이미 다른 사람이 고른 색
    case colorAlreadyTaken
    /// 이미 참여 중인 방
    case alreadyJoined
}
