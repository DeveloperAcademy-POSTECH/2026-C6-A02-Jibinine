//
//  InviteCode.swift
//  BookPizza
//
//  Created by kosoobin on 10/19/26.
//

import Foundation

/// 교환독서 방 초대코드 규칙 (생성 + 입력 정리 + 검사)
/// - 형식: 대문자 + 숫자 6자리 (예: FA9283)
/// - 헷갈리는 글자 0/O, 1/I는 빼서 32글자만 사용 → 32^6 = 약 10억 7천만 가지
/// - 코드를 "만드는" 것은 앱이 하고, Firestore는 저장·검색·중복 확인만 함
nonisolated enum InviteCode {
    static let length = 6

    /// 초대코드에 쓰는 글자 32개 (0, O, 1, I 제외)
    static let characters: [Character] = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")

    /// 입력 검사용 (Set은 포함 여부를 바로 찾을 수 있음)
    private static let allowedCharacters = Set(characters) // Set으로 값을 해시로 찾아서 바로 확인
    // Set: 중복되지 않는 유일한 값들을 순서 없이 저장하는 컬렉션
    // 긍까 정렬 안됐고, 중복 허용 안함. 해시를 통해 저장하기 때문에 저장되는 자료형은 Hashble 프로토콜 준수해야 됨.

    // MARK: - 생성

    /// 무작위 초대코드 하나 만들기
    /// - 중복 여부는 모름 → 저장 전에 RoomService에서 이미 쓰는 코드인지 확인
    /// - 중복 여부는
    static func make() -> String {
        String((0..<length).map { _ in characters.randomElement()! })
    }

    // MARK: - 입력 정리 / 검사

    /// 사용자가 입력한 문자열을 초대코드 형식으로 정리
    /// - 소문자 → 대문자 ("fa9283" → "FA9283")
    /// - 허용되지 않은 글자(공백, 하이픈, 한글, 0/O/1/I 등)는 버림 ("FA-92 83" → "FA9283")
    /// - 최대 6자까지만 ("FA92831" → "FA9283")
    static func normalize(_ input: String) -> String {
        let filtered = input.uppercased().filter { allowedCharacters.contains($0) } // 그래서 만약 배열이었다면 순회 탐색을 했겠지만, 해시라서 시간 복잡도 O(1)
        return String(filtered.prefix(length))
    }

    /// 정리된 코드가 6자리 다 찼고 허용된 글자로만 되어 있는지 ("입장하기" 버튼 활성화 조건)
    static func isComplete(_ code: String) -> Bool {
        code.count == length && code.allSatisfy { allowedCharacters.contains($0) } // allSatisfy: 모든 글자가 조건을 만족하는지 검사 -> 그래서 공백이나 - 이런 허용 안되는 글자 OUT
    }
}
