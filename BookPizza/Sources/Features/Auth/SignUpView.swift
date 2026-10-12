//
//  SignUpView.swift
//  BookPizza
//
//  Created by kosoobin on 10/12/26.
//

import SwiftUI

/// 회원가입 화면 (임시)
struct SignUpView: View {
    var body: some View {
        // TODO: 스텝 4 - 이메일 입력·인증, 비밀번호 입력/재입력
        Text("회원가입")
            .font(Font.Pretendard.title)
            .navigationTitle("회원가입")
    }
}

#Preview {
    NavigationStack {
        SignUpView()
    }
}
