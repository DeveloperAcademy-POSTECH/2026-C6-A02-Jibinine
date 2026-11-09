import Foundation

/// 문단별 VoiceOver 목록에 전달하는 로컬 표시 정보. Firestore에 따로 저장하지 않는다.
nonisolated struct ReadingParagraphMemo: Identifiable, Equatable {
    enum Kind: String { case text, audio, discussion }

    let id: String
    let sourceID: String
    let kind: Kind
    let authorName: String
    let title: String
    let body: String
    let duration: Double?
    /// 기존 메모와 같은 600×800 캔버스의 비율 좌표. 텍스트·음성은 상자 중심을 사용한다.
    let x: Double
    let y: Double

    var accessibilityLabel: String {
        switch kind {
        case .text: "\(authorName)님의 텍스트 메모"
        case .audio: "\(authorName)님의 음성 메모, \(durationLabel)"
        case .discussion: "\(authorName)님이 연 대화의 장, \(title)"
        }
    }

    /// 목록의 항목에 초점이 오면 별도 탭 없이 작성자와 전체 내용을 읽는다.
    /// 음성은 길이를 안내하고 사용자가 재생을 선택하도록 둔다.
    var accessibilityReadingLabel: String {
        switch kind {
        case .text, .discussion: "\(accessibilityLabel). \(body)"
        case .audio: accessibilityLabel
        }
    }

    var durationLabel: String {
        let seconds = Int(min(max(duration ?? 0, 0), 86_400).rounded())
        return seconds >= 60 ? "\(seconds / 60)분 \(seconds % 60)초" : "\(seconds)초"
    }
}
