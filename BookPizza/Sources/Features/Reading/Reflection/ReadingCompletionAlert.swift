import SwiftUI
import UIKit

/// 버튼마다 배경색을 지정하면서 책·툴바 위에 알림을 표시한다. 본문 크기는 바꾸지 않는다.
struct ReadingCompletionAlertPresenter: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    let onConfirm: () -> Void

    func makeUIViewController(context: Context) -> AnchorController { AnchorController() }

    func updateUIViewController(_ controller: AnchorController, context: Context) {
        controller.onCancel = { isPresented = false }
        controller.onConfirm = {
            isPresented = false
            onConfirm()
        }
        controller.setShown(isPresented)
    }

    static func dismantleUIViewController(_ controller: AnchorController, coordinator: ()) {
        controller.stop()
    }

    final class AnchorController: UIViewController {
        var onCancel: (() -> Void)?
        var onConfirm: (() -> Void)?
        private var wantsPresentation = false
        private var isClosing = false
        private var alert: UIViewController?

        override func loadView() {
            view = UIView()
            view.backgroundColor = .clear
            view.isUserInteractionEnabled = false
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            presentIfNeeded()
        }

        func setShown(_ shown: Bool) {
            wantsPresentation = shown
            if shown { presentIfNeeded() }
            else if alert != nil { close(confirm: false) }
        }

        private func presentIfNeeded() {
            guard wantsPresentation, !isClosing, alert == nil, viewIfLoaded?.window != nil else { return }
            let controller = UIHostingController(rootView: ReadingCompletionAlert(
                onCancel: { [weak self] in self?.close(confirm: false) },
                onConfirm: { [weak self] in self?.close(confirm: true) }
            ))
            controller.view.backgroundColor = .clear
            controller.modalPresentationStyle = .overFullScreen
            controller.modalTransitionStyle = .crossDissolve
            alert = controller
            present(controller, animated: true)
        }

        private func close(confirm: Bool) {
            guard !isClosing, let alert else { return }
            isClosing = true
            // 알림이 완전히 닫힌 뒤에 저장·리뷰 화면 표시를 시작해 모달이 겹치지 않게 한다.
            alert.dismiss(animated: true) { [weak self] in
                guard let self else { return }
                self.alert = nil
                self.isClosing = false
                self.wantsPresentation = false
                if confirm { self.onConfirm?() }
                else { self.onCancel?() }
            }
        }

        func stop() {
            wantsPresentation = false
            onCancel = nil
            onConfirm = nil
            alert?.dismiss(animated: false)
            alert = nil
        }
    }
}

private struct ReadingCompletionAlert: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    let onCancel: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        ZStack {
            Color.overlayScrim.ignoresSafeArea()
            VStack(spacing: 22) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("이 책을 다 읽으셨나요?")
                        .font(.headline)
                        .accessibilityLabel(voiceOver("reading.discussion.completion.title", "이 책을 다 읽으셨나요?"))
                    Text("이 책을 완독 처리하고,\n별점과 한줄평을 남기는 화면으로 이동해요.")
                        .font(.body)
                        .accessibilityLabel(voiceOver("reading.discussion.completion.instructions", "이 책을 완독 처리하고,\n별점과 한줄평을 남기는 화면으로 이동해요."))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)

                HStack(spacing: 16) {
                    Button("취소", role: .cancel, action: onCancel)
                        .accessibilityLabel(voiceOver("reading.discussion.cancel", "취소"))
                        .foregroundStyle(Color.primary)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Color(uiColor: .secondarySystemFill), in: Capsule())
                    Button("완독하기", action: onConfirm)
                        .accessibilityLabel(voiceOver("reading.discussion.completion.confirm", "완독하기"))
                        .foregroundStyle(Color.textOnAccent)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Color.actionPrimaryBackground, in: Capsule())
                }
                .font(.headline)
                .buttonStyle(.plain)
            }
            .padding(14)
            .padding(.top, 8)
            .frame(width: 300)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 34))
            .overlay {
                RoundedRectangle(cornerRadius: 34)
                    .strokeBorder(Color.white.opacity(0.4), lineWidth: 1)
            }
            .padding(24)
            .accessibilityAction(.escape, onCancel)
        }
    }
}
