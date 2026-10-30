import Foundation
import UIKit
import UserNotifications
import FirebaseAuth
import FirebaseCore
import FirebaseMessaging
import OSLog

/// 로그인 계정과 기기의 푸시 수신 주소를 연결한다. 알림 생성·발송은 서버가 담당한다.
@MainActor
final class DiscussionPushService: NSObject {
    static let shared = DiscussionPushService()

    let roomJoinRouter = RoomJoinPushRouter()

    private let logger = Logger(subsystem: "com.jibin.BookPizza", category: "DiscussionPush")
    private let registrationKey = "discussionPushRegistration"
    private var configured = false
    private var desiredUser: AppUser?
    private var installationID: String?
    private var requestedAPNs = false
    private var requestedMessaging = false
    private var messagingRegistered = false
    private var signingOutUserID: String?
    private var revision = 0
    private var syncTask: Task<Void, Never>?

    private struct Registration: Codable {
        let userID: String
        let installationID: String
    }

    private var savedRegistration: Registration? {
        get {
            guard let data = UserDefaults.standard.data(forKey: registrationKey) else { return nil }
            return try? JSONDecoder().decode(Registration.self, from: data)
        }
        set {
            if let newValue, let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: registrationKey)
            } else {
                UserDefaults.standard.removeObject(forKey: registrationKey)
            }
        }
    }

    /// FirebaseApp.configure() 다음에 한 번 호출한다. 이 단계에서는 권한 창을 띄우지 않는다.
    func configure() {
        guard !configured else { return }
        configured = true
        Messaging.messaging().isAutoInitEnabled = false
        Messaging.messaging().delegate = self
        UNUserNotificationCenter.current().delegate = self
    }

    /// currentUser는 로그인·프로필 설정이 끝난 경우에만 존재한다.
    /// 앱 알림 설정이 바뀌거나 앱이 다시 활성화됐을 때도 같은 경로로 동기화한다.
    func updateUser(_ user: AppUser?) {
        // 해제 도중 scenePhase가 active로 바뀌어도 아직 남아 있는 이전 프로필로 재등록하지 않는다.
        if let user, user.id == signingOutUserID { return }
        signingOutUserID = nil
        desiredUser = user
        enqueueSync()
    }

    func didRegisterAPNsToken(_ token: Data) {
        Messaging.messaging().apnsToken = token
        enqueueSync()
    }

    func didFailToRegisterAPNs() {
        requestedAPNs = false
        logger.error("APNs 기기 등록 실패. Push capability와 서명 설정을 확인해주세요.")
    }

    // 등록 요청을 순서대로 처리한다. 로그아웃 중 도착한 예전 콜백이 다시 등록하지 않도록
    // revision(요청 번호)이 최신인 작업만 실행하며, 이미 전송한 작업은 완료를 기다린다.
    private func enqueueSync() {
        guard configured else { return }
        revision += 1
        let expectedRevision = revision
        let previous = syncTask
        syncTask = Task { [weak self] in
            await previous?.value
            guard let self, self.revision == expectedRevision else { return }
            do {
                try await self.synchronize(expectedRevision: expectedRevision)
            } catch {
                self.logger.error("푸시 수신 정보 동기화 실패. 다음 활성화 시 다시 시도합니다.")
            }
        }
    }

    private func synchronize(expectedRevision: Int) async throws {
        guard let user = desiredUser, Auth.auth().currentUser?.uid == user.id,
              user.isNotificationEnabled else {
            try await removeRegistration()
            return
        }
        let center = UNUserNotificationCenter.current()
        var settings = await center.notificationSettings()
        guard revision == expectedRevision else { return }
        if settings.authorizationStatus == .notDetermined {
            _ = try await center.requestAuthorization(options: [.alert, .sound])
            settings = await center.notificationSettings()
        }
        guard revision == expectedRevision else { return }
        guard [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus) else {
            try await removeRegistration()
            return
        }
        if !requestedAPNs {
            requestedAPNs = true
            UIApplication.shared.registerForRemoteNotifications()
        }
        guard Messaging.messaging().apnsToken != nil else { return }
        if !messagingRegistered {
            // 결과 수신 주소는 MessagingDelegate로 전달된다.
            try await registerMessaging()
            messagingRegistered = true
        }
        guard revision == expectedRevision, let installationID else { return }
        if let saved = savedRegistration, saved.userID == user.id,
           saved.installationID != installationID {
            _ = try await updateDevice(operation: "unregister", registration: saved)
        }
        guard revision == expectedRevision, Auth.auth().currentUser?.uid == user.id else { return }
        let registration = Registration(userID: user.id, installationID: installationID)
        let registered = try await updateDevice(operation: "register", registration: registration)
        // 전송 중 로그아웃 요청이 들어와도, 뒤따르는 해제 작업이 지울 주소는 기억해둔다.
        if registered { savedRegistration = registration }
    }

    /// Auth의 로그아웃/탈퇴 전에 호출한다. ID 토큰이 유효할 때 서버의 연결부터 해제한다.
    /// 푸시 서버 오류가 기존 인증 동작을 막지는 않으며 FCM 쪽 등록 해제도 시도한다.
    func unregisterForCurrentAccount() async {
        roomJoinRouter.clear()
        guard configured else { return }
        signingOutUserID = Auth.auth().currentUser?.uid
        desiredUser = nil
        revision += 1
        let previous = syncTask
        let removal = Task { [weak self] in
            await previous?.value
            guard let self else { return }
            do { try await self.removeRegistration() }
            catch { self.logger.error("푸시 수신 정보 해제 실패. 기기 등록 해제를 다시 시도합니다.") }
        }
        syncTask = removal
        await removal.value
    }

    private func removeRegistration() async throws {
        var removalError: Error?
        if let saved = savedRegistration, Auth.auth().currentUser?.uid == saved.userID {
            do {
                _ = try await updateDevice(operation: "unregister", registration: saved)
                savedRegistration = nil
            } catch { removalError = error }
        }
        if requestedMessaging || installationID != nil || savedRegistration != nil {
            do {
                try await unregisterMessaging()
                installationID = nil
                requestedMessaging = false
                messagingRegistered = false
                savedRegistration = nil
            } catch { removalError = error }
        }
        if let removalError { throw removalError }
    }

    private func registerMessaging() async throws {
        requestedMessaging = true
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            Messaging.messaging().register { error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume() }
            }
        }
    }

    private func unregisterMessaging() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            Messaging.messaging().unregister { error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume() }
            }
        }
    }

    private func updateDevice(operation: String, registration: Registration) async throws -> Bool {
        guard let user = Auth.auth().currentUser, user.uid == registration.userID,
              let projectID = FirebaseApp.app()?.options.projectID,
              let url = URL(string: "https://asia-northeast3-\(projectID).cloudfunctions.net/updatePushDevice")
        else { throw URLError(.userAuthenticationRequired) }
        let idToken = try await user.getIDToken()
        guard Auth.auth().currentUser?.uid == registration.userID else {
            throw URLError(.userAuthenticationRequired)
        }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "operation": operation, "installationId": registration.installationID,
        ])
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse, response.statusCode == 200,
              let result = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let registered = result["registered"] as? Bool else { throw URLError(.badServerResponse) }
        return registered
    }
}

extension DiscussionPushService: MessagingDelegate, UNUserNotificationCenterDelegate {
    nonisolated func messaging(_ messaging: Messaging, didReceiveRegistration installationID: String?) {
        Task { @MainActor [weak self] in
            guard let self, let installationID, self.desiredUser?.isNotificationEnabled == true else { return }
            self.installationID = installationID
            self.enqueueSync()
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        // 배너를 지우는 동작은 이동 요청으로 취급하지 않는다.
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let request = RoomJoinPushRequest(userInfo: response.notification.request.content.userInfo) else {
            completionHandler()
            return
        }
        Task { @MainActor [weak self] in
            // 앱이 막 실행되어 로그인·메인 탭이 준비되지 않았어도 요청은 보관한다.
            self?.roomJoinRouter.receive(request)
            completionHandler()
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let recipientID = notification.request.content.userInfo["recipientId"] as? String
        Task { @MainActor [weak self] in
            let enabled = self?.desiredUser?.isNotificationEnabled == true
            let matchesAccount = recipientID != nil && recipientID == self?.desiredUser?.id &&
                recipientID == Auth.auth().currentUser?.uid
            completionHandler(enabled && matchesAccount ? [.banner, .sound] : [])
        }
    }
}
