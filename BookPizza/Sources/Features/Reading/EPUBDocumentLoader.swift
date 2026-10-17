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
        case .invalidFile: return "로컬 EPUB 파일을 확인해 주세요."
        case .noReadableContent: return "표시할 수 있는 EPUB 본문이 없어요."
        case .protectedBook: return "이 버전은 DRM이 없는 EPUB만 열 수 있어요."
        case .unsupportedLayout: return "현재는 가로쓰기·왼쪽에서 오른쪽으로 읽는 재배치형 EPUB을 지원해요."
        case .unsupportedResource: return "EPUB 안의 자원을 찾을 수 없거나 외부 자원을 참조하고 있어요."
        case .unsupportedEncoding: return "본문의 문자 인코딩을 읽을 수 없어요."
        case .resourceTooLarge: return "이 EPUB의 파일 또는 내부 자원이 MVP의 처리 범위를 넘었어요."
        case .invalidPagination: return "이 EPUB을 공통 크기의 페이지로 나눌 수 없어요."
        case .layoutTimedOut: return "본문·이미지·폰트를 준비하는 데 시간이 오래 걸려요. 다시 시도해 주세요."
        case .renderingStopped: return "본문 표시가 중단됐어요. 다시 열어 주세요."
        }
    }
}

/// 이 번호는 종이책 쪽수나 Readium positions가 아닌, 공통 레이아웃으로 나눈 페이지.
struct EPUBPageLocation: Hashable {
    let spineIndex: Int
    let columnIndex: Int
    let href: String
}

/// 모델/Firestore를 변경하지 않기 위한 Reading 내부 문서 어댑터.
@MainActor
final class EPUBReadingDocument: Identifiable {
    let id = UUID()
    let sourceURL: URL
    let sourceFingerprint: String
    let title: String
    let pages: [EPUBPageLocation]
    let layout: EPUBLayoutProfile
    let server: EPUBResourceServer
    let renderingEnvironment = "WebKit / iPadOS \(UIDevice.current.systemVersion)"
    private let fileAccess: EPUBFileAccess

    var pageCount: Int { pages.count }
    // 필기는 같은 EPUB 원본/페이지 분할 설정에서만 공유한다.
    var editionID: String { "\(sourceFingerprint):\(layout.identifier)" }

    fileprivate init(sourceURL: URL, fingerprint: String, title: String,
                     pages: [EPUBPageLocation], layout: EPUBLayoutProfile,
                     server: EPUBResourceServer, fileAccess: EPUBFileAccess) {
        self.sourceURL = sourceURL
        sourceFingerprint = fingerprint
        self.title = title
        self.pages = pages
        self.layout = layout
        self.server = server
        self.fileAccess = fileAccess
    }

    func annotationPageKey(at index: Int) -> String {
        let page = pages[index]
        return AnnotationScope.pageKey(editionID: editionID, href: page.href, column: page.columnIndex)
    }

    func pageController(at index: Int, annotations: ReadingAnnotationsViewModel) -> UIViewController {
        let page = pages[index]
        let link = server.publication.readingOrder[page.spineIndex]
        let controller = EPUBHTMLPageController(
            server: server, layout: layout, page: (link, page.columnIndex),
            annotations: annotations, annotationPageKey: annotationPageKey(at: index)
        )
        return controller
    }
}

@MainActor
final class EPUBDocumentLoader: ObservableObject {
    @Published private(set) var document: EPUBReadingDocument?
    @Published private(set) var preparationController: EPUBHTMLPageController?
    @Published private(set) var progress = "EPUB을 열고 있어요"
    @Published private(set) var errorMessage: String?
    private var loadID = UUID()

    func load(url: URL, force: Bool = false) async {
        if !force, document?.sourceURL == url { return }
        preparationController?.cancelPreparation()
        let identifier = UUID()
        loadID = identifier
        document = nil
        errorMessage = nil
        progress = "EPUB을 열고 있어요"

        do {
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
            guard publication.metadata.layout != .fixed,
                  publication.metadata.layout != .scrolled,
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
            let controller = EPUBHTMLPageController(server: server, layout: layout)
            // SwiftUI에 실제로 붙여 WebKit의 폰트·이미지·레이아웃 준비가 동작하게 함.
            preparationController = controller
            var pages: [EPUBPageLocation] = []
            for (spineIndex, link) in readingOrder.enumerated() {
                try Task.checkCancellation()
                guard loadID == identifier else { return }
                progress = "공통 페이지를 준비하고 있어요 · \(spineIndex + 1)/\(readingOrder.count)"
                let count = try await controller.prepare(link: link)
                guard pages.count + count <= 5000 else { throw EPUBReadingError.invalidPagination }
                pages += (0..<count).map {
                    EPUBPageLocation(spineIndex: spineIndex, columnIndex: $0, href: link.href)
                }
            }
            try Task.checkCancellation()
            guard loadID == identifier else { return }
            document = EPUBReadingDocument(
                sourceURL: url, fingerprint: try Self.fingerprint(url),
                title: publication.metadata.title ?? url.deletingPathExtension().lastPathComponent,
                pages: pages, layout: layout, server: server, fileAccess: fileAccess
            )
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
            errorMessage = error.localizedDescription
        }
    }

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
