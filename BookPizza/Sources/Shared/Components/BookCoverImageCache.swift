//
//  BookCoverImageCache.swift
//  BookPizza
//

import Foundation
import UIKit

/// 원격 책 표지를 앱 실행 중 재사용하고, 같은 URL의 동시 다운로드를 하나로 합칩니다.
actor BookCoverImageCache {
    static let shared = BookCoverImageCache()

    private let images = NSCache<NSURL, UIImage>()
    private var downloads: [URL: Task<UIImage, Error>] = [:]

    private init() {
        images.countLimit = CachePolicy.maximumImageCount
        images.totalCostLimit = CachePolicy.maximumMemoryCost
    }

    func image(for url: URL) async throws -> UIImage {
        if let cachedImage = images.object(forKey: url as NSURL) {
            return cachedImage
        }

        if let download = downloads[url] {
            return try await download.value
        }

        let download = Task {
            var request = URLRequest(url: url)
            request.cachePolicy = .returnCacheDataElseLoad

            let (data, response) = try await URLSession.shared.data(for: request)
            guard let response = response as? HTTPURLResponse,
                  (200...299).contains(response.statusCode),
                  !data.isEmpty,
                  data.count <= CachePolicy.maximumDownloadSize,
                  let image = UIImage(data: data) else {
                throw BookCoverImageError.invalidResponse
            }

            return image
        }

        downloads[url] = download
        defer { downloads[url] = nil }

        let image = try await download.value
        images.setObject(image, forKey: url as NSURL, cost: image.memoryCost)
        return image
    }
}

private extension UIImage {
    var memoryCost: Int {
        guard let cgImage else { return 0 }
        return cgImage.bytesPerRow * cgImage.height
    }
}

private enum BookCoverImageError: Error {
    case invalidResponse
}

private enum CachePolicy {
    static let maximumImageCount = 100
    static let maximumMemoryCost = 32 * 1024 * 1024
    static let maximumDownloadSize = 5 * 1024 * 1024
}
