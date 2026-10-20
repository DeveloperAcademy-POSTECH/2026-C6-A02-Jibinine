//
//  AppServices.swift
//  BookPizza
//
//  Created by kosoobin on 10/6/26.
//

import Foundation

/// 앱에서 사용하는 Service 묶음. Mock / Firestore 중 하나를 골라 화면에 주입한다.
nonisolated struct AppServices: Sendable {
    let auth: any AuthService
    let book: any BookService
    let bookDocument: any BookDocumentService
    let user: any UserService
    let room: any RoomService
    let review: any ReviewService
}

nonisolated extension AppServices {
    /// 목업 데이터 (프리뷰, Firebase 없이 화면 작업할 때). 테스트 계정으로 로그인된 상태
    static let mock = makeMock(isSignedIn: true)

    /// 목업 데이터를 새로 만든다. 로그아웃 상태로 시작하는 프리뷰가 필요할 때 isSignedIn: false
    static func makeMock(isSignedIn: Bool) -> AppServices {
        AppServices(
            auth: MockAuthService(isSignedIn: isSignedIn),
            book: MockBookService(),
            bookDocument: MockBookDocumentService(),
            user: MockUserService(),
            room: MockRoomService(),
            review: MockReviewService()
        )
    }

    /// 실제 Firestore
    static let firestore = AppServices(
        auth: FirebaseAuthService(),
        book: FirestoreBookService(),
        bookDocument: FirebaseBookDocumentService(),
        user: FirestoreUserService(),
        room: FirestoreRoomService(),
        review: FirestoreReviewService()
    )
}
