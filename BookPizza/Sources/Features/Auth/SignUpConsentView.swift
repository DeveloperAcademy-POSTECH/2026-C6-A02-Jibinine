//
//  SignUpConsentView.swift
//  BookPizza
//
//  Created by kosoobin on 11/2/26.
//

import SwiftUI

/// 가입 안내·동의 화면 (이메일 회원가입 첫 단계, Apple로 새로 가입한 뒤 닉네임 설정 전)
/// - 필수 동의: 만 14세 이상, 서비스 이용약관, 회원가입을 위한 개인정보 수집·이용
/// - ">" 를 누르면 해당 문서를 시트로 보여준다
/// - 피그마: 로그인 및 회원가입 > 약관동의 (회원가입 / iPad Portrait / Default)
struct SignUpConsentView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    @State private var viewModel: SignUpConsentViewModel
    /// 시트로 열어 둔 문서 (nil이면 닫힘)
    @State private var presentedDocument: ConsentDocument?
    /// "동의하고 계속" 버튼 자리에 로딩 표시 (Apple 인증이 진행 중일 때)
    private let isLoading: Bool
    /// "동의하고 계속"을 눌렀을 때 (다음 단계로 이동은 부르는 쪽에서 정한다)
    private let onContinue: () -> Void

    init(
        viewModel: SignUpConsentViewModel = SignUpConsentViewModel(),
        isLoading: Bool = false,
        onContinue: @escaping () -> Void
    ) {
        _viewModel = State(initialValue: viewModel)
        self.isLoading = isLoading
        self.onContinue = onContinue
    }

    var body: some View {
        @Bindable var viewModel = viewModel

        AuthFormScaffold(
            title: String(localized: "\(PolicyInfo.appName) 시작하기"),
            buttonTitle: String(localized: "동의하고 계속"),
            spokenTitle: voiceOver("auth.consent.title", "\(PolicyInfo.appName) 시작하기"),
            spokenButtonTitle: voiceOver("auth.consent.continue", "동의하고 계속"),
            isButtonEnabled: viewModel.canContinue,
            isLoading: isLoading,
            buttonHint: voiceOver("auth.consent.required", "필수 항목에 모두 동의하면 누를 수 있어요"),
            action: onContinue
        ) {
            VStack(alignment: .leading, spacing: ConsentLayout.allToItemsSpacing) {
                ConsentCheckRow(
                    title: String(localized: "전체 동의하기"),
                    spokenTitle: voiceOver("auth.consent.all", "전체 동의하기"),
                    isChecked: $viewModel.isAllAgreed,
                    isEmphasized: true,
                    hint: voiceOver("auth.consent.allHint", "아래 필수 항목에 한 번에 동의해요")
                )

                VStack(alignment: .leading, spacing: ConsentLayout.itemSpacing) {
                    ConsentCheckRow(
                        title: String(localized: "(필수) 만 14세 이상입니다."),
                        spokenTitle: voiceOver("auth.consent.age", "필수, 만 14세 이상입니다."),
                        isChecked: $viewModel.isAgeConfirmed
                    )
                    ConsentCheckRow(
                        title: String(localized: "(필수) 서비스 이용약관에 동의합니다."),
                        spokenTitle: voiceOver("auth.consent.terms", "필수, 서비스 이용약관에 동의합니다."),
                        isChecked: $viewModel.isTermsAgreed,
                        documentButtonLabel: voiceOver("auth.consent.document.terms", "서비스 이용약관 전문 보기"),
                        onOpenDocument: { presentedDocument = .terms }
                    )
                    ConsentCheckRow(
                        title: String(localized: "(필수) 회원가입 및 서비스 제공에 필요한 개인정보 수집·이용에 동의합니다."),
                        spokenTitle: voiceOver("auth.consent.personalInfo", "필수, 회원가입 및 서비스 제공에 필요한 개인정보 수집·이용에 동의합니다."),
                        isChecked: $viewModel.isPersonalInfoAgreed,
                        documentButtonLabel: voiceOver("auth.consent.document.personalInfo", "회원가입을 위한 개인정보 수집·이용 동의 전문 보기"),
                        onOpenDocument: { presentedDocument = .personalInfo }
                    )
                }
            }

            privacyPolicyRow
        }
        .sheet(item: $presentedDocument) { document in
            PolicyDocumentSheet(title: document.title, document: document.content)
        }
    }

    // MARK: - 개인정보 처리방침 안내

    private var privacyPolicyRow: some View {
        Button {
            presentedDocument = .privacy
        } label: {
            HStack(spacing: ConsentLayout.chevronSpacing) {
                Text("개인정보를 처리하는 자세한 내용은 \(Text("개인정보처리방침").font(Font.Pretendard.headline))에서 확인할 수 있어요.")
                    .font(Font.Pretendard.body)
                    .lineSpacing(ConsentLayout.bodyLineSpacing)
                    .foregroundStyle(Color.textTertiary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                ConsentChevron()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(voiceOver("auth.consent.privacy", "개인정보 처리방침 보기"))
        .accessibilityHint(voiceOver("auth.consent.privacyHint", "개인정보를 처리하는 자세한 내용을 확인할 수 있어요"))
    }
}

// MARK: - 체크 항목 한 줄

/// 체크박스 + 문구 (+ 문서 보기 ">")
/// - 체크박스와 문구 어디를 눌러도 체크, ">"는 문서 시트를 연다
private struct ConsentCheckRow: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    let title: String
    let spokenTitle: String
    @Binding var isChecked: Bool
    /// "전체 동의하기"처럼 굵고 진한 글씨
    var isEmphasized = false
    /// VoiceOver 힌트 (예: 전체 동의하기 → "아래 필수 항목에 한 번에 동의해요")
    var hint: String? = nil
    var documentButtonLabel: String? = nil
    /// 있으면 오른쪽에 ">" 버튼을 보여준다
    var onOpenDocument: (() -> Void)?
    /// 체크박스 크기와 첫 줄 맞춤 여백: 글자 크기(본문 기준)에 맞춰 같이 커진다
    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = ConsentLayout.iconSize
    @ScaledMetric(relativeTo: .body) private var textTopInset: CGFloat = ConsentLayout.textTopInset

    var body: some View {
        HStack(spacing: ConsentLayout.chevronSpacing) {
            Button {
                isChecked.toggle()
            } label: {
                HStack(alignment: .top, spacing: ConsentLayout.checkboxSpacing) {
                    Image(isChecked ? "check-square" : "square")
                        .renderingMode(.template)
                        .resizable()
                        .frame(width: iconSize, height: iconSize)
                        .foregroundStyle(Color.brandBrown)
                        .accessibilityHidden(true)
                    Text(title)
                        .font(isEmphasized ? Font.Pretendard.headline : Font.Pretendard.body)
                        .lineSpacing(isEmphasized ? 0 : ConsentLayout.bodyLineSpacing)
                        .foregroundStyle(isEmphasized ? Color.textPrimary : Color.textSecondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, textTopInset)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle()) // 글자 사이 빈 곳을 눌러도 체크되게
            }
            .buttonStyle(.plain)
            // VoiceOver: 체크한 상태와 안 한 상태를 모두 말로 알려준다
            // (선택됨 특성만 쓰면 체크하지 않았을 때는 아무 말이 없어 상태를 알 수 없다)
            .accessibilityLabel(spokenTitle)
            .accessibilityValue(isChecked ? voiceOver("auth.consent.checked", "동의함") : voiceOver("auth.consent.unchecked", "동의 안 함"))
            .accessibilityHint(hint ?? "")

            if let onOpenDocument, let documentButtonLabel {
                Button(action: onOpenDocument) {
                    ConsentChevron()
                }
                .buttonStyle(.plain)
                // "전문 보기"만으로는 어느 문서인지 알 수 없어서 문서 이름을 함께 읽는다
                .accessibilityLabel(documentButtonLabel)
            }
        }
    }
}

/// 문서 보기 ">" (기본 24pt, 글자 크기에 맞춰 커짐)
private struct ConsentChevron: View {
    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = ConsentLayout.iconSize

    var body: some View {
        Image("chevron-right")
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: iconSize, height: iconSize)
            .foregroundStyle(Color.iconSecondary)
            .accessibilityHidden(true)
    }
}

