//
//  FirestoreSeeder.swift
//  BookPizza
//
//  Created by kosoobin on 10/6/26.
//

#if DEBUG
import Foundation
import FirebaseFirestore

/// 개발용: Firestore를 목업 데이터로 초기화한다. (DEBUG 빌드에만 포함)
/// ⚠️ 5개 컬렉션의 기존 데이터를 전부 지우므로 실제 데이터가 생긴 뒤에는 사용 금지
nonisolated enum FirestoreSeeder {
    private static let collections = [
        FirestoreCollection.books,
        FirestoreCollection.users,
        FirestoreCollection.rooms,
        FirestoreCollection.participants,
        FirestoreCollection.reviews
    ]

    static func resetWithMocks() async throws {
        let db = Firestore.firestore()

        // 1. 기존 문서 전부 삭제
        for name in collections {
            let snapshot = try await db.collection(name).getDocuments()
            guard !snapshot.isEmpty else { continue }
            let batch = db.batch()
            snapshot.documents.forEach { batch.deleteDocument($0.reference) }
            try await batch.commit()
        }

        // 2. 목업 데이터 업로드 (batch 하나에 최대 500개까지 가능)
        let batch = db.batch()
        try add(Book.mocks, to: FirestoreCollection.books, in: batch, db: db)
        try add(AppUser.mocks, to: FirestoreCollection.users, in: batch, db: db)
        try add(Room.mocks, to: FirestoreCollection.rooms, in: batch, db: db)
        try add(Participant.mocks, to: FirestoreCollection.participants, in: batch, db: db)
        try add(Review.mocks, to: FirestoreCollection.reviews, in: batch, db: db)
        try await batch.commit()
    }

    /// 모델 배열을 batch에 담기 (문서 id = 모델의 id)
    private static func add<T: Encodable & Identifiable>(
        _ models: [T], to collection: String, in batch: WriteBatch, db: Firestore
    ) throws where T.ID == String {
        for model in models {
            let data = try Firestore.Encoder().encode(model)
            batch.setData(data, forDocument: db.collection(collection).document(model.id))
        }
    }
}
#endif
