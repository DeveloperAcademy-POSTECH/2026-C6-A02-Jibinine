//
//  AuthFormScaffold.swift
//  BookPizza
//
//  Created by kosoobin on 10/13/26.
//

import SwiftUI

/// 회원가입·비밀번호 찾기·이메일 인증 화면 공통 레이아웃
/// - 상단 큰 제목 + 내용 + 하단에 고정된 메인 버튼
struct AuthFormScaffold<Content: View>: View {
    let title: String
    let buttonTitle: String
    var isButtonEnabled = true
    var isLoading = false
    let action: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                Text(title)
                    .font(Font.Pretendard.display)
                    .foregroundStyle(Color.textPrimary)

                content
            }
            .padding(.horizontal, 32)
            .padding(.top, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.surfaceCanvas)
        .safeAreaInset(edge: .bottom) {
            Button(action: action) {
                if isLoading {
                    ProgressView()
                        .tint(Color.textOnAccent)
                } else {
                    Text(buttonTitle)
                }
            }
            .buttonStyle(.primary)
            .disabled(!isButtonEnabled || isLoading)
            .padding(.horizontal, 32)
            .padding(.bottom, 12)
            .background(Color.surfaceCanvas)
        }
    }
}

/// "이메일 주소", "비밀번호" 같은 소제목 + 입력창 묶음 (+ 에러 문구)
struct AuthFieldSection<Content: View>: View {
    let title: String
    var errorMessage: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(Font.Pretendard.headline)
                .foregroundStyle(Color.textPrimary)

            VStack(alignment: .leading, spacing: 12) {
                content

                if let errorMessage {
                    Text(errorMessage)
                        .font(Font.Pretendard.caption2)
                        .foregroundStyle(Color.textError)
                }
            }
        }
    }
}
