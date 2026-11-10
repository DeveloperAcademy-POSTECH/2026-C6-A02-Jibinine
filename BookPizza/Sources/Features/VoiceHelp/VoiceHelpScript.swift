//
//  VoiceHelpScript.swift
//  BookPizza
//
//  Created by kosoobin on 11/9/26.
//

import Foundation

/// 음성 도움말을 들려주는 곳
nonisolated enum VoiceHelpContext: String, CaseIterable, Sendable {
    /// 앱 첫 화면 (처음 쓰는 사용자)
    case welcome
    /// 책 읽는 화면
    case reading
}

/// 음성 도움말 대본
/// - invitation: 신호음 전에 앱이 먼저 하는 말 ("도움말"이라고 말해 달라는 안내)
/// - parts: "도움말"이라고 하면 들려줄 설명. 파트 사이마다 "더 듣기 / 그만"을 물어본다
nonisolated struct VoiceHelpScript: Sendable {
    let context: VoiceHelpContext
    let invitation: String
    let parts: [String]

    /// 파트 하나를 다 읽고, 다음 파트가 남아 있을 때 묻는 말
    static let continuePrompt = "더 들으려면 신호음 뒤에 ‘더 듣기’, 그만 들으려면 ‘그만’이라고 말해 주세요."
    /// 마지막 파트까지 다 읽었을 때
    static let finishedMessage = "안내를 모두 마쳤어요."
    /// 사용자가 "그만"이라고 했을 때
    static let stoppedMessage = "안내를 그만할게요."
    /// 시작 안내 뒤 "도움말"을 못 알아들었을 때 한 번 더 묻는 말
    static let retryHelpPrompt = "잘 듣지 못했어요. 사용법을 들으려면 신호음 뒤에 ‘도움말’이라고 말해 주세요."
    /// 파트 사이에서 "더 듣기 / 그만"을 못 알아들었을 때 한 번 더 묻는 말
    static let retryContinuePrompt = "잘 듣지 못했어요. " + continuePrompt
    /// 안내가 끝날 때 붙이는 말: 나중에 다시 듣는 방법 (매직 탭 = 두 손가락 두 번 탭)
    static let replayHint = "사용법은 언제든 두 손가락으로 두 번 탭하면 다시 들을 수 있어요."
    /// 마이크·음성 인식을 쓸 수 없을 때 (권한 거부, 인식 불가)
    static let voiceInputUnavailableMessage = "지금은 말로 대답을 들을 수 없어요. " + replayHint

    static func script(for context: VoiceHelpContext) -> VoiceHelpScript {
        switch context {
        case .welcome: welcome
        case .reading: reading
        }
    }

    /// 앱 첫 화면 (신규 사용자)
    static let welcome = VoiceHelpScript(
        context: .welcome,
        invitation: "리토에 오신 걸 환영해요. 사용법을 들으려면 신호음 뒤에 ‘도움말’이라고 말해 주세요.",
        parts: [
            // 1. 리토가 어떤 앱인지
            "리토에서는 친구와 같은 책을 각자의 속도로 읽고, 책에 남긴 메모를 서로 볼 수 있어요. "
                + "초대 코드가 있다면 친구의 방에 참여할 수 있어요.",
            // 2. 시작하는 방법과 탭 구성
            "먼저 회원가입 및 로그인을 해주세요. "
                + "홈에서 최근 진행 중인 교환독서 방과 함께 구운 피자와 알림을 볼 수 있어요. "
                + "책장에서 친구와 함께 진행할 교환독서 책을 고를 수 있어요.",
            // 3. 다음에 할 일
            "교환독서 방을 만들거나, 초대 코드로 친구의 방에 참여해 주세요."
        ]
    )

    /// 책 읽는 화면
    static let reading = VoiceHelpScript(
        context: .reading,
        invitation: "책 읽는 화면의 사용법을 들으려면 신호음 뒤에 ‘도움말’이라고 말해 주세요.",
        parts: [
            // 1. 페이지 넘기기와 메모
            "지금은 책을 읽는 화면이에요. ‘화면 아래의 이전 페이지, 다음 페이지 버튼’으로 페이지를 넘길 수 있어요. "
                + "읽다가 생각이 떠오르면 읽기 도구에서 메모를 남길 수 있어요. "
                + "지금 읽는 페이지에 다른 참여자가 남긴 메모도 확인할 수 있어요.",
            // 2. 필기 숨기기와 대화의 장
            "책 내용에 집중하고 싶다면 ‘필기 숨기기’를 선택해 주세요. "
                + "메모를 다시 확인하려면 ‘필기 보이기’를 선택하면 돼요. "
                + "페이지에 ‘대화의 장 열기’ 버튼이 있다면, 대화를 열어 댓글을 읽거나 내 생각을 남길 수 있어요."
        ]
    )
}

/// 사용자가 말로 하는 명령
nonisolated enum VoiceHelpCommand: CaseIterable, Sendable {
    /// "도움말" → 설명 시작
    case help
    /// "더 듣기" → 다음 파트
    case more
    /// "그만" → 설명 종료
    case stop

    /// 이 명령으로 알아들을 말들 (띄어쓰기는 무시하고, 포함되어 있으면 인정)
    /// - 짧은 말은 인식기가 조금씩 다르게 적는 경우가 많아서 앞부분·비슷한 표기도 함께 받는다
    ///   예) "도움말" → "도움 말", "도움", "더 듣기" → "더드기", "더 들어"
    var keywords: [String] {
        switch self {
        case .help: ["도움", "도음말", "사용법"]
        // "다음"은 넣지 않는다: VoiceOver가 읽는 "다음 페이지" 같은 말에 잘못 반응할 수 있어서
        case .more: ["더듣", "더드", "더들", "더드끼", "터듣기", "더듣끼", "계속"]
        case .stop: ["그만", "그마", "됐어", "멈춰", "멈춤"]
        }
    }

    /// 음성 인식기에 "이런 말이 나올 수 있어요"라고 미리 알려줄 표현 (실제로 말하는 형태)
    /// - SFSpeechRecognitionRequest.contextualStrings에 넣으면 짧은 단어를 더 잘 알아듣는다ㄱ
    var spokenPhrases: [String] {
        switch self {
        case .help: ["도움말"]
        case .more: ["더 듣기", "계속"]
        case .stop: ["그만", "그만하기"]
        }
    }

    /// 인식한 문장에서 지금 받을 수 있는 명령을 찾는다
    /// - allowed: 지금 단계에서 받을 명령 (예: 처음에는 .help만, 파트 사이에는 .more, .stop)
    /// - "그만"을 먼저 확인한다: "더 듣기 그만"처럼 섞여 들리면 멈추는 쪽이 안전하다
    static func match(_ transcript: String, allowed: Set<VoiceHelpCommand>) -> VoiceHelpCommand? {
        let normalized = transcript.filter { !$0.isWhitespace }
        let order: [VoiceHelpCommand] = [.stop, .more, .help]
        return order.first { command in
            allowed.contains(command) && command.keywords.contains { normalized.contains($0) }
        }
    }
}
