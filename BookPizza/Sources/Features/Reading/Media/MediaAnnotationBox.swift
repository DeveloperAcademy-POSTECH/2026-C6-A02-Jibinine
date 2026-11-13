import UIKit
import SwiftUI

/// 페이지 위의 사진 또는 음성 메모 하나. 내 메모만 이동·삭제할 수 있다.
@MainActor
final class MediaAnnotationBox: UIView, UIGestureRecognizerDelegate {
    private var voiceOver: VoiceOverLocalization {
        VoiceOverLocalization(isVoiceOverEnabled: UIAccessibility.isVoiceOverRunning)
    }
    private let model: ReadingAnnotationsViewModel
    private let id: String
    private let imageView = UIImageView()
    private let imageBorderView = UIView()
    private let audioBadge = UIView()
    private let playButton = UIButton(type: .system)
    private let audioIcon = UIImageView()
    private let timeLabel = UILabel()
    private let deleteButton = UIButton(type: .system)
    private let resizeHandle = UIImageView()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let movePan = UIPanGestureRecognizer()
    private var value: Annotation?
    private var initialFrame = CGRect.zero
    private var imagePath: String?
    private var imageTask: Task<Void, Never>?
    private(set) var isResizing = false
    private static let imageDeleteIcon = icon(named: "x")

