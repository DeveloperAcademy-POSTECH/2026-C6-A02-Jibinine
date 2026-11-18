//
//  RoomToppingSelectionViewModel.swift
//  BookPizza
//

import Foundation
import Observation

/// 방 생성·초대 입장·토핑 재선택의 공통 상태와 RoomService 호출 관리
/// - MainActor: UI 상태 변경의 메인 스레드 격리
/// - Observable: View 자동 갱신을 위한 상태 관찰
@MainActor
@Observable
final class RoomToppingSelectionViewModel {
    /// 방 생성·초대 입장·토핑 재선택의 서비스 동작 구분
    enum Mode {
        /// 방 이름과 책을 기반으로 호스트 방 생성
        case create(roomName: String, bookID: Book.ID, roomMode: RoomMode)
        /// 초대 코드로 조회한 방의 참여자 등록
        case join(room: Room)
        /// 기존 참여자의 토핑 변경
        case edit(roomID: Room.ID, roomName: String, currentColor: ParticipantColor)
    }

    /// 중복 선택 방지를 위한 참여자 조회 상태
    enum LoadState: Equatable {
        case idle
        case loading
        case loaded
        case failed
    }

    /// 중복 제출 방지와 진행 표시를 위한 제출 상태
    enum SubmissionState: Equatable {
        case idle
        case submitting
        case failed
    }

    /// 상위 화면의 다음 이동 결정을 위한 제출 결과
    enum Completion {
        case roomCreated(Room)
        case roomJoined(Room, Participant)
        case colorUpdated(ParticipantColor)
    }

    // MARK: - View State

    /// 현재 사용자가 선택한 단일 토핑
    private(set) var selectedCharacter: RoomCardCharacter?
    /// 다른 참여자가 사용 중인 선택 불가 토핑
    private(set) var unavailableCharacters: Set<RoomCardCharacter> = []
    /// 참여자 조회 UI 분기를 위한 상태
    private(set) var loadState: LoadState = .idle
    /// 완료 버튼 비활성화와 로딩 표시를 위한 상태
    private(set) var submissionState: SubmissionState = .idle
    /// 시스템 Alert 표시를 위한 사용자 안내 문구
    private(set) var errorMessage: String?

    /// 화면 재사용을 위한 현재 진입 유형
    let mode: Mode

    // MARK: - Dependencies

    /// 자기 자신의 토핑을 중복 사용 중으로 판단하지 않기 위한 사용자 ID
    private let userID: AppUser.ID
    /// Mock·Firestore 교체와 테스트를 위한 방 서비스 프로토콜
    private let roomService: any RoomService

    /// 진입 유형과 프로토콜 의존성의 명시적 주입
    init(
        mode: Mode,
        userID: AppUser.ID,
        roomService: any RoomService,
        selectedCharacter: RoomCardCharacter? = nil
    ) {
        self.mode = mode
        self.userID = userID
        self.roomService = roomService
        self.selectedCharacter = selectedCharacter

        if case .edit(_, _, let currentColor) = mode {
            self.selectedCharacter = RoomCardCharacter(participantColor: currentColor)
        }
    }

    /// AppServices에서 RoomService 프로토콜만 분리하는 편의 초기화
    convenience init(
        mode: Mode,
        userID: AppUser.ID,
        services: AppServices,
        selectedCharacter: RoomCardCharacter? = nil
    ) {
        self.init(
            mode: mode,
            userID: userID,
            roomService: services.room,
            selectedCharacter: selectedCharacter
        )
    }

    /// 진입 유형과 관계없이 화면 제목에 사용할 방 이름
    var roomName: String {
        switch mode {
        case .create(let roomName, _, _): roomName
        case .join(let room): room.name
        case .edit(_, let roomName, _): roomName
        }
    }

    var actionTitle: String {
        switch mode {
        case .create, .join: String(localized: "방 입장하기")
        case .edit: String(localized: "방 토핑 바꾸기")
        }
    }

    /// 선택·조회·제출 상태를 모두 반영한 완료 버튼 활성 조건
    var canSubmit: Bool {
        selectedCharacter != nil
            && loadState == .loaded
            && submissionState != .submitting
    }

    /// 이미 생성된 방에서만 필요한 참여자 조회 여부
    var requiresParticipantLoading: Bool {
        switch mode {
        case .create: false
        case .join, .edit: true
        }
    }

    // MARK: - Loading

    /// 최초 진입 한 번만 참여자를 조회하는 중복 요청 방지
    func loadIfNeeded() async {
        guard loadState == .idle else { return }

        guard requiresParticipantLoading else {
            loadState = .loaded
            return
        }

        await loadParticipants()
    }

