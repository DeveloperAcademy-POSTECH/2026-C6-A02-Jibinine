//
//  EPUBDocumentLoader.swift
//  BookPizza
//

import Combine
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
        case .invalidFile: return String(localized: "책 파일을 확인해 주세요.")
        case .noReadableContent: return String(localized: "책 본문이 없어요.")
        case .protectedBook: return String(localized: "암호화된 책은 지원하지 않아요.")
        case .unsupportedLayout: return String(localized: "지원하지 않는 책 레이아웃이에요.")
        case .unsupportedResource: return String(localized: "책의 일부 파일을 불러오지 못했어요.")
        case .unsupportedEncoding: return String(localized: "본문을 읽지 못했어요.")
        case .resourceTooLarge: return String(localized: "책 파일이 너무 커요.")
        case .invalidPagination: return String(localized: "페이지를 나누지 못했어요.")
        case .layoutTimedOut: return String(localized: "책을 여는 시간이 초과됐어요.")
        case .renderingStopped: return String(localized: "책을 다시 열어 주세요.")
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
        // 전체 측정 또는 검증된 디스크 캐시의 결과를 실제 페이지 WebView에도 전달한다.
        // 같은 HTML을 표시할 때마다 쪽수를 다시 계산하지 않는다.
        var counts: [String: Int] = [:]
        for page in pages {
            counts[page.href] = max(counts[page.href] ?? 0, page.columnIndex + 1)
        }
        server.setPaginationCounts(counts)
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
        /// 앞부분만 준비한 문서(미리보기)를 전체 문서로 재사용하지 않도록 구분
        let pageLimit: Int?
    }

    @Published private(set) var document: EPUBReadingDocument?
    @Published private(set) var preparationControllers: [EPUBHTMLPageController] = []
    @Published private(set) var errorResource: LocalizedStringResource?
    var errorMessage: String? {
        errorResource.map { VoiceOverLocalization()($0) }
    }
    private var loadID = UUID()
    private var loadedSource: Source?
    private let paginationCache = EPUBPaginationCache()
    private var activeLoad: (id: UUID, source: Source, task: Task<Void, Never>)?
    private var loadWaiters: Set<UUID> = []

    /// 책의 EPUB을 기존 다운로드 서비스로 준비한다. 명시적으로 전달된 파일은 그대로 연다.
    /// 같은 파일은 재사용하며, force=true인 재시도에서는 다시 연다.
    /// loadID로 요청을 구분해 이전 책의 늦은 준비 결과가 새 책을 덮지 못하게 한다.
    /// - pageLimit: 미리보기처럼 앞부분만 필요하면 그 쪽수를 채울 때까지만 본문을 측정한다.
    ///   저장된 전체 측정 결과가 있으면 그대로 쓰고, 일부만 측정한 결과는 저장하지 않는다.
    func load(book: Book, service: any BookDocumentService, documentURL: URL? = nil,
              force: Bool = false, pageLimit: Int? = nil) async {
        let source = Source(bookID: book.id, storagePath: book.epubStoragePath,
                            documentURL: documentURL, pageLimit: pageLimit)
        let request: (id: UUID, source: Source, task: Task<Void, Never>)
        if !force, let running = activeLoad, running.source == source {
            request = running
            PerformanceSignpost.loadingEvent("EPUB.LoadJoined")
        } else {
            activeLoad?.task.cancel()
            loadWaiters.removeAll()
            let identifier = UUID()
            let task = Task { @MainActor in
                await PerformanceSignpost.$loadingContext.withValue("reader book=\(book.id) request=\(identifier)") {
                    await PerformanceSignpost.measureLoading("EPUB.Load") {
                        await self.prepareDocument(book: book, service: service, documentURL: documentURL,
                                                   force: force, pageLimit: pageLimit)
                    }
                }
            }
            request = (identifier, source, task)
            activeLoad = request
        }
        let waiter = UUID()
        loadWaiters.insert(waiter)
        await withTaskCancellationHandler {
            await request.task.value
        } onCancel: { [weak self] in
            Task { @MainActor in self?.finishWaiting(for: request.id, waiter: waiter, cancelIfEmpty: true) }
        }
        finishWaiting(for: request.id, waiter: waiter, cancelIfEmpty: false)
    }

    private func finishWaiting(for requestID: UUID, waiter: UUID, cancelIfEmpty: Bool) {
        guard let running = activeLoad, running.id == requestID else { return }
        loadWaiters.remove(waiter)
        guard loadWaiters.isEmpty else { return }
        if cancelIfEmpty { running.task.cancel() }
        activeLoad = nil
    }

    private func clearPreparationControllers() {
        preparationControllers.forEach { $0.cancelPreparation() }
        preparationControllers = []
    }

    private func prepareDocument(book: Book, service: any BookDocumentService,
                                 documentURL: URL?, force: Bool, pageLimit: Int?) async {
        let source = Source(bookID: book.id, storagePath: book.epubStoragePath,
                            documentURL: documentURL, pageLimit: pageLimit)
        if !force, document != nil, loadedSource == source {
            PerformanceSignpost.loadingEvent("EPUB.DocumentReused")
            return
        }
        clearPreparationControllers()
        let identifier = UUID()
        loadID = identifier
        document = nil
        errorResource = nil

        do {
            let url = try await PerformanceSignpost.measureLoading("EPUB.FileReady") {
                if let documentURL { return documentURL }
                return try await service.localEPUB(for: book)
            }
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
            let publication = try await PerformanceSignpost.measureLoading("EPUB.Open") {
                let asset = try await retriever.retrieve(url: fileURL).get()
                return try await opener.open(asset: asset, allowUserInteraction: false).get()
            }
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
            PerformanceSignpost.loadingEvent("EPUB.Layout", detail: "fixed=\(server.isFixedLayout) resources=\(readingOrder.count)")
            // 캐시 조회 전에 원본 내용을 확인한다. 경로가 같아도 파일이 다르면 재계산한다.
            let fingerprint = try await PerformanceSignpost.measureLoading("EPUB.Fingerprint") {
                try await EPUBFingerprintStore.shared.fingerprint(for: url)
            }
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
                    sourceURL: url, fingerprint: fingerprint, pages: pages,
                    layout: layout, server: server, fileAccess: fileAccess
                )
                loadedSource = source
                clearPreparationControllers()
                PerformanceSignpost.loadingEvent("EPUB.DocumentReady", detail: "contentPages=\(pages.count)")
                return
            }
            let hrefs = readingOrder.map(\.href)
            let cacheKey = EPUBPaginationCache.Key(
                fingerprint: fingerprint, layoutID: layout.identifier,
                scripts: layout.installScript + "\n" + EPUBLayoutProfile.measureScript + "\n" + layout.pageScript(column: 0),
                rendererVersion: Self.rendererVersion
            )
            // 재시도(force)는 캐시를 건너뛰어 잘못된 계산 결과도 복구할 수 있게 한다.
            let cachedCounts: [Int]?
            if force {
                cachedCounts = nil
                PerformanceSignpost.loadingEvent("EPUB.PaginationCacheBypassed")
            } else {
                cachedCounts = await PerformanceSignpost.measureLoading("EPUB.PaginationCacheRead") {
                    await paginationCache.load(key: cacheKey, hrefs: hrefs, maximumPages: Book.maximumEPUBPageCount)
                }
            }
            try Task.checkCancellation()
            guard loadID == identifier else { return }
            if let cachedCounts {
                reportPagination(cachedCounts, key: cacheKey)
                let pages = cachedCounts.enumerated().flatMap { spineIndex, count in
                    (0..<count).map {
                        EPUBPageLocation(spineIndex: spineIndex, columnIndex: $0, href: hrefs[spineIndex])
                    }
                }
                document = EPUBReadingDocument(
                    sourceURL: url, fingerprint: fingerprint, pages: pages,
                    layout: layout, server: server, fileAccess: fileAccess
                )
                loadedSource = source
                clearPreparationControllers()
                PerformanceSignpost.loadingEvent("EPUB.PaginationCacheHit", detail: "contentPages=\(pages.count)")
                PerformanceSignpost.loadingEvent("EPUB.DocumentReady", detail: "contentPages=\(pages.count)")
                return
            }
            PerformanceSignpost.loadingEvent("EPUB.PaginationCacheMiss")
            // 동시에 두 HTML까지만 측정한다. 순서가 바뀌어 완료돼도 결과는 원래 목차 순서로 조립한다.
            let maximumWorkers = ProcessInfo.processInfo.physicalMemory >= 4 * 1024 * 1024 * 1024 ? 2 : 1
            let controllers = (0..<min(maximumWorkers, readingOrder.count)).map { _ in EPUBHTMLPageController(server: server, layout: layout) }
            PerformanceSignpost.loadingEvent("EPUB.PaginationWorkers", detail: "count=\(controllers.count)")
            preparationControllers = controllers
            func measureHTML(worker: Int, index: Int) async throws -> (Int, Int, Int) {
                try Task.checkCancellation()
                guard self.loadID == identifier else { throw CancellationError() }
                let count = try await PerformanceSignpost.$loadingContext.withValue(
                    "\(PerformanceSignpost.loadingContext) spine=\(index) worker=\(worker)"
                ) { try await controllers[worker].prepare(link: readingOrder[index]) }
                return (worker, index, count)
            }
            let counts: [Int] = try await PerformanceSignpost.measureLoading("EPUB.Pagination") {
                try await withThrowingTaskGroup(of: (Int, Int, Int).self) { group in
                    for worker in controllers.indices {
                        group.addTask { @MainActor in try await measureHTML(worker: worker, index: worker) }
                    }
                    var nextIndex = controllers.count
                    var counts = Array(repeating: 0, count: readingOrder.count)
                    var total = 0
                    for try await (worker, index, count) in group {
                        guard count > 0, total + count <= Book.maximumEPUBPageCount else {
                            throw EPUBReadingError.invalidPagination
                        }
                        counts[index] = count
                        total += count
                        // 미리보기는 첫 HTML부터 이어서 측정한 쪽수가 채워지면 나머지 본문을 측정하지 않는다
                        if let pageLimit {
                            let measured = counts.prefix { $0 > 0 }
                            if measured.count < readingOrder.count, measured.reduce(0, +) >= pageLimit {
                                PerformanceSignpost.loadingEvent(
                                    "EPUB.PaginationStoppedEarly",
                                    detail: "contentPages=\(measured.reduce(0, +)) measuredSpines=\(measured.count)/\(readingOrder.count)"
                                )
                                // 측정 중인 HTML은 바로 중단하고, 중간이 빈 뒤쪽 결과는 버려 쪽 순서가 어긋나지 않게 한다
                                group.cancelAll()
                                controllers.forEach { $0.cancelPreparation() }
                                return Array(measured) + Array(repeating: 0, count: readingOrder.count - measured.count)
                            }
                        }
                        if nextIndex < readingOrder.count {
                            let index = nextIndex
                            nextIndex += 1
                            group.addTask { @MainActor in try await measureHTML(worker: worker, index: index) }
                        }
                    }
                    return counts
                }
            }
            try Task.checkCancellation()
            guard loadID == identifier else { return }
            reportPagination(counts, key: cacheKey)
            let pages = counts.enumerated().flatMap { index, count in
                (0..<count).map { EPUBPageLocation(spineIndex: index, columnIndex: $0, href: hrefs[index]) }
            }
            // 일부만 측정한 결과는 저장하지 않는다 (읽기 화면의 전체 쪽수·메모 위치에 쓰이면 안 됨)
            if !counts.contains(0) {
                let saved = await PerformanceSignpost.measureLoading("EPUB.PaginationCacheWrite") {
                    await paginationCache.save(counts: counts, key: cacheKey, hrefs: hrefs,
                                               maximumPages: Book.maximumEPUBPageCount)
                }
                PerformanceSignpost.loadingEvent("EPUB.PaginationCacheSaved", detail: "saved=\(saved)")
            }
            try Task.checkCancellation()
            guard loadID == identifier else { return }
            document = EPUBReadingDocument(
                sourceURL: url, fingerprint: fingerprint,
                pages: pages, layout: layout, server: server, fileAccess: fileAccess
            )
            loadedSource = source
            clearPreparationControllers()
            PerformanceSignpost.loadingEvent("EPUB.DocumentReady", detail: "contentPages=\(pages.count)")
        } catch is CancellationError {
            PerformanceSignpost.loadingEvent("EPUB.LoadCancelled")
            if loadID == identifier {
                clearPreparationControllers()
            }
        } catch {
            guard loadID == identifier else { return }
            PerformanceSignpost.loadingEvent("EPUB.LoadFailed")
            clearPreparationControllers()
            errorResource = Self.errorResource(for: error)
        }
    }

    /// 서로 다른 OS가 같은 파일·배치 코드를 사용했는지, 어느 HTML에서 쪽수가 갈리는지 비교한다.
    private func reportPagination(_ counts: [Int], key: EPUBPaginationCache.Key) {
        #if DEBUG
        let values: [String: Any] = ["fingerprint": key.fingerprint, "script": key.scriptDigest,
                                    "layout": key.layoutID, "os": key.rendererVersion, "counts": counts]
        if let data = try? JSONSerialization.data(withJSONObject: values, options: [.sortedKeys]),
           let detail = String(data: data, encoding: .utf8) {
            PerformanceSignpost.loadingEvent("EPUB.PaginationDetails", detail: detail)
        }
        #endif
    }

    /// 페이지 나누기 결과를 다시 쓸 수 있는 WebKit 기준 버전 (주·부 버전)
    /// - 전체 버전 문자열(빌드 번호 포함)을 쓰면 보안 패치처럼 화면 배치와 상관없는 업데이트에도 모든 책을 다시 측정함
    /// - 글자 배치가 바뀔 수 있는 26.1 → 26.2 같은 업데이트에서는 다시 측정한다
    private static var rendererVersion: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "\(version.majorVersion).\(version.minorVersion)"
    }

    private static func errorResource(for error: Error) -> LocalizedStringResource {
        if let error = error as? BookDocumentError {
            return switch error {
            case .missingStoragePath: LocalizedStringResource("reading.document.error.missingFileInfo", defaultValue: "책 파일 정보가 없어요.", table: "VoiceOver")
            case .invalidStoragePath: LocalizedStringResource("reading.document.error.invalidPath", defaultValue: "책 파일 경로를 확인해 주세요.", table: "VoiceOver")
            case .invalidFile: LocalizedStringResource("reading.document.error.invalidEPUB", defaultValue: "EPUB 파일을 확인해 주세요.", table: "VoiceOver")
            case .fileTooLarge: LocalizedStringResource("reading.document.error.fileTooLarge", defaultValue: "책 파일이 너무 커서 열 수 없어요.", table: "VoiceOver")
            case .unavailable: LocalizedStringResource("reading.document.error.unavailable", defaultValue: "책 파일을 불러오지 못했어요.", table: "VoiceOver")
            }
        }
        if let error = error as? EPUBReadingError {
            return switch error {
            case .invalidFile: LocalizedStringResource("reading.document.error.invalidFile", defaultValue: "책 파일을 확인해 주세요.", table: "VoiceOver")
            case .noReadableContent: LocalizedStringResource("reading.document.error.empty", defaultValue: "책 본문이 없어요.", table: "VoiceOver")
            case .protectedBook: LocalizedStringResource("reading.document.error.protected", defaultValue: "암호화된 책은 지원하지 않아요.", table: "VoiceOver")
            case .unsupportedLayout: LocalizedStringResource("reading.document.error.layout", defaultValue: "지원하지 않는 책 레이아웃이에요.", table: "VoiceOver")
            case .unsupportedResource: LocalizedStringResource("reading.document.error.resource", defaultValue: "책의 일부 파일을 불러오지 못했어요.", table: "VoiceOver")
            case .unsupportedEncoding: LocalizedStringResource("reading.document.error.encoding", defaultValue: "본문을 읽지 못했어요.", table: "VoiceOver")
            case .resourceTooLarge: LocalizedStringResource("reading.document.error.resourceTooLarge", defaultValue: "책 파일이 너무 커요.", table: "VoiceOver")
            case .invalidPagination: LocalizedStringResource("reading.document.error.pagination", defaultValue: "페이지를 나누지 못했어요.", table: "VoiceOver")
            case .layoutTimedOut: LocalizedStringResource("reading.document.error.timedOut", defaultValue: "책을 여는 시간이 초과됐어요.", table: "VoiceOver")
            case .renderingStopped: LocalizedStringResource("reading.document.error.reopen", defaultValue: "책을 다시 열어 주세요.", table: "VoiceOver")
            }
        }
        return LocalizedStringResource("reading.document.error.invalidFile", defaultValue: "책 파일을 확인해 주세요.", table: "VoiceOver")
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
