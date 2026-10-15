//
//  RoomDetailPreviewData.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/15/26.
//

import Foundation

/// 상세 Preview 전용 데이터. 실제 앱의 기본 데이터로 사용하지 않는다.
enum RoomDetailPreviewData {
    static let reading: RoomDetailDisplayData = {
        let room = Room.mockReading
        let book = Book.mock
        return RoomDetailDisplayData(
            id: room.id,
            name: room.name,
            startDate: room.startDate,
            bookId: book.id,
            bookTitle: book.title,
            bookSubtitle: "\(book.author) · \(book.publisher) · \(book.publishedYear)",
            coverImageURL: book.coverImageURL.flatMap(URL.init(string:))
        )
    }()

    static let readingCoverAssetName = Book.mockCoverAssetNames[reading.bookId]
}
