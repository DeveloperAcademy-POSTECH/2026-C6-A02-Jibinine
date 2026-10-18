//
//  RoomSettingsViewModel.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/17/26.
//

import Foundation
import Observation

/// 방 설정의 입력 검증·이름 저장과 작업 결과 안내를 관리한다.
@MainActor
@Observable
final class RoomSettingsViewModel {
    struct Feedback: Identifiable {
        let id = UUID()
        let message: String
    }

    let roomId: String
    let inviteCode: String?
    let myCharacter: RoomCardCharacter?
    var roomName: String {
        didSet { saveErrorMessage = nil }
    }
    private(set) var isSavingRoomName = false
    private(set) var feedback: Feedback?

    private var savedRoomName: String
    private var saveErrorMessage: String?
    private let roomService: any RoomService

    var roomNameErrorMessage: String? {
        if normalizedRoomName.isEmpty { return "방 이름을 입력해 주세요." }
        return saveErrorMessage
    }

    var canSaveRoomName: Bool {
        !isSavingRoomName && !normalizedRoomName.isEmpty && normalizedRoomName != savedRoomName
    }

    private var normalizedRoomName: String {
        roomName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    init(
        roomId: String,
        roomName: String,
        inviteCode: String?,
        myCharacter: RoomCardCharacter?,
        roomService: any RoomService
    ) {
        self.roomId = roomId
        self.roomName = roomName
        self.inviteCode = inviteCode.flatMap {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0
        }
        self.myCharacter = myCharacter
        self.savedRoomName = roomName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.roomService = roomService
    }

    /// 저장에 성공한 이름만 호출부에 전달한다. 방장 여부와 관계없이 동일하게 동작한다.
    func saveRoomName() async -> String? {
        guard canSaveRoomName else { return nil }

        let submittedDraft = roomName
        let name = normalizedRoomName
        isSavingRoomName = true
        saveErrorMessage = nil
        defer { isSavingRoomName = false }

        do {
            try await roomService.updateRoomName(roomId: roomId, name: name)
            savedRoomName = name
            if roomName == submittedDraft { roomName = name }
            feedback = Feedback(message: "방 이름이 수정되었어요.")
            return name
        } catch {
            if let serviceError = error as? ServiceError, serviceError == .notFound {
                saveErrorMessage = "방을 찾을 수 없어요. 목록에서 방 상태를 확인해 주세요."
            } else {
                saveErrorMessage = "방 이름을 저장하지 못했어요. 잠시 후 다시 시도해 주세요."
            }
            return nil
        }
    }

    /// 코드 생성·검증은 담당 화면에서 처리하며 여기서는 전달받은 값만 복사한다.
    func copyInviteCode(using copy: (String) -> Void) {
        guard let inviteCode else { return }
        copy(inviteCode)
        feedback = Feedback(message: "복사되었습니다.")
    }

    func dismissFeedback(id: Feedback.ID) {
        guard feedback?.id == id else { return }
        feedback = nil
    }
}
