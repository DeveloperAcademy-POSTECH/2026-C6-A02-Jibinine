import Foundation

/// 방 전체 평균이 아닌 내 진도율에 따라 피자 제작 단계를 결정한다.
/// 경계 사이의 소수 진도도 빠짐없이 처리한다: 20% 초과부터 소스 단계.
nonisolated enum RoomReadingIllustrationStage: Int, CaseIterable {
    case spinningDough
    case sauce
    case toppings
    case baking
    case baked

    init?(progress: Double?) {
        guard let progress, progress.isFinite else { return nil }
        switch min(max(progress, 0), 1) {
        case ...0.2: self = .spinningDough
        case ...0.4: self = .sauce
        case ...0.6: self = .toppings
        case ...0.8: self = .baking
        default: self = .baked
        }
    }

    func accessibilityDescription(using voiceOver: VoiceOverLocalization) -> String {
        switch self {
        case .spinningDough: voiceOver("room.detail.pizza.stage.spinningDough", "피자 도우 회전 단계")
        case .sauce: voiceOver("room.detail.pizza.stage.sauce", "피자 소스 바르기 단계")
        case .toppings: voiceOver("room.detail.pizza.stage.toppings", "피자 전체 멤버 토핑 올리기 단계")
        case .baking: voiceOver("room.detail.pizza.stage.baking", "피자 화덕에 굽기 단계")
        case .baked: voiceOver("room.detail.pizza.stage.baked", "피자 화덕에서 나온 피자 단계")
        }
    }

    var title: String {
        switch self {
        case .spinningDough: String(localized: "도우 회전")
        case .sauce: String(localized: "소스 바르기")
        case .toppings: String(localized: "전체 멤버 토핑 올리기")
        case .baking: String(localized: "화덕에 굽기")
        case .baked: String(localized: "화덕에서 나온 피자")
        }
    }
}
