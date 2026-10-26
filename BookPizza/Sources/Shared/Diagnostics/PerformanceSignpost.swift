//
//  PerformanceSignpost.swift
//  BookPizza
//
//  Created by kosoobin on 10/26/26.
//

import os

/// Instruments의 Points of Interest 트랙에 구간(시작~끝)을 표시하기 위한 signposter
/// - 서버 응답을 기다리는 시간은 CPU를 쓰지 않아 Time Profiler에 잘 안 보이므로, 코드에 직접 표시를 심어 측정한다
/// - 사용: let state = PerformanceSignpost.signposter.beginInterval("이름") → endInterval("이름", state)
/// - 표시만 남기는 가벼운 기록이라 Instruments로 기록 중이 아닐 때는 거의 비용이 없다
nonisolated enum PerformanceSignpost {
    // OSSignposter : 특정 작업의 duration 측정하기
    //
    static let signposter = OSSignposter(
        logHandle: OSLog(subsystem: "com.jibin.BookPizza", category: .pointsOfInterest)
    )
}