    /// 참여자 조회 실패 이후 상태 복구를 위한 재시도
    func retryLoading() async {
        guard requiresParticipantLoading else {
            loadState = .loaded
            return
        }

        await loadParticipants()
    }

    /// Alert 종료 후 다시 제출할 수 있도록 오류 상태 초기화
    func dismissError() {
        errorMessage = nil
        if submissionState == .failed {
            submissionState = .idle
        }
    }

    // MARK: - Selection

    /// 사용 중이거나 제출 중인 토핑을 제외한 단일 선택·해제
    func select(_ character: RoomCardCharacter) {
        guard !unavailableCharacters.contains(character) else { return }
        guard submissionState != .submitting else { return }

        selectedCharacter = selectedCharacter == character ? nil : character
        submissionState = .idle
        errorMessage = nil
    }

    /// 카드의 선택·선택 불가·기본 시각 상태 변환
    func state(for character: RoomCardCharacter) -> RoomToppingSelectionCardView.State {
        if selectedCharacter == character {
            return .selected
        }
        if unavailableCharacters.contains(character) {
            return .unavailable
        }
        return .available
    }

    // MARK: - Submission

    /// 유효한 토핑 선택을 기반으로 생성·입장·변경 요청 시작
    func submit() async -> Completion? {
        guard let selectedCharacter, canSubmit else { return nil }

        submissionState = .submitting
        errorMessage = nil

        do {
            let completion = try await performSubmission(
                color: selectedCharacter.participantColor
            )
            submissionState = .idle
            return completion
        } catch {
            await handleSubmissionFailure(error)
            return nil
        }
    }

    /// 현재 참여자의 토핑을 선택 불가 상태로 변환하는 조회
    private func loadParticipants() async {
        loadState = .loading
        errorMessage = nil

        do {
            let participants = try await roomService.fetchParticipants(roomId: roomID)
            let unavailableColors = Set(
                participants
                    .filter { $0.userId != userID }
                    .map(\.color)
            )
            unavailableCharacters = Set(
                unavailableColors.compactMap(RoomCardCharacter.init(participantColor:))
            )
            loadState = .loaded
        } catch {
            unavailableCharacters = []
            loadState = .failed
            errorMessage = String(localized: "사용 중인 토핑 정보를 불러오지 못했어요.")
        }
    }

    /// 진입 유형별 RoomService 메서드 선택과 결과 변환
    private func performSubmission(color: ParticipantColor) async throws -> Completion {
        switch mode {
        case .create(let roomName, let bookID, let roomMode):
            let room = try await roomService.createRoom(
                name: roomName,
                bookId: bookID,
                hostId: userID,
                hostColor: color,
                mode: roomMode
            )
            return .roomCreated(room)

        case .join(let room):
            let participant = try await roomService.joinRoom(
                roomId: room.id,
                userId: userID,
                color: color
            )
            return .roomJoined(room, participant)

        case .edit(let roomID, _, _):
            try await roomService.updateColor(
                roomId: roomID,
                userId: userID,
                color: color
            )
            return .colorUpdated(color)
        }
    }

    /// 도메인 오류별 복구 동작과 사용자 안내 분기
    private func handleSubmissionFailure(_ error: Error) async {
        submissionState = .failed

        // 네트워크·인코딩 등 비도메인 오류의 공통 안내
        // 동시에 선택하거나, 참여 인원 만석, 입장한 방에 재입장 등 여러 경우를 고려해서 넣어둠
        guard let serviceError = error as? ServiceError else {
            errorMessage = String(localized: "요청을 완료하지 못했어요. 다시 시도해 주세요.")
            return
        }

        switch serviceError {
        case .colorAlreadyTaken:
            selectedCharacter = nil
            await loadParticipants()
            submissionState = .failed
            errorMessage = String(localized: "다른 참여자가 먼저 선택한 토핑이에요.")
        case .roomFull:
            errorMessage = String(localized: "참여 인원이 가득 찬 방이에요.")
        case .alreadyJoined:
            errorMessage = String(localized: "이미 참여 중인 방이에요.")
        case .notFound:
            errorMessage = String(localized: "요청을 완료하지 못했어요. 다시 시도해 주세요.")
        }
    }

    /// 참여자 조회가 가능한 입장·재선택 모드의 방 ID
    private var roomID: Room.ID {
        switch mode {
        case .create:
            // 생성 전 방 ID 조회를 방지하는 개발 단계 오용 감지
            preconditionFailure("방 생성 전에는 참여자 조회 불가")
        case .join(let room):
            room.id
        case .edit(let roomID, _, _):
            roomID
        }
    }
}
