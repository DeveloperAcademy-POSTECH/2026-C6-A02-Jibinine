import SwiftUI

/// 기본은 화면 재진입마다 5회 재생한다. repeatCount가 nil이면 계속 반복한다.
/// 화면 이탈·백그라운드·동작 줄이기 상태에서는 프레임 갱신을 중단한다.
struct RoomIllustrationTimeline<Content: View>: View {
    let cycleDuration: TimeInterval
    var minimumInterval: TimeInterval = 1 / 30
    var isPlaying = true
    var repeatCount: Int? = 5
    @ViewBuilder let content: (TimeInterval, Bool) -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false
    @State private var clock = IllustrationPlaybackClock()

    private var enabled: Bool { visible && isPlaying && !reduceMotion && scenePhase == .active }
    private var limit: TimeInterval {
        guard let repeatCount else { return .infinity }
        return max(0.05, cycleDuration) * Double(max(repeatCount, 1))
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: minimumInterval,
                                paused: !enabled || clock.finished)) { context in
            let elapsed = min(limit, clock.elapsed(at: context.date))
            let completed = elapsed >= limit
            content(elapsed, reduceMotion || completed || clock.finished)
                .onChange(of: completed) { _, completed in
                    if completed { clock.finish(at: limit) }
                }
        }
        .onAppear {
            visible = true
            clock.reset(at: Date(), running: isPlaying && !reduceMotion && scenePhase == .active)
        }
        .onDisappear {
            clock.pause(at: Date())
            visible = false
        }
        .onChange(of: enabled) { _, enabled in
            if enabled { clock.resume(at: Date()) }
            else { clock.pause(at: Date()) }
        }
        .onChange(of: repeatCount) { _, _ in
            clock.reset(at: Date(), running: enabled)
        }
    }
}

/// 시간 계산을 분리해 일시 정지·복귀·재진입을 동일한 규칙으로 처리한다.
struct IllustrationPlaybackClock {
    private var startedAt: Date?
    private var heldTime: TimeInterval = 0
    private(set) var finished = false

    func elapsed(at date: Date) -> TimeInterval {
        heldTime + (startedAt.map { max(0, date.timeIntervalSince($0)) } ?? 0)
    }

    mutating func reset(at date: Date, running: Bool) {
        heldTime = 0
        finished = false
        startedAt = running ? date : nil
    }

    mutating func pause(at date: Date) {
        heldTime = elapsed(at: date)
        startedAt = nil
    }

    mutating func resume(at date: Date) {
        guard !finished, startedAt == nil else { return }
        startedAt = date
    }

    mutating func finish(at duration: TimeInterval) {
        heldTime = duration
        startedAt = nil
        finished = true
    }
}
