//
//  RoomSettingsViewModel.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/17/26.
//

import Foundation
import Observation

/// 방 설정의 입력 검증·이름 저장·토핑 변경 연결과 작업 결과 안내를 관리한다.
@MainActor
@Observable
final class RoomSettingsViewModel {
    nonisolated enum Message: Equatable {
        case nameSaved
        case roomMissing
        case nameSaveFailed
        case nameRequired
        case codeCopied
        case toppingUnavailable
        case toppingUpdateUnavailable
        case toppingChanged
        case participationUnavailable
        case participationMissing
        case leaveFailed

        private var resource: LocalizedStringResource {
            switch self {
            case .nameSaved:
                LocalizedStringResource("room.settings.message.nameSaved", defaultValue: "방 이름이 수정되었어요.", table: "VoiceOver")
            case .roomMissing:
                LocalizedStringResource("room.settings.message.roomMissing", defaultValue: "방을 찾을 수 없어요. 목록에서 방 상태를 확인해 주세요.", table: "VoiceOver")
            case .nameSaveFailed:
                LocalizedStringResource("room.settings.message.nameSaveFailed", defaultValue: "방 이름을 저장하지 못했어요. 잠시 후 다시 시도해 주세요.", table: "VoiceOver")
            case .nameRequired:
                LocalizedStringResource("room.settings.message.nameRequired", defaultValue: "방 이름을 입력해 주세요.", table: "VoiceOver")
            case .codeCopied:
                LocalizedStringResource("room.settings.message.codeCopied", defaultValue: "복사되었습니다.", table: "VoiceOver")
            case .toppingUnavailable:
                LocalizedStringResource("room.settings.message.toppingUnavailable", defaultValue: "참여자와 토핑 정보를 확인할 수 없어요. 방을 다시 열어 주세요.", table: "VoiceOver")
            case .toppingUpdateUnavailable:
                LocalizedStringResource("room.settings.message.toppingUpdateUnavailable", defaultValue: "변경한 토핑 정보를 확인할 수 없어요. 방을 다시 열어 주세요.", table: "VoiceOver")
            case .toppingChanged:
                LocalizedStringResource("room.settings.message.toppingChanged", defaultValue: "토핑이 변경되었어요.", table: "VoiceOver")
            case .participationUnavailable:
                LocalizedStringResource("room.settings.message.participationUnavailable", defaultValue: "참여 정보를 확인할 수 없어요. 방을 다시 열어 주세요.", table: "VoiceOver")
            case .participationMissing:
                LocalizedStringResource("room.settings.message.participationMissing", defaultValue: "방 참여 정보를 찾을 수 없어요. 목록에서 방 상태를 확인해 주세요.", table: "VoiceOver")
            case .leaveFailed:
                LocalizedStringResource("room.settings.message.leaveFailed", defaultValue: "방에서 나가지 못했어요. 잠시 후 다시 시도해 주세요.", table: "VoiceOver")
            }
        }

        var text: String {
            VoiceOverLocalization.string(resource)
        }

        func accessibilityText(using voiceOver: VoiceOverLocalization) -> String {
            voiceOver(resource)
        }
    }

    struct Feedback: Identifiable {
        let id = UUID()
        let message: Message
    }

    let roomId: String
    let mode: RoomMode
    let inviteCode: String?
    private(set) var myCharacter: RoomCardCharacter?
    var roomName: String {
        didSet { saveErrorMessage = nil }
    }
    private(set) var isSavingRoomName = false
    /// 방 이름을 최대 글자 수보다 길게 입력하려고 했는지 (입력칸 테두리와 안내 문구 표시용)
    /// - 넘겨 입력하면 켜지고, 글자를 지워 최대 글자 수보다 짧아지면 꺼진다
    private(set) var isRoomNameOverLimit = false
    private(set) var feedback: Feedback?
    private(set) var isLeavingRoom = false
    private(set) var hasLeftRoom = false
    private(set) var leaveErrorMessage: Message?
    private(set) var toppingErrorMessage: Message?

    private var savedRoomName: String
    private var saveErrorMessage: Message?
    private let roomService: any RoomService
    private let currentUserId: String?
    private let participantCount: Int?

    var isBusy: Bool { isSavingRoomName || isLeavingRoom }

    var roomNameErrorMessage: Message? {
        if normalizedRoomName.isEmpty { return .nameRequired }
        return saveErrorMessage
    }

    /// 최대 글자 수를 넘긴 방 이름을 잘라내고, 안내 표시 여부를 갱신한다
    /// - didSet에서 자르면 값이 이전과 같아져 입력칸이 다시 그려지지 않고 넘친 글자가 화면에 남는다
    /// - 그래서 입력칸이 넘친 값을 먼저 받은 뒤, View의 onChange에서 부른다
    func limitRoomNameLength() {
        let maximumLength = RoomCreationViewModel.maximumRoomNameLength
        if roomName.count > maximumLength {
            isRoomNameOverLimit = true
            roomName = String(roomName.prefix(maximumLength))
        } else if roomName.count < maximumLength {
            isRoomNameOverLimit = false
        }
    }