// MARK: - 문서 종류

private enum ConsentDocument: String, Identifiable {
    case terms
    case personalInfo
    case privacy

    var id: String { rawValue }

    /// 시트 위쪽 바 제목
    var title: String {
        switch self {
        case .terms: String(localized: "서비스 이용약관")
        case .personalInfo: String(localized: "회원가입을 위한 개인정보 수집·이용 동의")
        case .privacy: String(localized: "개인정보 처리방침")
        }
    }

    var content: PolicyDocument {
        switch self {
        case .terms: .termsOfService
        case .personalInfo: .signUpPersonalInfoConsent
        case .privacy: .privacyPolicy
        }
    }
}

// MARK: - 치수 (피그마 기준)

private enum ConsentLayout {
    /// 전체 동의하기 → 필수 항목들
    static let allToItemsSpacing: CGFloat = 20
    /// 필수 항목 사이
    static let itemSpacing: CGFloat = 12
    /// 체크박스 ↔ 문구
    static let checkboxSpacing: CGFloat = 8
    /// 문구 ↔ ">"
    static let chevronSpacing: CGFloat = 8
    /// 체크박스·">" 기본 크기 (@ScaledMetric 기본값. 글자를 키우면 같이 커진다)
    static let iconSize: CGFloat = 24
    /// Body 줄 높이 20pt (폰트 16pt + 4)
    static let bodyLineSpacing: CGFloat = 4
    /// 24pt 아이콘과 첫 줄 글자의 세로 가운데를 맞추는 여백 ((24 - 20) / 2)
    static let textTopInset: CGFloat = 2
}

#Preview {
    NavigationStack {
        SignUpConsentView(onContinue: {})
    }
}

#Preview("더 큰 텍스트 AX5") {
    NavigationStack {
        SignUpConsentView(onContinue: {})
    }
    .dynamicTypeSize(.accessibility5)
}
