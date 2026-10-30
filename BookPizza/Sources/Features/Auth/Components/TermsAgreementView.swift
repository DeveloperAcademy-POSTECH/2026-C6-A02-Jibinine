//
//  TermsAgreementView.swift
//  BookPizza
//
//  Created by kosoobin on 10/30/26.
//

import SwiftUI

/// 회원가입 마지막 단계(프로필 설정)의 필수 동의: 만 14세 이상 + 이용약관 · 개인정보 처리방침
/// - 이메일 가입과 Apple 로그인 모두 프로필 설정을 거치므로 여기 한 곳에서 받는다
/// - 피그마 디자인 전 임시 UI (기존 색·글꼴만 사용). 디자인이 나오면 모양만 맞추면 된다
struct TermsAgreementView: View {
    @Binding var isAgreed: Bool
    /// 시트로 열어 둔 문서 (nil이면 닫힘)
    @State private var presentedDocument: Document?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                isAgreed.toggle()
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: isAgreed ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 22))
                        .foregroundStyle(isAgreed ? Color.iconAccent : Color.iconSecondary)
                    Text("(필수) 만 14세 이상이며, 이용약관과 개인정보 처리방침에 동의합니다.")
                        .font(Font.Pretendard.body)
                        .foregroundStyle(Color.textPrimary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .contentShape(Rectangle()) // 글자 사이 빈 곳을 눌러도 체크되게
            }
            .buttonStyle(.plain)
            // VoiceOver: "선택됨"을 함께 읽어 체크 상태를 알려준다
            .accessibilityAddTraits(isAgreed ? .isSelected : [])

            HStack(spacing: 16) {
                ForEach(Document.allCases) { document in
                    Button("\(document.title) 보기") { presentedDocument = document }
                        .font(Font.Pretendard.caption)
                        .foregroundStyle(Color.textSecondary)
                        .underline()
                }
            }
            .padding(.leading, 34) // 체크 아이콘(22) + 간격(12)만큼 들여서 문구와 맞춤
        }
        .sheet(item: $presentedDocument) { document in
            NavigationStack {
                PolicyDocumentView(title: document.title, document: document.content)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("닫기") { presentedDocument = nil }
                        }
                    }
            }
        }
    }
}

private extension TermsAgreementView {
    enum Document: String, CaseIterable, Identifiable {
        case terms
        case privacy

        var id: String { rawValue }

        var title: String {
            switch self {
            case .terms: "이용약관"
            case .privacy: "개인정보 처리방침"
            }
        }

        var content: PolicyDocument {
            switch self {
            case .terms: .termsOfService
            case .privacy: .privacyPolicy
            }
        }
    }
}

#Preview {
    @Previewable @State var isAgreed = false
    TermsAgreementView(isAgreed: $isAgreed)
        .padding(32)
        .background(Color.surfaceCanvas)
}