    init(model: ReadingAnnotationsViewModel, id: String) {
        self.model = model
        self.id = id
        super.init(frame: .zero)
        layer.cornerRadius = 6
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        addSubview(imageView)
        imageBorderView.isUserInteractionEnabled = false
        imageBorderView.isHidden = true
        addSubview(imageBorderView)
        playButton.addTarget(self, action: #selector(playAudio), for: .touchUpInside)
        addSubview(audioBadge)
        audioBadge.addSubview(playButton)
        audioIcon.contentMode = .scaleAspectFit
        playButton.addSubview(audioIcon)
        timeLabel.font = UIFont(name: "Pretendard-Regular", size: 14) ?? .systemFont(ofSize: 14)
        timeLabel.textAlignment = .left
        playButton.addSubview(timeLabel)
        spinner.isUserInteractionEnabled = false
        addSubview(spinner)
        deleteButton.addTarget(self, action: #selector(deleteNote), for: .touchUpInside)
        deleteButton.accessibilityLabel = voiceOver("reading.annotation.delete", "내 메모 삭제")
        addSubview(deleteButton)
        resizeHandle.image = Self.icon(named: "arrow-right-down")
        resizeHandle.contentMode = .center
        resizeHandle.layer.cornerRadius = 12
        resizeHandle.layer.borderWidth = 1
        resizeHandle.isUserInteractionEnabled = true
        let resizePan = UIPanGestureRecognizer(target: self, action: #selector(resize(_:)))
        resizePan.maximumNumberOfTouches = 1
        resizePan.delegate = self
        resizeHandle.addGestureRecognizer(resizePan)
        resizeHandle.accessibilityLabel = voiceOver("reading.annotation.photoResize", "사진 크기 조절 핸들")
        addSubview(resizeHandle)
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        tap.delegate = self
        movePan.addTarget(self, action: #selector(drag(_:)))
        movePan.maximumNumberOfTouches = 1
        movePan.delegate = self
        addGestureRecognizer(movePan)
        tap.require(toFail: movePan)
        addGestureRecognizer(tap)
        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(longPressed(_:)))
        longPress.delegate = self
        addGestureRecognizer(longPress)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private static func icon(named name: String) -> UIImage? {
        guard let image = UIImage(named: name) else { return nil }
        return UIGraphicsImageRenderer(size: CGSize(width: 18, height: 18)).image { _ in
            image.draw(in: CGRect(x: 0, y: 0, width: 18, height: 18))
        }.withRenderingMode(.alwaysTemplate)
    }

    /// 메모 종류에 따라 사진 또는 재생 버튼을 표시하고, 선택한 내 메모에 편집 핸들을 붙인다.
    func configure(_ value: Annotation, selected: Bool) {
        self.value = value
        deleteButton.accessibilityLabel = voiceOver("reading.annotation.delete", "내 메모 삭제")
        resizeHandle.accessibilityLabel = voiceOver("reading.annotation.photoResize", "사진 크기 조절 핸들")
        guard let attachment = value.attachment else { return }
        let participantColor = model.displayColor(for: value)
        let color = participantColor.annotationUIColor
        let isImage = attachment.kind == .image
        let editable = selected && value.authorId == model.userID
        movePan.isEnabled = editable
        imageView.isHidden = !isImage
        audioBadge.isHidden = isImage
        deleteButton.isHidden = !editable
        resizeHandle.isHidden = !editable || !isImage
        deleteButton.tintColor = color
        // 사진 자체의 사각 테두리만 표시한다. 편집 버튼은 이 테두리보다 위에 둔다.
        imageBorderView.layer.borderColor = color.cgColor
        imageBorderView.layer.borderWidth = 1
        imageBorderView.isHidden = !editable || !isImage
        deleteButton.layer.borderWidth = isImage ? 1 : 0
        if isImage {
            deleteButton.setImage(Self.imageDeleteIcon, for: .normal)
            deleteButton.backgroundColor = color
            deleteButton.layer.cornerRadius = 12
            deleteButton.layer.borderColor = color.cgColor
            deleteButton.tintColor = UIColor(Color.iconOnAccent)
            resizeHandle.backgroundColor = color
            resizeHandle.layer.borderColor = color.cgColor
            resizeHandle.tintColor = UIColor(Color.iconOnAccent)
            accessibilityLabel = voiceOver("reading.annotation.photo", "사진 메모")
            accessibilityHint = voiceOver("reading.annotation.photo.hint", "탭하여 선택하고, 드래그하여 메모를 이동할 수 있어요.")
            loadImage(attachment.storagePath, note: value)
        } else {
            accessibilityLabel = voiceOver("reading.annotation.audio", "음성 메모")
            accessibilityHint = nil
            audioBadge.backgroundColor = participantColor.annotationBackgroundUIColor.withAlphaComponent(0.95)
            timeLabel.textColor = color
            timeLabel.text = AnnotationTime.label(attachment.duration ?? 0, padsMinutes: true)
            playButton.accessibilityValue = timeLabel.text
            let isPlaying = model.playingAudioID == id
            let isLoading = model.loadingAudioID == id
            audioIcon.image = isLoading ? nil : (isPlaying ? UIImage(systemName: "stop.fill")
                : UIImage(named: "mic")?.withRenderingMode(.alwaysTemplate))
            audioIcon.tintColor = color
            playButton.accessibilityLabel = isPlaying
                ? voiceOver("reading.annotation.audio.stop", "음성 정지")
                : voiceOver("reading.annotation.audio.play", "음성 재생")
            deleteButton.setImage(Self.imageDeleteIcon, for: .normal)
            deleteButton.tintColor = UIColor(Color.iconOnAccent)
            deleteButton.backgroundColor = color
            deleteButton.layer.cornerRadius = 12
            spinner.color = color
            if isLoading { spinner.startAnimating() }
            else { spinner.stopAnimating() }
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if value?.attachment?.kind == .audio {
            // Figma의 좌우 12pt 여백, 20pt 아이콘, 8pt 간격을 유지한다.
            let labelWidth = ceil(timeLabel.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: 36)).width)
            let width = min(bounds.width, 12 + 20 + 8 + labelWidth + 12)
            let height = min(bounds.height, 36)
            audioBadge.frame = CGRect(x: 0, y: (bounds.height - height) / 2, width: width, height: height)
            audioBadge.layer.cornerRadius = height / 2
            playButton.frame = audioBadge.bounds
            audioIcon.frame = CGRect(x: 12, y: (height - 20) / 2, width: 20, height: 20)
            timeLabel.frame = CGRect(x: 40, y: 0, width: max(width - 52, 0), height: height)
            spinner.center = convert(CGPoint(x: 22, y: height / 2), from: audioBadge)
            let canvas = superview?.bounds ?? frame.insetBy(dx: -12, dy: -12)
            deleteButton.frame = CGRect(x: max(audioBadge.frame.minX - 12, canvas.minX - frame.minX),
                                        y: max(audioBadge.frame.minY - 12, canvas.minY - frame.minY),
                                        width: 24, height: 24)
            return
        }
        // 별도 패딩 없이 실제 사진 가장자리에 테두리와 편집 버튼을 붙인다.
        var imageSize = bounds.size
        if let image = imageView.image, image.size.width > 0, image.size.height > 0 {
            let scale = min(imageSize.width / image.size.width, imageSize.height / image.size.height)
            imageSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        }
        imageView.frame = CGRect(origin: .zero, size: imageSize)
        let imageBounds = imageView.frame
        imageBorderView.frame = imageBounds
        spinner.center = CGPoint(x: imageBounds.midX, y: imageBounds.midY)
        let canvas = superview?.bounds ?? frame.insetBy(dx: -12, dy: -12)
        deleteButton.frame = CGRect(x: max(-12, canvas.minX - frame.minX),
                                    y: max(-12, canvas.minY - frame.minY), width: 24, height: 24)
        resizeHandle.frame = CGRect(x: min(imageBounds.maxX - 12, canvas.maxX - frame.minX - 24),
                                    y: min(imageBounds.maxY - 12, canvas.maxY - frame.minY - 24), width: 24, height: 24)
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !isHidden, alpha > 0, isUserInteractionEnabled else { return nil }
        // 모서리 밖으로 나온 원형 삭제·크기 조절 컨트롤까지 터치를 받는다.
        for control in [deleteButton as UIView, resizeHandle] where !control.isHidden {
            if let hit = control.hitTest(convert(point, to: control), with: event) { return hit }
        }
        // 보이는 버튼은 24pt로 유지하면서 크기 조절 터치 영역은 44pt로 확보한다.
        if !resizeHandle.isHidden, resizeHandle.frame.insetBy(dx: -10, dy: -10).contains(point) {
            return resizeHandle
        }
        if value?.attachment?.kind == .audio, !audioBadge.frame.contains(point) { return nil }
        if value?.attachment?.kind == .image, !imageView.frame.contains(point) { return nil }
        return super.hitTest(point, with: event)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard !model.usesDrawingCanvas || touch.type == .direct else { return false }
        if gestureRecognizer.view === resizeHandle { return true }
        if gestureRecognizer === movePan || gestureRecognizer is UILongPressGestureRecognizer {
            // 재생 영역에서도 이동·길게 누르기를 받는다. 드래그가 시작되면 버튼 탭은 취소된다.
            return touch.view !== deleteButton && touch.view?.isDescendant(of: deleteButton) != true
                && touch.view !== resizeHandle
        }
        guard !(touch.view is UIControl), touch.view?.isDescendant(of: playButton) != true,
              touch.view !== resizeHandle else { return false }
        return true
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === movePan {
            return value?.authorId == model.userID
                && model.selectedID == id
        }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        ReadingAnnotationGesturePriority.prefersEditing(gestureRecognizer, over: otherGestureRecognizer)
    }

    /// 파일을 비동기로 가져와 축소 이미지를 만든다. 도중에 대상이 바뀌면 이전 결과는 버린다.
    private func loadImage(_ path: String, note: Annotation) {
        guard imagePath != path else { return }
        imagePath = path
        imageTask?.cancel()
        imageView.image = nil
        spinner.startAnimating()
        let model = model
        imageTask = Task { @MainActor [weak self] in
            do {
                let url = try await model.mediaFile(for: note)
                try Task.checkCancellation()
                let thumbnail = try await Task.detached { try ReadingImageFile.thumbnail(at: url) }.value
                guard let self, self.imagePath == path, !Task.isCancelled else { return }
                self.imageView.image = UIImage(cgImage: thumbnail)
                self.spinner.stopAnimating()
                self.setNeedsLayout()
            } catch {
                guard let self, self.imagePath == path, !Task.isCancelled else { return }
                self.imageView.image = UIImage(systemName: "photo.badge.exclamationmark")
                self.spinner.stopAnimating()
                self.imagePath = nil
            }
        }
    }

    @objc private func tapped() {
        if value?.authorId == model.userID { model.select(id) }
        else if value?.attachment?.kind == .audio { return }
        else { model.inspect(id) }
    }
    @objc private func playAudio() {
        // 영역 전체가 재생 버튼이므로, 내 음성은 탭할 때 선택도 함께 해 삭제·이동을 유지한다.
        if value?.authorId == model.userID { model.select(id) }
        model.toggleAudio(id)
    }
    @objc private func deleteNote() {
        guard value?.authorId == model.userID else { return }
        model.delete(id)
    }
    @objc private func longPressed(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, value?.authorId == model.userID else { return }
        model.select(id)
    }
    @objc private func resize(_ gesture: UIPanGestureRecognizer) {
        guard value?.authorId == model.userID, model.selectedID == id,
              let canvas = superview, canvas.bounds.width > 0, canvas.bounds.height > 0,
              imageView.image != nil else {
            isResizing = false
            return
        }
        if gesture.state == .began { isResizing = true }
        guard isResizing else { return }
        layoutIfNeeded()
        let visibleFrame = CGRect(origin: frame.origin, size: imageView.bounds.size)
        let rect = Self.resizedImageFrame(visibleFrame, by: gesture.translation(in: canvas), in: canvas.bounds)
        // 모델의 페이지 전체 재렌더링을 거치지 않고 손가락 움직임을 즉시 반영한다.
        UIView.performWithoutAnimation {
            frame = rect
            setNeedsLayout()
            layoutIfNeeded()
        }
        // 제한에 닿은 뒤 반대로 움직이면 누적된 드래그 거리 없이 바로 반응한다.
        gesture.setTranslation(.zero, in: canvas)
        if [.ended, .cancelled, .failed].contains(gesture.state) {
            isResizing = false
            model.updateFrame(id: id, x: rect.minX / canvas.bounds.width, y: rect.minY / canvas.bounds.height,
                              width: rect.width / canvas.bounds.width, height: rect.height / canvas.bounds.height,
                              persist: true)
        }
    }

    private static func resizedImageFrame(_ visibleFrame: CGRect, by delta: CGPoint, in canvas: CGRect) -> CGRect {
        let content = visibleFrame.size
        guard content.width > 0, content.height > 0 else { return visibleFrame }
        let proposedScale = 1 + (delta.x * content.width + delta.y * content.height)
            / (content.width * content.width + content.height * content.height)
        let minimumWidth = canvas.width * 0.2
        let minimumHeight = canvas.height * 0.075
        // 저장 영역의 최소 폭·높이는 따로 확보해 이미지 자체가 갑자기 커지지 않게 한다.
        let minimumScale = min(minimumWidth / content.width, minimumHeight / content.height)
        let maximumScale = min((canvas.maxX - visibleFrame.minX) / content.width,
                               (canvas.maxY - visibleFrame.minY) / content.height)
        let scale = min(max(proposedScale, minimumScale), maximumScale)
        guard scale > 0 else { return visibleFrame }
        return CGRect(origin: visibleFrame.origin,
                      size: CGSize(width: max(content.width * scale, minimumWidth),
                                   height: max(content.height * scale, minimumHeight)))
    }

    /// 화면 좌표를 0~1 비율로 바꿔 전달하므로, 화면 방향이 달라져도 같은 곳에 표시된다.
    @objc private func drag(_ gesture: UIPanGestureRecognizer) {
        guard value?.authorId == model.userID, model.selectedID == id,
              let canvas = superview, canvas.bounds.width > 0, canvas.bounds.height > 0 else { return }
        if gesture.state == .began { initialFrame = frame }
        let delta = gesture.translation(in: canvas)
        var rect = initialFrame
        rect.origin.x += delta.x
        rect.origin.y += delta.y
        let ended = [.ended, .cancelled, .failed].contains(gesture.state)
        model.updateFrame(id: id, x: rect.minX / canvas.bounds.width, y: rect.minY / canvas.bounds.height,
                          width: rect.width / canvas.bounds.width, height: rect.height / canvas.bounds.height,
                          persist: ended)
    }
}
