//
//  EPUBDocumentLoader.swift
//  BookPizza
//

import Combine
import CryptoKit
import Foundation
import ReadiumShared
import ReadiumStreamer
import UIKit

enum EPUBReadingError: LocalizedError {
    case invalidFile, noReadableContent, protectedBook, unsupportedLayout
    case unsupportedResource, unsupportedEncoding, resourceTooLarge
    case invalidPagination, layoutTimedOut, renderingStopped

    var errorDescription: String? {
        switch self {
        case .invalidFile: return "책 파일을 확인해 주세요."
        case .noReadableContent: return "책 본문이 없어요."
        case .protectedBook: return "암호화된 책은 지원하지 않아요."
        case .unsupportedLayout: return "지원하지 않는 책 레이아웃이에요."
        case .unsupportedResource: return "책의 일부 파일을 불러오지 못했어요."
        case .unsupportedEncoding: return "본문을 읽지 못했어요."
        case .resourceTooLarge: return "책 파일이 너무 커요."
        case .invalidPagination: return "페이지를 나누지 못했어요."
        case .layoutTimedOut: return "책을 여는 시간이 초과됐어요."
        case .renderingStopped: return "책을 다시 열어 주세요."
        }
    }
}

/// 이 번호는 종이책 쪽수나 Readium positions가 아닌, 공통 레이아웃으로 나눈 페이지.
struct EPUBPageLocation: Hashable {
    let spineIndex: Int
    let columnIndex: Int
    let href: String
}

/// 준비가 끝난 책. 원본 파일, 분할된 페이지 목록, 메모에 사용할 판본 식별자를 함께 보관한다.
@MainActor
final class EPUBReadingDocument: Identifiable {
    let id = UUID()
    let sourceURL: URL
    let sourceFingerprint: String
    let pages: [EPUBPageLocation]
    let layout: EPUBLayoutProfile
    let server: EPUBResourceServer
    private let fileAccess: EPUBFileAccess

    var pageSequence: ReadingPageSequence { pageSequence(for: .reading) }
    var pageCount: Int { pageSequence.totalPageCount }
    // 필기는 같은 EPUB 원본/페이지 분할 설정에서만 공유한다.
    var editionID: String {
        let layoutID = server.isFixedLayout ? EPUBFixedPageLayout.identifier : layout.identifier
        return "\(sourceFingerprint):\(layoutID)"
    }

    fileprivate init(sourceURL: URL, fingerprint: String,
                     pages: [EPUBPageLocation], layout: EPUBLayoutProfile,
                     server: EPUBResourceServer, fileAccess: EPUBFileAccess) {
        self.sourceURL = sourceURL
        sourceFingerprint = fingerprint
        self.pages = pages
        self.layout = layout
        self.server = server
        self.fileAccess = fileAccess
    }

    func pageSequence(for mode: EPUBReaderMode) -> ReadingPageSequence {
        ReadingPageSequence(contentPageCount: pages.count, mode: mode)
    }

    /// 단순 쪽수 대신 판본·본문 파일·분할 위치로 메모가 붙을 페이지를 식별한다.
    func annotationPageKey(at index: Int) -> String {
        if pageSequence.isReflection(at: index) {
            // EPUB 파일을 수정하지 않고 덧붙인 소감 쪽에도 방·책·판본별로 고유한 필기 키를 부여한다.
            return AnnotationScope.pageKey(editionID: editionID, href: "bookpizza://completion-reflection-v1", column: 0)
        }
        let page = pages[index]
        return AnnotationScope.pageKey(editionID: editionID, href: page.href, column: page.columnIndex)
    }

    func pageController(
        at index: Int,
        mode: EPUBReaderMode,
        annotations: ReadingAnnotationsViewModel?
    ) -> UIViewController {
        let sequence = pageSequence(for: mode)
        if sequence.isReflection(at: index), let annotations {
            return ReadingReflectionPageController(layout: layout, annotations: annotations,
                                                   pageKey: annotationPageKey(at: index))
        }
        let page = pages[index]
        let link = server.publication.readingOrder[page.spineIndex]
        return EPUBHTMLPageController(
            server: server, layout: layout, page: (link, page.columnIndex),
            annotations: mode == .reading ? annotations : nil,
            annotationPageKey: mode == .reading ? annotationPageKey(at: index) : nil
        )
    }

}

/// Readium으로 EPUB을 열고, 고정된 기준 크기로 본문을 나눠 전체 페이지 목록을 만든다.
@MainActor
final class EPUBDocumentLoader: ObservableObject {
    private struct Source: Equatable {
        let bookID: String
        let storagePath: String?
        let documentURL: URL?
    }

    @Published private(set) var document: EPUBReadingDocument?
    @Published private(set) var preparationController: EPUBHTMLPageController?
    @Published private(set) var errorMessage: String?
    private var loadID = UUID()
    private var loadedSource: Source?

