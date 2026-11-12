//
//  EPUBPrefetcher.swift
//  BookPizza
//

import Foundation
import Network

/// 책 상세·방 상세에 머무는 동안 EPUB을 미리 받아 둔다.
/// - 미리보기·이어읽기를 눌렀을 때 다운로드를 기다리지 않게 하기 위함
/// - 셀룰러·저데이터 모드에서는 데이터 사용을 줄이기 위해 받지 않는다 (누르면 그때 받음)
/// - 이미 받아 둔 책은 기기 파일만 확인하고 끝난다
nonisolated enum EPUBPrefetcher {
    static func prefetch(_ book: Book, using service: any BookDocumentService) async {
        guard let path = book.epubStoragePath, !path.isEmpty,
              await isInexpensiveNetwork() else { return }
        // 실패해도 책을 열 때 다시 받으므로 결과는 무시한다
        _ = try? await service.localEPUB(for: book)
    }

    /// Wi-Fi처럼 데이터 요금 걱정이 없는 연결인지 (저데이터 모드 제외)
    private static func isInexpensiveNetwork() async -> Bool {
        await withCheckedContinuation { continuation in
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { path in
                monitor.cancel()
                continuation.resume(returning: path.status == .satisfied && !path.isExpensive && !path.isConstrained)
            }
            monitor.start(queue: DispatchQueue(label: "EPUBPrefetcher.network"))
        }
    }
}
