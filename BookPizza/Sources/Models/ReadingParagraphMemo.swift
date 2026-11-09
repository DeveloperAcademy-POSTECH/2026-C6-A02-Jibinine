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

    var durationLabel: String {
        let seconds = Int(min(max(duration ?? 0, 0), 86_400).rounded())
        return seconds >= 60 ? "\(seconds / 60)분 \(seconds % 60)초" : "\(seconds)초"
    }
}
