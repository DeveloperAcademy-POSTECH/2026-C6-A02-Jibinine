//
//  EPUBFingerprintStore.swift
//  BookPizza
//

import CryptoKit
import Foundation

/// EPUB 원본 해시를 파일 크기·수정 시간과 함께 보관한다.
/// - 이미 받아 둔 책을 열 때마다 파일 전체를 다시 읽지 않도록, 파일이 그대로면 저장된 해시를 사용
/// - actor라서 해시 계산이 메인 스레드를 막지 않음
actor EPUBFingerprintStore {
    static let shared = EPUBFingerprintStore()

    private struct Entry: Codable, Equatable {
        let size: Int
        let modifiedAt: TimeInterval
        let fingerprint: String
    }

    private static let defaultsKey = "EPUBFingerprintStore.entries"
    /// 보관 개수가 계속 늘지 않도록 넘으면 비우고 다시 쌓는다
    private static let maximumEntryCount = 100

    private let defaults: UserDefaults
    private var entries: [String: Entry]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        entries = defaults.data(forKey: Self.defaultsKey)
            .flatMap { try? JSONDecoder().decode([String: Entry].self, from: $0) } ?? [:]
    }

    /// 파일 크기·수정 시간이 저장된 값과 같으면 이전 해시를, 다르면 새로 계산한 해시를 돌려준다.
    func fingerprint(for url: URL) throws -> String {
        let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let size = values.fileSize ?? 0
        let modifiedAt = values.contentModificationDate?.timeIntervalSince1970 ?? 0
        let key = url.standardizedFileURL.path

        if let entry = entries[key], entry.size == size, entry.modifiedAt == modifiedAt {
            return entry.fingerprint
        }

        let fingerprint = try Self.computeFingerprint(url)
        if entries.count >= Self.maximumEntryCount { entries.removeAll() }
        entries[key] = Entry(size: size, modifiedAt: modifiedAt, fingerprint: fingerprint)
        if let data = try? JSONEncoder().encode(entries) {
            defaults.set(data, forKey: Self.defaultsKey)
        }
        return fingerprint
    }

    /// 파일 이름이 같아도 내용이 다르면 다른 판본으로 구분하도록 원본 데이터의 해시를 만든다.
    private static func computeFingerprint(_ url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hash = SHA256()
        while let data = try handle.read(upToCount: 1024 * 1024), !data.isEmpty {
            hash.update(data: data)
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