    var canSaveRoomName: Bool {
        !isBusy && !hasLeftRoom && !normalizedRoomName.isEmpty && normalizedRoomName != savedRoomName
    }

    /// 나가기 확인창에서 "마지막 참여자" 문구를 보여줄지 (영어 VoiceOver 문구를 고를 때도 사용)
    var isLastParticipant: Bool { participantCount == 1 }

    var leaveConfirmationMessage: String {
        // 인원은 확인창을 위한 스냅샷이다. 확인하는 동안 다른 참여자가 나갈 수 있으므로
        // 이 값으로 삭제 방식을 분기하지 않고, 최종 판단은 Service가 하도록 한다.
        if isLastParticipant {
            return String(localized: "마지막 참여자가 나가면 방과 방 전용 기록·대화가 삭제돼요. 개인 책 리뷰는 유지돼요.\n다시 입장하면 진도와 완독 상태는 새로 시작해요.")
        }
        return String(localized: "방을 나가면 내가 남긴 메모, 대화, 댓글이 삭제돼요.\n다시 입장하면 진도와 완독 상태는 새로 시작해요. 개인 책 리뷰는 유지돼요.")
    }

    private var normalizedRoomName: String {
        roomName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    init(
        roomId: String,
        roomName: String,
        mode: RoomMode,
        inviteCode: String?,
        myCharacter: RoomCardCharacter?,
        roomService: any RoomService,
        currentUserId: String? = nil,
        participantCount: Int? = nil
    ) {
        self.roomId = roomId
        self.roomName = roomName
        self.mode = mode
        self.inviteCode = inviteCode.flatMap {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0
        }
        self.myCharacter = myCharacter
        self.savedRoomName = roomName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.roomService = roomService
        self.currentUserId = currentUserId
        self.participantCount = participantCount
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
            feedback = Feedback(message: .nameSaved)
            return name
        } catch {
            if let serviceError = error as? ServiceError, serviceError == .notFound {
                saveErrorMessage = .roomMissing
            } else {
                saveErrorMessage = .nameSaveFailed
            }
            return nil
        }
    }

    /// 코드 생성·검증은 담당 화면에서 처리하며 여기서는 전달받은 값만 복사한다.
    func copyInviteCode(using copy: (String) -> Void) {
        guard !isLeavingRoom, !hasLeftRoom, let inviteCode else { return }
        copy(inviteCode)
        feedback = Feedback(message: .codeCopied)
    }

    func dismissFeedback(id: Feedback.ID) {
        guard feedback?.id == id else { return }
        feedback = nil
    }

    func makeToppingSelectionViewModel() -> RoomToppingSelectionViewModel? {
        guard !isBusy, !hasLeftRoom else { return nil }
        guard let currentUserId, !currentUserId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let myCharacter else {
            toppingErrorMessage = .toppingUnavailable
            return nil
        }
        toppingErrorMessage = nil
        return RoomToppingSelectionViewModel(
            mode: .edit(
                roomID: roomId,
                roomName: savedRoomName,
                currentColor: myCharacter.participantColor
            ),
            userID: currentUserId,
            roomService: roomService
        )
    }

    /// 저장은 공통 선택 ViewModel이 담당한다. 성공 결과만 반영해 중복 저장을 방지한다.
    func applyUpdatedColor(_ color: ParticipantColor) -> (userId: String, character: RoomCardCharacter)? {
        guard !isBusy, !hasLeftRoom else { return nil }
        guard let currentUserId, !currentUserId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let character = RoomCardCharacter(participantColor: color) else {
            toppingErrorMessage = .toppingUpdateUnavailable
            return nil
        }
        myCharacter = character
        toppingErrorMessage = nil
        feedback = Feedback(message: .toppingChanged)
        return (currentUserId, character)
    }

    func prepareToLeave() -> Bool {
        guard !isBusy, !hasLeftRoom else { return false }
        guard let currentUserId, !currentUserId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let participantCount, participantCount > 0 else {
            // 사용자 정보가 없다고 다른 참여자나 Mock 계정으로 대체하면 안 된다.
            leaveErrorMessage = .participationUnavailable
            return false
        }
        leaveErrorMessage = nil
        return true
    }

    func leaveRoom() async -> Bool {
        guard prepareToLeave(), let currentUserId else { return false }
        isLeavingRoom = true
        defer { isLeavingRoom = false }

        do {
            // leaveRoom이 내 메모·첨부 파일·대화·댓글을 지운 뒤 참여 정보를 삭제한다.
            // 마지막 참여자가 나가면 방·초대코드는 서버(functions/index.js의 cleanUpEmptyRoom)가 정리한다.
            // 방장 여부나 화면에 표시된 인원수로 클라이언트가 직접 삭제하지 않는다.
            try await roomService.leaveRoom(roomId: roomId, userId: currentUserId)
            hasLeftRoom = true
            return true
        } catch {
            if let serviceError = error as? ServiceError, serviceError == .notFound {
                leaveErrorMessage = .participationMissing
            } else {
                leaveErrorMessage = .leaveFailed
            }
            return false
        }
    }
}
