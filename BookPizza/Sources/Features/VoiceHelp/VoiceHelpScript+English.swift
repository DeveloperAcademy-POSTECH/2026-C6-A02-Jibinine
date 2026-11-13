//
//  VoiceHelpScript+English.swift
//  BookPizza
//
//  Created by kosoobin on 11/10/26.
//

import Foundation

// 기기 언어가 영어일 때 쓰는 대본과 안내 문구
// - 한국어 대본(VoiceHelpScript.swift)과 내용·순서를 맞춘다
// - 화면 버튼 이름은 한국어 그대로라서, 영어 대본에서는 버튼이 하는 일을 영어로 설명한다

nonisolated extension VoiceHelpScript {
    /// 앱 첫 화면 (신규 사용자)
    static let englishWelcome = VoiceHelpScript(
        context: .welcome,
        invitation: "Welcome to RETO. To hear how to use the app, say ‘help’ after the beep.",
        parts: [
            // 1. 리토가 어떤 앱인지
            "With RETO, you and your friends read the same book, each at your own pace, "
                + "and see the notes you leave in the book. "
                + "If you have an invitation code, you can join a friend’s room.",
            // 2. 시작하는 방법과 탭 구성
            "First, sign up and log in. "
                + "On Home, you can see your recent exchange reading rooms, the pizzas you baked together, and your notifications. "
                + "In Bookcase, you can choose a book to read with your friends.",
            // 3. 다음에 할 일
            "Create an exchange reading room, or join a friend’s room with an invitation code."
        ]
    )

    /// 책 읽는 화면
    static let englishReading = VoiceHelpScript(
        context: .reading,
        invitation: "To hear how to use the reading screen, say ‘help’ after the beep.",
        parts: [
            // 1. 페이지 넘기기와 메모
            "This is the reading screen. Use the previous page and next page buttons at the bottom of the screen to turn pages. "
                + "While reading, you can also just say ‘next’ or ‘previous’ to turn the page. "
                + "Double-tap with two fingers to turn these voice commands off or on. "
                + "When a thought comes to mind, you can leave a note with the reading tools. "
                + "Select your own notes to edit or delete them. "
                + "You can also check the notes other members left on this page.",
            // 2. 필기 숨기기와 대화의 장
            "To focus on the text, choose the button that hides notes. "
                + "To see the notes again, choose the button that shows notes. "
                + "If a page has a button to open the discussion, you can open it to read comments or share your thoughts."
        ]
    )
}

nonisolated extension VoiceHelpPhrases {
    static let english: VoiceHelpPhrases = {
        let continuePrompt = "To keep listening, say ‘more’ after the beep. To stop, say ‘stop’."
        let replayHint = "You can hear these instructions again anytime by double-tapping with two fingers."
        return VoiceHelpPhrases(
            continuePrompt: continuePrompt,
            finishedMessage: "That’s all for now.",
            stoppedMessage: "Okay, I’ll stop here.",
            retryHelpPrompt: "Sorry, I didn’t catch that. To hear how to use the app, say ‘help’ after the beep.",
            retryContinuePrompt: "Sorry, I didn’t catch that. " + continuePrompt,
            replayHint: replayHint,
            readingReplayHint: "Say ‘help’ anytime to hear these instructions again.",
            readingReplayHintWhenOff: "Double-tap with two fingers to turn voice commands on, then say ‘help’ to hear these instructions again.",
            readingCommandModeReplayHint: "Double-tap with two fingers anytime to hear these instructions again or to turn the page.",
            voiceInputUnavailableMessage: "I can’t take voice answers right now.",
            commandPrompt: "Say a command.",
            retryCommandPrompt: "Sorry, I didn’t catch that. After the beep, say ‘next page’, ‘previous page’, or ‘help’.",
            firstPageMessage: "This is the first page.",
            lastPageMessage: "This is the last page.",
            pageTurnUnavailableMessage: "I can’t turn the page right now.",
            continuousListeningIntro: "Voice commands are on. While reading, just say ‘next’ or ‘previous’ to turn the page. "
                + "Say ‘help’ to hear how to use this screen, and double-tap with two fingers to turn voice commands off.",
            continuousListeningOnMessage: "Voice commands are on. Say ‘next’, ‘previous’, or ‘help’.",
            continuousListeningOffMessage: "Voice commands are off. Double-tap with two fingers to turn them back on."
        )
    }()
}
