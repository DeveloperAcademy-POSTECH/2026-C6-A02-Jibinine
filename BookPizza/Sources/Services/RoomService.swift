//
//  RoomService.swift
//  BookPizza
//
//  Created by kosoobin on 10/5/26.
//

import Foundation

/// 방 + 참여자 데이터 접근 (rooms, participants 컬렉션)
nonisolated protocol RoomService: Sendable {
    // MARK: - Room

    /// 홈, 방 리스트: 내가 참여한 방 목록
    func fetchRooms(userId: String) async throws -> [Room]

    /// 방 상세
    func fetchRoom(id: String) async throws -> Room

    /// 교환독서 참여하기: 초대 코드로 방 찾기
    func fetchRoom(code: String) async throws -> Room

    /// 방 만들기: 방 생성 + 방장을 첫 참여자로 등록 (status는 reading으로 시작)
    func createRoom(
        name: String,
        bookId: String,
        hostId: String,
        hostColor: ParticipantColor,
        mode: RoomMode
    ) async throws -> Room

    /// 방 설정 > 방 이름 수정
    func updateRoomName(roomId: String, name: String) async throws

    // MARK: - Participant

    /// 방 상세: 참여자 목록과 진도 현황
    func fetchParticipants(roomId: String) async throws -> [Participant]

    /// 방 상세가 보이는 동안: 참여자 목록 실시간 구독 (진도·완독·나가기 반영)
    /// - 스트림을 끝내면(구독한 task가 취소되면) 구독도 해제된다
    func observeParticipants(roomId: String) -> AsyncThrowingStream<[Participant], Error>

    /// 방 상세 > 대화의 장 미리보기: 이 방의 대화 목록 (한 번 조회)
    /// - 실시간 구독·작성·투표·댓글은 읽기 화면의 ReadingDiscussionService가 담당
    func fetchDiscussions(roomId: String) async throws -> [Discussion]

    /// 최초 입장 (색 선택 후). 2명이 되면 방 status를 reading으로 변경
    func joinRoom(roomId: String, userId: String, color: ParticipantColor) async throws -> Participant

    /// 방 설정 > 방 나가기, 회원 탈퇴
    /// - 이 방에 내가 남긴 메모(+사진·음성 파일), 대화(+거기 달린 댓글), 댓글을 모두 지운 뒤 참여 정보를 삭제
    /// - 보안 규칙상 참여자만 지울 수 있어서 콘텐츠를 먼저, 참여 정보를 마지막에 지움
    /// - 마지막 참여자가 나가면 방·초대코드는 서버(Cloud Functions)가 정리
    func leaveRoom(roomId: String, userId: String) async throws

    /// 방 설정 > 내 색 수정
    func updateColor(roomId: String, userId: String, color: ParticipantColor) async throws

    /// 읽는 중 > 책갈피: 현재 페이지 저장
    func updateCurrentPage(roomId: String, userId: String, page: Int) async throws

    /// 완독 직후 > 완료 / 다음에 할게요: 내 완독 처리. 참여자 전원이 완독하면 방을 finished로 변경
    func finishReading(roomId: String, userId: String) async throws
}
