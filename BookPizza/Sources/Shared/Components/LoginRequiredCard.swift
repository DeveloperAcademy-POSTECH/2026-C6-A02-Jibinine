//
//  LoginRequiredCard.swift
//  BookPizza
//

import SwiftUI

/// 로그인 전 탭에서 사용자 데이터 대신 보여주는 로그인 필요 안내 카드
/// - 교환독서·마이페이지 탭이 같은 모양으로 사용
struct LoginRequiredCard: View {
    @Environment(\.requestAuthentication) private var requestAuthentication
    @Environment(\.voiceOverLocalization) private var voiceOver

    var body: some View {
        VStack(spacing: Layout.loginButtonSpacing) {
            VStack(spacing: Layout.messageSpacing) {
                Image("firepot-key")
                    .resizable()
                    .scaledToFit()
                    .frame(width: Layout.imageWidth, height: Layout.imageHeight)

                Text("로그인이 필요한 페이지입니다.")
                    .font(Font.Pretendard.body)
                    .foregroundStyle(Color.textSecondary)
                    .accessibilityLabel(voiceOver("room.list.guest.loginRequired", "로그인이 필요한 페이지입니다."))
            }

            Button("로그인하기") {
                requestAuthentication()
            }
            .buttonStyle(.primary)
            .frame(width: Layout.loginButtonWidth)
            .accessibilityLabel(voiceOver("room.list.guest.logIn", "로그인하기"))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            Color.surfaceCard,
            in: RoundedRectangle(cornerRadius: Layout.cardCornerRadius)
        )
    }
}

private extension LoginRequiredCard {
    enum Layout {
        static let cardCornerRadius: CGFloat = 16
        static let messageSpacing: CGFloat = 20
        static let loginButtonSpacing: CGFloat = 32
        static let imageWidth: CGFloat = 109
        static let imageHeight: CGFloat = 88
        static let loginButtonWidth: CGFloat = 140
    }
}

#Preview {
    LoginRequiredCard()
        .padding(32)
        .background(Color.surfaceCanvas)
}
