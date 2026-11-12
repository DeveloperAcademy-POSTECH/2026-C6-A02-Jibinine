//
//  BookCoverImageCache.swift
//  BookPizza
//

import CryptoKit
import Foundation
import ImageIO
import UIKit

/// 원격 책 표지를 앱 실행 중 재사용하고, 같은 URL의 동시 다운로드를 하나로 합칩니다.
actor BookCoverImageCache {
    static let shared = BookCoverImageCache()

    /// 화면이 바로 꺼내 쓸 수 있도록 actor 밖에서도 읽는 메모리 캐시
    private nonisolated let images = BookCoverMemoryCache(
        countLimit: CachePolicy.maximumImageCount,
        costLimit: CachePolicy.maximumMemoryCost
    )
    private var downloads: [URL: Task<UIImage, Error>] = [:]

    private init() {}

    /// 이미 받아 둔 표지를 기다림 없이 바로 꺼낸다 (없으면 nil)
    /// - 표지 뷰가 다시 만들어질 때 로딩 표시 없이 첫 화면부터 표지를 그리기 위해 사용
    nonisolated func cachedImage(for url: URL) -> UIImage? {
        images.image(for: url)
    }

    /// 곧 보일 표지를 미리 받아 둔다. 실패해도 화면에 나타날 때 다시 시도하므로 무시한다.
    func prefetch(_ urls: [URL]) async {
        await withTaskGroup(of: Void.self) { group in
            for url in urls where images.image(for: url) == nil {
                group.addTask { _ = try? await self.image(for: url) }
            }
        }
    }

    func image(for url: URL) async throws -> UIImage {
        if let cachedImage = images.image(for: url) {
            return cachedImage
        }

        if let download = downloads[url] {
            return try await download.value
        }

        // 디스크 읽기·다운로드·디코딩을 actor·메인 스레드 밖에서 처리
        let download = Task.detached(priority: .userInitiated) {
            // 앱을 다시 켜도 한 번 받은 표지는 다시 받지 않는다
            if let data = BookCoverDiskCache.data(for: url),
               let image = Self.downsampledImage(from: data) {
                return image
            }

            var request = URLRequest(url: url)
            request.cachePolicy = .returnCacheDataElseLoad

            let (data, response) = try await URLSession.shared.data(for: request)
            guard let response = response as? HTTPURLResponse,
                  (200...299).contains(response.statusCode),
                  !data.isEmpty,
                  data.count <= CachePolicy.maximumDownloadSize,
                  let image = Self.downsampledImage(from: data) else {
                throw BookCoverImageError.invalidResponse
            }

            BookCoverDiskCache.store(image, for: url)
            return image
        }

        downloads[url] = download
        defer { downloads[url] = nil }

        let image = try await download.value
        images.store(image, for: url)
        return image
    }

    /// 원본(최대 5MB)을 화면 표시 크기에 맞게 줄이고, 그리기 전에 미리 디코딩한다.
    /// - 원본 그대로 두면 메모리 캐시가 금방 차서 앞서 본 표지가 밀려나고, 화면을 그릴 때 디코딩해 스크롤이 끊길 수 있음
    nonisolated static func downsampledImage(from data: Data) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }

        let thumbnailOptions = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: CachePolicy.maximumPixelSize,
        ] as CFDictionary
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions) else { return nil }
        return UIImage(cgImage: image)
    }
}

/// NSCache는 내부적으로 여러 스레드에서 안전하게 쓸 수 있어 @unchecked Sendable로 감싼다
nonisolated private final class BookCoverMemoryCache: @unchecked Sendable {
    private let images = NSCache<NSURL, UIImage>()

    init(countLimit: Int, costLimit: Int) {
        images.countLimit = countLimit
        images.totalCostLimit = costLimit
    }

    func image(for url: URL) -> UIImage? {
        images.object(forKey: url as NSURL)
    }

    func store(_ image: UIImage, for url: URL) {
        images.setObject(image, forKey: url as NSURL, cost: image.memoryCost)
    }
}

/// 줄인 표지를 앱 캐시 폴더(Library/Caches/BookCovers)에 보관
/// - Storage 응답이 캐시하지 않도록(max-age=0) 되어 있어 기본 URL 캐시로는 앱을 다시 켜면 다시 받게 됨
/// - 캐시 폴더라 기기 저장 공간이 부족하면 시스템이 지울 수 있고, 그때는 다시 받는다
nonisolated private enum BookCoverDiskCache {
    private static let directory: URL? = {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            return nil
        }
        let directory = caches.appendingPathComponent("BookCovers", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }()

    /// 표지 파일이 바뀌면 다운로드 URL의 토큰도 바뀌므로 URL 전체를 파일 이름 기준으로 쓴다
    private static func fileURL(for url: URL) -> URL? {
        let digest = SHA256.hash(data: Data(url.absoluteString.utf8))
        let name = digest.map { String(format: "%02x", $0) }.joined()
        return directory?.appendingPathComponent(name)
    }

    static func data(for url: URL) -> Data? {
        guard let fileURL = fileURL(for: url) else { return nil }
        return try? Data(contentsOf: fileURL)
    }

    /// 투명 영역이 있는 표지는 PNG, 나머지는 용량이 작은 JPEG로 저장한다
    static func store(_ image: UIImage, for url: URL) {
        guard let fileURL = fileURL(for: url) else { return }
        let data = image.hasAlpha ? image.pngData() : image.jpegData(compressionQuality: 0.85)
        try? data?.write(to: fileURL, options: .atomic)
    }
}

nonisolated private extension UIImage {
    var hasAlpha: Bool {
        switch cgImage?.alphaInfo {
        case .first, .last, .premultipliedFirst, .premultipliedLast: true
        default: false
        }
    }

    var memoryCost: Int {
        guard let cgImage else { return 0 }
        return cgImage.bytesPerRow * cgImage.height
    }
}

private enum BookCoverImageError: Error {
    case invalidResponse
}

nonisolated private enum CachePolicy {
    static let maximumImageCount = 100
    static let maximumMemoryCost = 32 * 1024 * 1024
    static let maximumDownloadSize = 5 * 1024 * 1024
    /// 가장 큰 표지(세로 231pt)를 3배 화면에서 그려도 충분한 긴 변 픽셀 수
    static let maximumPixelSize = 720
}
