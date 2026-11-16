//
//  RoomInvitationCodeView.swift
//  BookPizza
//

import SwiftUI
import UIKit

/// 방 생성 직후 초대 코드 공유 화면
struct RoomInvitationCodeView: View {
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.voiceOverLocalization) private var voiceOver
    let room: Room
    let onDismiss: () -> Void
    let onEnterRoom: () -> Void

    @State private var copyFeedbackID: UUID?

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    VStack(spacing: Layout.messageToCodeSpacing) {
                        completionMessage
                        invitationCard
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(.horizontal, windowLayout.horizontalPadding)
                .padding(.top, Layout.topPadding)
                .padding(.bottom, Layout.bottomPadding)
                .frame(minHeight: geometry.size.height)
            }
        }
        .background(Color.surfaceCanvas.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            enterRoomButton
        }
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(action: onDismiss) {
                    Image("x")
                        .renderingMode(.template)
                }
                .accessibilityLabel(voiceOver("creation.close", "닫기"))
            }
        }
        .overlay(alignment: .bottom) {
            ZStack {
                copyFeedback
            }
            .animation(
                .easeInOut(duration: Layout.feedbackAnimationDuration),
                value: copyFeedbackID
            )
        }
        .task(id: copyFeedbackID) {
            await dismissCopyFeedbackAfterDelay()
        }
        .sensoryFeedback(.success, trigger: copyFeedbackID)
    }

    private var enterRoomButton: some View {
        Button("방 입장하기", action: onEnterRoom)
            .buttonStyle(.primary)
            .accessibilityLabel(voiceOver("creation.topping.join.complete", "방 입장하기"))
            .padding(.horizontal, windowLayout.horizontalPadding)
            .padding(.vertical, Layout.enterButtonVerticalPadding)
            .background(Color.surfaceCanvas)
    }

    private var completionMessage: some View {
        VStack(spacing: Layout.illustrationToTextSpacing) {
            Image("firepot-pizza")
                .resizable()
                .scaledToFit()
                .frame(width: Layout.illustrationWidth, height: Layout.illustrationHeight)
                .accessibilityHidden(true)

            VStack(spacing: Layout.messageSpacing) {
                Text("방 생성 완료!")
                    .font(Font.Pretendard.title)
                    .tracking(-0.44)
                    .foregroundStyle(Color.textPrimary)
                    .accessibilityLabel(voiceOver("creation.invitation.complete", "방 생성 완료!"))

                Text("아래의 초대코드를 복사해 공유하세요.")
                    .font(Font.Pretendard.body)
                    .foregroundStyle(Color.textSecondary)
                    .accessibilityLabel(voiceOver("creation.invitation.share", "아래의 초대코드를 복사해 공유하세요."))
            }
            .multilineTextAlignment(.center)
        }
    }

    private var invitationCard: some View {
        VStack(spacing: Layout.cardSpacing) {
            Label {
                Text("초대코드")
            } icon: {
                Image("invite")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: Layout.codeIconSize, height: Layout.codeIconSize)
            }
            .font(Font.Pretendard.headline)
            .foregroundStyle(Color.textSecondary)
            .accessibilityLabel(voiceOver("creation.invitation.code", "초대코드"))

            Button(action: copyInvitationCode) {
                HStack(spacing: Layout.codeSpacing) {
                    Text(verbatim: room.code)
                        .font(Font.Pretendard.display)
                        .tracking(-0.56)

                    Image("copy")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: Layout.copyIconSize, height: Layout.copyIconSize)
                }
                .foregroundStyle(Color.textAccent)
                .frame(minHeight: Layout.copyTargetHeight)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(voiceOver("creation.invitation.copy", "복사하기"))
            .accessibilityValue(Text(verbatim: room.code).speechSpellsOutCharacters())
            .accessibilityHint(voiceOver("creation.invitation.copyHint", "초대 코드를 클립보드에 복사"))
        }
        .padding(Layout.cardPadding)
        .background {
            RoundedRectangle(cornerRadius: Layout.cornerRadius)
                .fill(Color.surfaceEmphasized)
                .shadow(color: Color.shadowCard, radius: Layout.shadowRadius)
        }
    }

    private func copyInvitationCode() {
        UIPasteboard.general.string = room.code
        copyFeedbackID = UUID()
    }

    @ViewBuilder
    private var copyFeedback: some View {
        if copyFeedbackID != nil {
            FeedbackToastView(message: "복사되었습니다.")
                .accessibilityLabel(voiceOver("creation.invitation.copied", "복사되었습니다."))
                .padding(.bottom, Layout.feedbackBottomPadding)
                .reduceMotionTransition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    /// 최신 복사 안내 기준 자동 해제
    private func dismissCopyFeedbackAfterDelay() async {
        guard let feedbackID = copyFeedbackID else { return }

        do {
            try await Task.sleep(for: .seconds(2))
        } catch {
            return
        }

        guard copyFeedbackID == feedbackID else { return }
        copyFeedbackID = nil
    }
}

private extension RoomInvitationCodeView {
    enum Layout {
        static let topPadding: CGFloat = 12
        static let bottomPadding: CGFloat = 12
        static let illustrationWidth: CGFloat = 135
        static let illustrationHeight: CGFloat = 96
        static let illustrationToTextSpacing: CGFloat = 20
        static let messageSpacing: CGFloat = 8
        static let messageToCodeSpacing: CGFloat = 40
        static let cardSpacing: CGFloat = 20
        static let cardPadding: CGFloat = 20
        static let codeSpacing: CGFloat = 12
        static let codeIconSize: CGFloat = 20
        static let copyIconSize: CGFloat = 24
        static let copyTargetHeight: CGFloat = 44
        static let cornerRadius: CGFloat = 12 + cardPadding
        static let shadowRadius: CGFloat = 10
        static let feedbackBottomPadding: CGFloat = 12
        static let feedbackAnimationDuration: Double = 0.2
        static let enterButtonVerticalPadding: CGFloat = 12
    }
}

#Preview("Invite code") {
    NavigationStack {
        RoomInvitationCodeView(
            room: .mockSolo,
            onDismiss: {},
            onEnterRoom: {}
        )
    }
}
