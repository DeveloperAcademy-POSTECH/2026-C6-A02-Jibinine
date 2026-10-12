//
//  PasswordResetView.swift
//  BookPizza
//
//  Created by kosoobin on 10/12/26.
//

import SwiftUI

/// 비밀번호 찾기 화면 (임시)
struct PasswordResetView: View {
    var body: some View {
        // TODO: 스텝 4 - 이메일 입력 후 재설정 메일 발송
        Text("비밀번호 찾기")
            .font(Font.Pretendard.title)
            .navigationTitle("비밀번호 찾기")
    }
}

#Preview {
    NavigationStack {
        PasswordResetView()
    }
}
