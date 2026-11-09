import Foundation
import UIKit

/// 이어읽기 안내가 끝나기 전에 본문 초점이 안내를 끊지 않도록 완료 알림을 기다린다.
@MainActor
final class ReadingVoiceOverAnnouncement {
    private var continuation: CheckedContinuation<Bool, Never>?
    private var observer: NSObjectProtocol?
    private var timeout: Task<Void, Never>?

    func speak(_ text: String, while isCurrent: @escaping @MainActor () -> Bool) async -> Bool {
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                guard !Task.isCancelled, UIAccessibility.isVoiceOverRunning, isCurrent() else {
                    continuation.resume(returning: false)
                    return
                }
                self.continuation = continuation
                observer = NotificationCenter.default.addObserver(
                    forName: UIAccessibility.announcementDidFinishNotification, object: nil, queue: .main
                ) { [weak self] notification in
                    let spoken = notification.userInfo?[UIAccessibility.announcementStringValueUserInfoKey] as? String
                    let succeeded = notification.userInfo?[UIAccessibility.announcementWasSuccessfulUserInfoKey] as? Bool ?? false
                    Task { @MainActor [weak self] in
                        guard spoken == text else { return }
                        self?.finish(succeeded)
                    }
                }
                timeout = Task { @MainActor [weak self] in
                    for _ in 0..<120 {
                        do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
                        guard UIAccessibility.isVoiceOverRunning, isCurrent() else {
                            self?.finish(false)
                            return
                        }
                    }
                    self?.finish(false)
                }
                UIAccessibility.post(notification: .announcement, argument: text)
            }
        } onCancel: { [weak self] in
            Task { @MainActor [weak self] in self?.finish(false) }
        }
    }

    private func finish(_ succeeded: Bool) {
        guard let continuation else { return }
        self.continuation = nil
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        timeout?.cancel()
        timeout = nil
        continuation.resume(returning: succeeded)
    }
}
