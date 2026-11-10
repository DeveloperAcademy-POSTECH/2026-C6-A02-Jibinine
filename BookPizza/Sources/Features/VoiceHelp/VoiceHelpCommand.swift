//
//  VoiceHelpCommand.swift
//  BookPizza
//
//  Created by kosoobin on 11/10/26.
//

import Foundation

/// 사용자가 말로 하는 명령
/// - 언제 어떤 명령을 받을지는 VoiceHelpCoordinator가 정한다 (allowed)
nonisolated enum VoiceHelpCommand: CaseIterable, Sendable {
    /// "도움말" / "help" → 설명 시작
    case help
    /// "더 듣기" / "more" → 다음 파트
    case more
    /// "그만" / "stop" → 설명 종료
    case stop
    /// "다음 페이지" / "next page" → 읽기 화면에서 다음 페이지로
    case nextPage
    /// "이전 페이지" / "previous page" → 읽기 화면에서 이전 페이지로
    case previousPage

    /// 이 명령으로 알아들을 말들 (띄어쓰기·문장부호·대소문자는 무시하고, 포함되어 있으면 인정)
    /// - 짧은 말은 인식기가 조금씩 다르게 적는 경우가 많아서 앞부분·비슷한 표기도 함께 받는다
    ///   예) "도움말" → "도움 말", "도움" / "더 듣기" → "더드기", "더 들어"
    func keywords(in language: VoiceHelpLanguage) -> [String] {
        switch (self, language) {
        case (.help, .korean): ["도움", "도음말", "사용법"]
        // "다음"은 넣지 않는다: "다음 페이지" 명령과 헷갈리고, VoiceOver가 읽는 말에 잘못 반응할 수 있어서
        case (.more, .korean): ["더듣", "더드", "더들", "더드끼", "터듣기", "더듣끼", "계속"]
        case (.stop, .korean): ["그만", "그마", "됐어", "멈춰", "멈춤"]
        // "다음"만 들려도 인정: 이 명령을 받을 때는 "더 듣기"를 같이 받지 않아서 헷갈리지 않는다
        case (.nextPage, .korean): ["다음", "넘겨"]
        case (.previousPage, .korean): ["이전", "이전페이지", "전페이지", "전장", "앞페이지", "앞장"]

        case (.help, .english): ["help"]
        case (.more, .english): ["more", "continue", "keepgoing", "goon"]
        case (.stop, .english): ["stop", "enough", "thatsall", "quit"]
        case (.nextPage, .english): ["next", "next page", "forward"]
        case (.previousPage, .english): ["previous", "previous page", "back"]
        }
    }

    /// 음성 인식기에 "이런 말이 나올 수 있어요"라고 미리 알려줄 표현 (실제로 말하는 형태)
    /// - SFSpeechRecognitionRequest.contextualStrings에 넣으면 짧은 단어를 더 잘 알아듣는다
    func spokenPhrases(in language: VoiceHelpLanguage) -> [String] {
        switch (self, language) {
        case (.help, .korean): ["도움말"]
        case (.more, .korean): ["더 듣기", "계속"]
        case (.stop, .korean): ["그만", "그만하기"]
        case (.nextPage, .korean): ["다음 페이지"]
        case (.previousPage, .korean): ["이전 페이지"]

        case (.help, .english): ["help"]
        case (.more, .english): ["more", "continue"]
        case (.stop, .english): ["stop"]
        case (.nextPage, .english): ["next page", "next"]
        case (.previousPage, .english): ["previous page", "previous", "back"]
        }
    }

    /// 확인하는 순서
    /// - "그만"을 먼저: "더 듣기 그만"처럼 섞여 들리면 멈추는 쪽이 안전하다
    /// - "이전"을 "다음"보다 먼저: "이전 페이지로 넘겨"에 "넘겨"(다음)도 들어 있어서
    private static let matchingOrder: [VoiceHelpCommand] = [.stop, .previousPage, .nextPage, .more, .help]

    /// 인식한 문장에서 지금 받을 수 있는 명령을 찾는다
    /// - allowed: 지금 단계에서 받을 명령 (예: 처음에는 .help만, 파트 사이에는 .more, .stop)
    static func match(
        _ transcript: String,
        allowed: Set<VoiceHelpCommand>,
        language: VoiceHelpLanguage
    ) -> VoiceHelpCommand? {
        let normalized = normalize(transcript)
        return matchingOrder.first { command in
            allowed.contains(command)
                && command.keywords(in: language).contains { normalized.contains(normalize($0)) }
        }
    }

    // MARK: - 계속 듣기 (명령만 따로 말했을 때)

    /// 계속 듣기에서 "이 말만 들렸을 때" 명령으로 인정할 표현
    /// - 포함이 아니라 똑같아야 한다: VoiceOver가 읽는 본문 문장 속 "다음"에는 반응하지 않게
    /// - 띄어쓰기·문장부호·대소문자는 무시한다 ("Next." = "next", "다음 페이지" = "다음페이지")
    func standalonePhrases(in language: VoiceHelpLanguage) -> [String] {
        switch (self, language) {
        case (.nextPage, .korean): ["다음", "다음페이지", "다음장", "다음쪽", "다음으로", "넘겨", "넘겨줘"]
        case (.previousPage, .korean): ["이전", "이전페이지", "이전장", "이전쪽", "이전으로", "앞페이지", "앞장", "전페이지"]
        case (.help, .korean): ["도움말", "도음말", "도움", "사용법"]
        case (.more, .korean): ["더듣기", "계속"]
        case (.stop, .korean): ["그만", "그만하기"]

        case (.nextPage, .english): ["next", "nextpage"]
        case (.previousPage, .english): ["previous", "previouspage", "back", "goback"]
        case (.help, .english): ["help"]
        case (.more, .english): ["more", "continue"]
        case (.stop, .english): ["stop"]
        }
    }

    /// 들린 말 한 덩어리 전체가 받을 수 있는 명령과 똑같으면 그 명령
    static func matchStandalone(
        _ transcript: String,
        allowed: Set<VoiceHelpCommand>,
        language: VoiceHelpLanguage
    ) -> VoiceHelpCommand? {
        let normalized = normalize(transcript)
        guard !normalized.isEmpty else { return nil }
        return matchingOrder.first { command in
            allowed.contains(command)
                && command.standalonePhrases(in: language).contains { normalize($0) == normalized }
        }
    }

    /// 글자·숫자만 남기고 소문자로 ("That's all" → "thatsall", "다음 페이지." → "다음페이지")
    private static func normalize(_ text: String) -> String {
        String(text.lowercased().filter { $0.isLetter || $0.isNumber })
    }
}
