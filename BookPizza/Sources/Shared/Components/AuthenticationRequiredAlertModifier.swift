//
//  AuthenticationRequiredAlertModifier.swift
//  BookPizza
//

import SwiftUI

/// 로그인이 필요한 기능에서 공통으로 사용하는 시스템 Alert입니다.
private struct AuthenticationRequiredAlertModifier: ViewModifier {
    @Binding var isPresented: Bool
    @Environment(\.requestAuthentication) private var requestAuthentication

    func body(content: Content) -> some View {
        content.alert(
            "로그인이 필요한 페이지입니다.",
            isPresented: $isPresented
        ) {
            Button("취소", role: .cancel) {}
            Button("로그인하기") {
                requestAuthentication()
            }
        } message: {
            Text("회원가입/로그인 후 이용해 주세요.")
        }
    }
}

extension View {
    func authenticationRequiredAlert(isPresented: Binding<Bool>) -> some View {
        modifier(AuthenticationRequiredAlertModifier(isPresented: isPresented))
    }
}
