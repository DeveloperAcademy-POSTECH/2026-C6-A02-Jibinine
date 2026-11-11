//
//  AuthFormScaffold.swift
//  BookPizza
//
//  Created by kosoobin on 10/13/26.
//

import SwiftUI

/// 회원가입·비밀번호 찾기·프로필 설정 화면 공통 레이아웃
/// - 상단 큰 제목 + 내용 + 하단에 고정된 메인 버튼
struct AuthFormScaffold<Content: View>: View {
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.voiceOverLocalization) private var voiceOver
    let title: String
    /// 제목 위에 보여줄 캐릭터/일러스트 에셋 이름 (없으면 생략)
    var headerImage: String?
    let buttonTitle: String
    let spokenTitle: String
    let spokenButtonTitle: String
    var isButtonEnabled = true
    var isLoading = false
    /// VoiceOver 힌트: 버튼이 흐리게 표시될 때 무엇을 해야 누를 수 있는지 (없으면 생략)
    var buttonHint: String? = nil
    let action: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                VStack(alignment: .leading, spacing: 20) {
                    if let headerImage {
                        Image(headerImage)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 50, height: 50, alignment: .leading)
                            // 장식 일러스트: 에셋 이름(reto-illust-logo)이 읽히지 않게
                            .accessibilityHidden(true)
                    }
                    Text(title)
                        .font(Font.Pretendard.display)
                        .foregroundStyle(Color.textPrimary)
                        // 화면 제목: 들어오면 "비밀번호 찾기, 머리말"처럼 어느 화면인지 먼저 알 수 있게
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityLabel(spokenTitle)
                }

                content
            }
            .padding(.horizontal, windowLayout.horizontalPadding)
            .padding(.top, windowLayout.contentTopPadding(iPad: 24))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.surfaceCanvas)
        // 입력 중에도 하단 버튼이 키보드 위로 따라 올라오지 않게 한다
        .keyboardStableBottomBar {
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
            // 처리 중에는 스피너만 있어서 버튼 이름이 사라진다
            .accessibilityLabel(isLoading ? voiceOver("auth.processing", "처리 중") : spokenButtonTitle)
            .accessibilityHint(isButtonEnabled || isLoading ? "" : (buttonHint ?? ""))
            .padding(.horizontal, windowLayout.horizontalPadding)
            .padding(.bottom, 12)
            .background(Color.surfaceCanvas)
        }
    }
}

/// "이메일 주소", "비밀번호" 같은 소제목 + 입력창 묶음 (+ 에러 문구)
struct AuthFieldSection<Content: View>: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    let title: String
    var errorMessage: String?
    var spokenTitle: String? = nil
    var spokenError: String? = nil
    /// false면 VoiceOver에서 소제목을 읽지 않는다 (안의 입력칸 이름과 같아서 두 번 듣게 될 때)
    var readsTitle = true
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(Font.Pretendard.title2)
                .foregroundStyle(Color.textPrimary)
                .accessibilityHidden(!readsTitle)
                .accessibilityLabel(spokenTitle ?? title)

            VStack(alignment: .leading, spacing: 12) {
                content

                if let errorMessage {
                    Text(errorMessage)
                        .font(Font.Pretendard.caption)
                        .foregroundStyle(Color.textError)
                        // 화면에서는 빨간색으로 오류임을 알 수 있지만, 소리로는 색을 알 수 없어서 "오류"를 붙인다
                        .accessibilityLabel(voiceOver("auth.field.error", "오류: \(spokenError ?? errorMessage)"))
                }
            }
        }
    }
}
