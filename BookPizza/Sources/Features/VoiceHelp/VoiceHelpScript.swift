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

// MARK: - 화면별 대본

/// 음성 도움말 대본 (화면마다 하나)
/// - invitation: 신호음 전에 앱이 먼저 하는 말 ("도움말"이라고 말해 달라는 안내)
/// - parts: "도움말"이라고 하면 들려줄 설명. 파트 사이마다 "더 듣기 / 그만"을 물어본다
/// - 영어 대본은 VoiceHelpScript+English.swift
nonisolated struct VoiceHelpScript: Sendable {
    let context: VoiceHelpContext
    let invitation: String
    let parts: [String]

    static func script(for context: VoiceHelpContext, language: VoiceHelpLanguage) -> VoiceHelpScript {
        switch (context, language) {
        case (.welcome, .korean): koreanWelcome
        case (.reading, .korean): koreanReading
        case (.welcome, .english): englishWelcome
        case (.reading, .english): englishReading
        }
    }

    /// 앱 첫 화면 (신규 사용자)
    static let koreanWelcome = VoiceHelpScript(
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
    static let koreanReading = VoiceHelpScript(
        context: .reading,
        invitation: "책 읽는 화면의 사용법을 들으려면 신호음 뒤에 ‘도움말’이라고 말해 주세요.",
        parts: [
            // 1. 페이지 넘기기와 메모
            "지금은 책을 읽는 화면이에요. ‘화면 아래의 이전 페이지, 다음 페이지 버튼’으로 페이지를 넘길 수 있어요. "
                + "책을 읽다가 ‘다음’이나 ‘이전’이라고만 말해도 페이지가 넘어가요. 두 손가락으로 두 번 탭하면 이 음성 명령을 끄거나 켤 수 있어요. "
                + "읽다가 생각이 떠오르면 읽기 도구에서 메모를 남길 수 있어요. "
                + "내 메모를 선택하면 수정하거나 삭제할 수 있어요. "
                + "지금 읽는 페이지에 다른 참여자가 남긴 메모도 확인할 수 있어요.",
            // 2. 필기 숨기기와 대화의 장
            "책 내용에 집중하고 싶다면 ‘필기 숨기기’를 선택해 주세요. "
                + "메모를 다시 확인하려면 ‘필기 보이기’를 선택하면 돼요. "
                + "페이지에 ‘대화의 장 열기’ 버튼이 있다면, 대화를 열어 댓글을 읽거나 내 생각을 남길 수 있어요."
        ]
    )
}

// MARK: - 공통 안내 문구

/// 화면과 상관없이 쓰는 안내 문구 (묻기, 다시 묻기, 끝내기, 페이지 넘기기 결과)
/// - 언어마다 하나씩: VoiceHelpPhrases.phrases(for: .korean / .english)
nonisolated struct VoiceHelpPhrases: Sendable {
    /// 파트 하나를 다 읽고, 다음 파트가 남아 있을 때 묻는 말
    let continuePrompt: String
    /// 마지막 파트까지 다 읽었을 때
    let finishedMessage: String
    /// 사용자가 "그만"이라고 했을 때
    let stoppedMessage: String
    /// 시작 안내 뒤 "도움말"을 못 알아들었을 때 한 번 더 묻는 말
    let retryHelpPrompt: String
    /// 파트 사이에서 "더 듣기 / 그만"을 못 알아들었을 때 한 번 더 묻는 말
    let retryContinuePrompt: String
    /// 안내가 끝날 때 붙이는 말: 나중에 다시 듣는 방법 (매직 탭 = 두 손가락 두 번 탭)
    let replayHint: String
    /// 읽기 화면 다시 듣기 안내 (계속 듣기가 켜져 있을 때): "도움말"이라고 말하면 된다
    let readingReplayHint: String
    /// 읽기 화면 다시 듣기 안내 (사용자가 음성 명령을 껐을 때): 매직 탭으로 켜고 "도움말"
    let readingReplayHintWhenOff: String
    /// 읽기 화면 다시 듣기 안내 (계속 듣기를 못 하는 기기): 매직 탭이 명령 묻기
    let readingCommandModeReplayHint: String
    /// 마이크·음성 인식을 쓸 수 없을 때 (권한 거부, 인식 불가). 뒤에 화면별 다시 듣기 안내를 붙여서 쓴다
    let voiceInputUnavailableMessage: String

    // 읽기 화면 음성 명령 (매직 탭 → 명령)
    /// 매직 탭 직후 (자주 들으니까 짧게)
    let commandPrompt: String
    /// 명령을 못 알아들었을 때 (이때는 할 수 있는 말을 알려준다)
    let retryCommandPrompt: String
    /// 첫 페이지에서 "이전 페이지"
    let firstPageMessage: String
    /// 마지막 페이지에서 "다음 페이지"
    let lastPageMessage: String
    /// 필기 중이거나 넘기는 중이라 지금은 못 넘길 때
    let pageTurnUnavailableMessage: String

    // 읽기 화면 계속 듣기
    /// 처음 한 번: 계속 듣기를 소개
    let continuousListeningIntro: String
    /// 매직 탭으로 켰을 때
    let continuousListeningOnMessage: String
    /// 매직 탭으로 껐을 때
    let continuousListeningOffMessage: String

    static func phrases(for language: VoiceHelpLanguage) -> VoiceHelpPhrases {
        switch language {
        case .korean: korean
        case .english: english
        }
    }

    static let korean: VoiceHelpPhrases = {
        let continuePrompt = "더 들으려면 신호음 뒤에 ‘더 듣기’, 그만 들으려면 ‘그만’이라고 말해 주세요."
        let replayHint = "사용법은 언제든 두 손가락으로 두 번 탭하면 다시 들을 수 있어요."
        return VoiceHelpPhrases(
            continuePrompt: continuePrompt,
            finishedMessage: "안내를 모두 마쳤어요.",
            stoppedMessage: "안내를 그만할게요.",
            retryHelpPrompt: "잘 듣지 못했어요. 사용법을 들으려면 신호음 뒤에 ‘도움말’이라고 말해 주세요.",
            retryContinuePrompt: "잘 듣지 못했어요. " + continuePrompt,
            replayHint: replayHint,
            readingReplayHint: "사용법은 언제든 ‘도움말’이라고 말하면 다시 들을 수 있어요.",
            readingReplayHintWhenOff: "두 손가락으로 두 번 탭해 음성 명령을 켜면, ‘도움말’이라고 말해서 사용법을 다시 들을 수 있어요.",
            readingCommandModeReplayHint: "두 손가락으로 두 번 탭하면 사용법을 다시 듣거나 페이지를 넘길 수 있어요.",
            voiceInputUnavailableMessage: "지금은 말로 대답을 들을 수 없어요.",
            commandPrompt: "명령을 말해 주세요.",
            retryCommandPrompt: "잘 듣지 못했어요. 신호음 뒤에 ‘다음 페이지’, ‘이전 페이지’, ‘도움말’ 중 하나를 말해 주세요.",
            firstPageMessage: "첫 페이지예요.",
            lastPageMessage: "마지막 페이지예요.",
            pageTurnUnavailableMessage: "지금은 페이지를 넘길 수 없어요.",
            continuousListeningIntro: "음성 명령을 켰어요. 책을 읽다가 ‘다음’이나 ‘이전’이라고만 말하면 페이지를 넘길 수 있어요. "
                + "사용법은 ‘도움말’이라고 말하면 들을 수 있고, 두 손가락으로 두 번 탭하면 음성 명령을 끌 수 있어요.",
            continuousListeningOnMessage: "음성 명령을 켰어요. ‘다음’, ‘이전’, ‘도움말’이라고 말해 주세요.",
            continuousListeningOffMessage: "음성 명령을 껐어요. 두 손가락으로 두 번 탭하면 다시 켤 수 있어요."
        )
    }()
}
