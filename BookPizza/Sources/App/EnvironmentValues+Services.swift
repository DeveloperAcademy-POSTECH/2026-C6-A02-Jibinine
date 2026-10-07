//
//  EnvironmentValues+Services.swift
//  BookPizza
//
//  Created by kosoobin on 10/6/26.
//

import SwiftUI

/// @Environment(\.services)로 꺼내 쓸 수 있게 등록. 기본값은 mock (프리뷰에서 따로 설정할 필요 없음)
private nonisolated struct AppServicesKey: EnvironmentKey {
    static let defaultValue: AppServices = .mock
}

extension EnvironmentValues {
    var services: AppServices {
        get { self[AppServicesKey.self] }
        set { self[AppServicesKey.self] = newValue }
    }
}
