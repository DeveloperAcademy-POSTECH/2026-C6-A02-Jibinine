//
//  Firestore+Helpers.swift
//  BookPizza
//
//  Created by kosoobin on 10/5/26.
//

import Foundation
import FirebaseFirestore

/// Firestore 컬렉션 이름 (오타 방지용으로 한 곳에서 관리)
nonisolated enum FirestoreCollection {
    static let books = "books"
    static let users = "users"
    static let rooms = "rooms"
    /// 초대 코드 예약 (문서 ID = 코드, 필드 roomId). 코드 중복 방지용
    static let roomCodes = "roomCodes"
    static let participants = "participants"
    static let reviews = "reviews"
    /// 책 위 대화(투표 포함). 실시간 구독·작성은 읽기 화면의 FirestoreDiscussionService
    static let discussions = "discussions"
    /// 대화의 댓글 (discussionId·roomId 필드로 연결)
    static let discussionComments = "discussionComments"
    /// 교환독서 메모 (최상위 컬렉션, roomId 필드로 방 연결)
    static let annotations = "annotations"
}

/// 문서 → 모델. 필드가 빠졌거나 타입이 다르면 DEBUG 콘솔에 어떤 문서인지 찍고 에러를 그대로 던진다
/// 예) [Firestore] books/abc 문서를 Book으로 읽지 못함: keyNotFound(... "pageCount" ...)
nonisolated private func decode<T: Decodable>(_ snapshot: DocumentSnapshot, as type: T.Type) throws -> T {
    do {
        return try snapshot.data(as: T.self)
    } catch {
        #if DEBUG
        print("[Firestore] \(snapshot.reference.path) 문서를 \(T.self)로 읽지 못함: \(error)")
        #endif
        throw error
    }
}

nonisolated extension DocumentReference {
    /// 문서 하나를 모델로 변환. 문서가 없으면 ServiceError.notFound
    func fetchModel<T: Decodable>(_ type: T.Type) async throws -> T {
        let snapshot = try await getDocument()
        guard snapshot.exists else {
            throw ServiceError.notFound
        }
        return try decode(snapshot, as: T.self)
    }

    /// 모델을 문서로 저장 (같은 id 문서가 있으면 덮어씀)
    func saveModel<T: Encodable>(_ model: T) async throws {
        let data = try Firestore.Encoder().encode(model)
        try await setData(data)
    }
}

nonisolated extension Query {
    /// 쿼리 결과를 모델 배열로 변환
    func fetchModels<T: Decodable>(_ type: T.Type) async throws -> [T] {
        let snapshot = try await getDocuments()
        // 하나가 실패해도 끝까지 확인해서 문제 있는 문서를 DEBUG 로그에 모두 찍은 뒤 첫 에러를 던진다
        var models: [T] = []
        var firstError: Error?
        for document in snapshot.documents {
            do {
                models.append(try decode(document, as: T.self))
            } catch {
                firstError = firstError ?? error
            }
        }
        if let firstError { throw firstError }
        return models
    }
}

nonisolated extension CollectionReference {
    /// 여러 문서를 id로 조회. Firestore의 `in` 조건은 최대 30개라서 30개씩 나눠서 요청
    func fetchModels<T: Decodable>(_ type: T.Type, ids: [String]) async throws -> [T] {
        guard !ids.isEmpty else { return [] }
        var results: [T] = []
        for start in stride(from: 0, to: ids.count, by: 30) {
            let chunk = Array(ids[start..<min(start + 30, ids.count)])
            let models = try await whereField(FieldPath.documentID(), in: chunk).fetchModels(T.self)
            results.append(contentsOf: models)
        }
        return results
    }
}
