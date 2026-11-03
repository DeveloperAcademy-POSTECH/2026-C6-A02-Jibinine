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

    // 같은 조회에서 파생된 async let·TaskGroup도 호출 탭과 요청 번호를 이어받는다.
    // 전역 변수처럼 덮어쓰지 않으므로, 두 탭이 동시에 조회해도 측정 출처가 섞이지 않는다.
    @TaskLocal static var loadingContext = "app"
    // 콘솔의 t는 첫 진단 로그 이후의 경과 시간이며, 앱 프로세스 시작 시각은 아니다.
    private static let loadingStartedAt = ContinuousClock.now

    /// 호출자의 액터를 유지하면서 측정한다. 로딩 동작·반환값·오류·취소 정책은 바꾸지 않는다.
    /// completed는 작업이 반환했다는 뜻이다. 내부에서 처리한 오류는 별도 상태 이벤트로 확인한다.
    /// Fetch 구간의 시작 횟수는 Service 호출 횟수이며, 실제 Firestore 문서 읽기 횟수와는 다르다.
    static func measureLoading<Value>(
        _ name: StaticString,
        isolation: isolated (any Actor)? = #isolation,
        operation: () async throws -> Value
    ) async rethrows -> Value {
        let context = loadingContext
        let id = signposter.makeSignpostID()
        let interval = signposter.beginInterval(name, id: id, "\(context, privacy: .public)")
        let startedAt = ContinuousClock.now
        var outcome = "completed"
        #if DEBUG
        print("[Loading] t=\(milliseconds(since: loadingStartedAt))ms begin \(name) id=\(id.rawValue) \(context)")
        #endif

        defer {
            let result = Task.isCancelled ? "cancelled" : outcome
            signposter.endInterval(name, interval, "\(context, privacy: .public) result=\(result, privacy: .public)")
            #if DEBUG
            print("[Loading] t=\(milliseconds(since: loadingStartedAt))ms end \(name) id=\(id.rawValue) duration=\(milliseconds(since: startedAt))ms result=\(result) \(context)")
            #endif
        }

        do {
            return try await operation()
        } catch {
            outcome = error is CancellationError ? "cancelled" : "failed"
            throw error
        }
    }

    /// 화면 등장·상태 변경 이벤트. 실제 렌더링 완료가 아닌 SwiftUI 생명주기의 시각이다.
    static func loadingEvent(_ name: StaticString, detail: String = "") {
        let context = loadingContext
        signposter.emitEvent(name, "\(context, privacy: .public) \(detail, privacy: .public)")
        #if DEBUG
        print("[Loading] t=\(milliseconds(since: loadingStartedAt))ms event \(name) \(context) \(detail)")
        #endif
    }

    private static func milliseconds(since start: ContinuousClock.Instant) -> Int64 {
        let duration = start.duration(to: .now).components
        return duration.seconds * 1_000 + duration.attoseconds / 1_000_000_000_000_000
    }
}
