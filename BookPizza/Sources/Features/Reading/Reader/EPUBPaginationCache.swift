import CryptoKit
import Foundation

/// WebView 자체가 아닌 HTML별 페이지 수만 디스크에 저장한다.
/// 파일·레이아웃 스크립트·OS가 달라지면 다른 캐시를 사용하며 필기 판본 ID는 바꾸지 않는다.
actor EPUBPaginationCache {
    nonisolated struct Key: Codable, Equatable {
        let fingerprint: String
        let layoutID: String
        let scriptDigest: String
        let rendererVersion: String

        init(fingerprint: String, layoutID: String, scripts: String, rendererVersion: String) {
            self.fingerprint = fingerprint
            self.layoutID = layoutID
            scriptDigest = SHA256.hash(data: Data(scripts.utf8))
                .map { String(format: "%02x", $0) }.joined()
            self.rendererVersion = rendererVersion
        }
    }

    private struct Entry: Codable {
        let version: Int
        let key: Key
        let hrefs: [String]
        let counts: [Int]
    }

    private let directory: URL?
    private let maximumEntrySize = 2 * 1024 * 1024

    init(directory: URL? = nil) {
        self.directory = directory ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)
            .first?.appendingPathComponent("EPUBPagination", isDirectory: true)
    }

    func load(key: Key, hrefs: [String], maximumPages: Int) -> [Int]? {
        guard let url = fileURL(for: key),
              let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size > 0, size <= maximumEntrySize,
              let data = try? Data(contentsOf: url),
              let entry = try? JSONDecoder().decode(Entry.self, from: data),
              entry.version == 1, entry.key == key, entry.hrefs == hrefs,
              valid(entry.counts, hrefs: hrefs, maximumPages: maximumPages) else { return nil }
        return entry.counts
    }

    /// 캐시 저장 실패가 책 열기를 실패시키지 않도록 성공 여부만 반환한다.
    func save(counts: [Int], key: Key, hrefs: [String], maximumPages: Int) -> Bool {
        guard valid(counts, hrefs: hrefs, maximumPages: maximumPages),
              let directory, let url = fileURL(for: key) else { return false }
        do {
            let data = try JSONEncoder().encode(Entry(version: 1, key: key, hrefs: hrefs, counts: counts))
            guard data.count <= maximumEntrySize else { return false }
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    private func valid(_ counts: [Int], hrefs: [String], maximumPages: Int) -> Bool {
        guard maximumPages > 0, !hrefs.isEmpty, hrefs.count <= maximumPages,
              counts.count == hrefs.count else { return false }
        var total = 0
        for count in counts {
            guard count > 0, count <= maximumPages - total else { return false }
            total += count
        }
        return true
    }

    private func fileURL(for key: Key) -> URL? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let directory, let data = try? encoder.encode(key) else { return nil }
        let filename = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(filename).appendingPathExtension("json")
    }
}
