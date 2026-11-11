//
//  PolicyDocumentSheet.swift
//  BookPizza
//
//  Created by kosoobin on 11/2/26.
//

import SwiftUI

/// 정책 문서를 아래에서 올라오는 시트로 보여주는 화면 (가입 안내·동의 화면의 ">" 버튼)
/// - 피그마: 회원가입 / 약관 상세 시트 (위쪽 손잡이 + 가운데 제목 + 본문)
struct PolicyDocumentSheet: View {
    @Environment(\.appWindowLayout) private var windowLayout
    /// 위쪽 바에 표시할 제목 (예: "서비스 이용약관")
    let title: String
    let document: PolicyDocument
    @Environment(\.dismiss) private var dismiss
    @Environment(\.voiceOverLocalization) private var voiceOver

    var body: some View {
        NavigationStack {
            ScrollView {
                PolicyDocumentContent(document: document, showsTitle: false)
                    .padding(.horizontal, windowLayout.horizontalPadding)
                    .padding(.top, Layout.topPadding)
                    .padding(.bottom, Layout.bottomPadding)
            }
            .background(Color.surfaceCanvas)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel(voiceOver("creation.close", "닫기"))
                }
            }
        }
        .presentationDragIndicator(.visible)
//        .presentationSizing(.page)
    }
}

private extension PolicyDocumentSheet {
    enum Layout {
        static let topPadding: CGFloat = 32
        static let bottomPadding: CGFloat = 32
    }
}

#Preview {
    Color.surfaceCanvas
        .sheet(isPresented: .constant(true)) {
            PolicyDocumentSheet(title: "회원가입을 위한 개인정보 수집·이용 동의", document: .signUpPersonalInfoConsent)
        }
}
