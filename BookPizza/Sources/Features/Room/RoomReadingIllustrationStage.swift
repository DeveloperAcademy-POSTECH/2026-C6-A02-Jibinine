import Foundation

/// 방 전체 평균이 아닌 내 진도율에 따라 피자 제작 단계를 결정한다.
/// 경계 사이의 소수 진도도 빠짐없이 처리한다: 20% 초과부터 소스 단계.
nonisolated enum RoomReadingIllustrationStage: Int, CaseIterable {
    case spinningDough
    case sauce
    case halfToppings
    case allToppings
    case baking

    init?(progress: Double?) {
        guard let progress, progress.isFinite else { return nil }
        switch min(max(progress, 0), 1) {
        case ...0.2: self = .spinningDough
        case ...0.4: self = .sauce
        case ...0.6: self = .halfToppings
        case ...0.8: self = .allToppings
        default: self = .baking
        }
    }

    var title: String {
        switch self {
        case .spinningDough: "도우 회전"
        case .sauce: "소스 바르기"
        case .halfToppings: "전체 멤버 토핑 절반 올리기"
        case .allToppings: "전체 멤버 토핑 모두 올리기"
        case .baking: "화덕에 굽기"
        }
    }
}
