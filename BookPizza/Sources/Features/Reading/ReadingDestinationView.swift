//
//  ReadingDestinationView.swift
//  BookPizza
//
//  Created by kosoobin on 10/20/26.
//

import SwiftUI

/// "책 읽기" 목적지. 방 ID로 방·책·내 참여 정보를 불러온 뒤 ReadingView를 띄운다.
/// - 홈·교환독서 탭의 NavigationStack에 push해서 사용 (ReadingView의 뒤로 가기 = pop)
/// - 진도 저장은 ReadingView가 뒤로 갈 때 직접 한다 (Environment의 services 사용)
struct ReadingDestinationView: View {
    /// ReadingView에 넘길 준비된 데이터
    private struct Content {
        let book: Book
        let participant: Participant
        let room: Room
    }

    @Environment(\.dismiss) private var dismiss
    @State private var content: Content?
    @State private var errorMessage: String?

    private let roomId: String
    private let userId: String
    private let services: AppServices

    init(roomId: String, userId: String, services: AppServices) {
        self.roomId = roomId
        self.userId = userId
        self.services = services
    }

    var body: some View {
        Group {
            if let content {
                ReadingView(book: content.book, participant: content.participant, room: content.room)
            } else {
                placeholder
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .task {
            guard content == nil else { return }
            await load()
        }
    }

    private var placeholder: some View {
        VStack(spacing: 24) {
            if let errorMessage {
                Text(errorMessage)
                    .font(Font.Pretendard.title2)
                Button("다시 시도") {
                    Task { await load() }
                }
                .buttonStyle(.borderedProminent)
            } else {
                ProgressView()
                Text("책을 펼치는 중이에요.")
                    .font(Font.Pretendard.body)
            }
            Button("돌아가기") { dismiss() }
                .font(Font.Pretendard.headline)
        }
        .foregroundStyle(Color.textSecondary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.surfaceCanvas.ignoresSafeArea())
    }

    /// 방 → (책, 참여자 목록) 순서로 불러온다. 책과 참여자는 서로 상관없어서 동시에 조회
    private func load() async {
        errorMessage = nil
        do {
            let room = try await services.room.fetchRoom(id: roomId)
            async let book = services.book.fetchBook(id: room.bookId)
            async let members = services.room.fetchParticipants(roomId: roomId)
            let (loadedBook, loadedMembers) = try await (book, members)
            guard let me = loadedMembers.first(where: { $0.userId == userId }) else {
                errorMessage = "참여 중인 방이 아니에요."
                return
            }
            content = Content(book: loadedBook, participant: me, room: room)
        } catch is CancellationError {
            return
        } catch {
            errorMessage = "책을 불러오지 못했어요."
        }
    }
}