    /// 책의 EPUB을 기존 다운로드 서비스로 준비한다. 명시적으로 전달된 파일은 그대로 연다.
    /// 같은 파일은 재사용하며, force=true인 재시도에서는 다시 연다.
    /// loadID로 요청을 구분해 이전 책의 늦은 준비 결과가 새 책을 덮지 못하게 한다.
    func load(book: Book, service: any BookDocumentService, documentURL: URL? = nil,
              force: Bool = false) async {
        let source = Source(bookID: book.id, storagePath: book.epubStoragePath, documentURL: documentURL)
        if !force, document != nil, loadedSource == source { return }
        preparationController?.cancelPreparation()
        let identifier = UUID()
        loadID = identifier
        document = nil
        errorMessage = nil

        do {
            let url: URL
            if let documentURL { url = documentURL }
            else { url = try await service.localEPUB(for: book) }
            try Task.checkCancellation()
            guard loadID == identifier else { return }
            guard url.isFileURL, url.pathExtension.lowercased() == "epub",
                  let fileURL = FileURL(url: url) else { throw EPUBReadingError.invalidFile }
            let fileAccess = EPUBFileAccess(url: url)
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size > 0, size <= 200 * 1024 * 1024 else {
                throw EPUBReadingError.resourceTooLarge
            }
            let httpClient = DefaultHTTPClient()
            let retriever = AssetRetriever(httpClient: httpClient)
            let opener = PublicationOpener(parser: EPUBParser())
            let asset = try await retriever.retrieve(url: fileURL).get()
            let publication = try await opener.open(asset: asset, allowUserInteraction: false).get()
            try Task.checkCancellation()
            guard loadID == identifier else { return }
            guard !publication.isRestricted else { throw EPUBReadingError.protectedBook }
            guard publication.metadata.layout != .scrolled,
                  [.auto, .ltr].contains(publication.metadata.readingProgression) else {
                throw EPUBReadingError.unsupportedLayout
            }
            let readingOrder = publication.readingOrder
            guard !readingOrder.isEmpty,
                  readingOrder.allSatisfy({ $0.mediaType?.isHTML == true }) else {
                throw EPUBReadingError.noReadableContent
            }

            let server = try EPUBResourceServer(publication: publication)
            let layout = EPUBLayoutProfile.shared
            if server.isFixedLayout {
                // 이미 나뉜 HTML 한 개가 한 쪽이다. 텍스트처럼 다시 단을 측정하지 않는다.
                // 실제 페이지의 이미지·폰트 준비는 표시할 컨트롤러에서 확인한다.
                guard readingOrder.count <= Book.maximumEPUBPageCount else {
                    throw EPUBReadingError.invalidPagination
                }
                let pages = readingOrder.enumerated().map { index, link in
                    EPUBPageLocation(spineIndex: index, columnIndex: 0, href: link.href)
                }
                document = EPUBReadingDocument(
                    sourceURL: url, fingerprint: try Self.fingerprint(url), pages: pages,
                    layout: layout, server: server, fileAccess: fileAccess
                )
                loadedSource = source
                preparationController = nil
                return
            }
            let controller = EPUBHTMLPageController(server: server, layout: layout)
            // SwiftUI에 실제로 붙여 WebKit의 폰트·이미지·레이아웃 준비가 동작하게 함.
            preparationController = controller
            var pages: [EPUBPageLocation] = []
            // EPUB은 여러 HTML 파일로 구성된다. 각 파일이 몇 쪽으로 나뉘는지 순서대로 측정한다.
            for (spineIndex, link) in readingOrder.enumerated() {
                try Task.checkCancellation()
                guard loadID == identifier else { return }
                let count = try await controller.prepare(link: link)
                guard pages.count + count <= Book.maximumEPUBPageCount else {
                    throw EPUBReadingError.invalidPagination
                }
                pages += (0..<count).map {
                    EPUBPageLocation(spineIndex: spineIndex, columnIndex: $0, href: link.href)
                }
            }
            try Task.checkCancellation()
            guard loadID == identifier else { return }
            document = EPUBReadingDocument(
                sourceURL: url, fingerprint: try Self.fingerprint(url),
                pages: pages, layout: layout, server: server, fileAccess: fileAccess
            )
            loadedSource = source
            preparationController = nil
        } catch is CancellationError {
            if loadID == identifier {
                preparationController?.cancelPreparation()
                preparationController = nil
            }
        } catch {
            guard loadID == identifier else { return }
            preparationController?.cancelPreparation()
            preparationController = nil
            errorMessage = (error as? BookDocumentError)?.errorDescription
                ?? (error as? EPUBReadingError)?.errorDescription ?? "책 파일을 확인해 주세요."
        }
    }

    /// 파일 이름이 같아도 내용이 다르면 다른 판본으로 구분하도록 원본 데이터의 해시를 만든다.
    private static func fingerprint(_ url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hash = SHA256()
        while let data = try handle.read(upToCount: 1024 * 1024), !data.isEmpty {
            hash.update(data: data)
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

/// 문서 제공자로부터 받은 URL도 문서가 살아 있는 동안 접근 권한을 유지.
fileprivate final class EPUBFileAccess {
    let url: URL
    let acquired: Bool
    init(url: URL) {
        self.url = url
        acquired = url.startAccessingSecurityScopedResource()
    }
    deinit { if acquired { url.stopAccessingSecurityScopedResource() } }
}
