import UIKit
import SwiftUI

/// 페이지 위의 사진 또는 음성 메모 하나. 내 메모만 이동·삭제할 수 있다.
@MainActor
final class MediaAnnotationBox: UIView, UIGestureRecognizerDelegate {
    private let model: ReadingAnnotationsViewModel
    private let id: String
    private let imageView = UIImageView()
    private let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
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
        blurView.isUserInteractionEnabled = false
        blurView.clipsToBounds = true
        blurView.isHidden = true
        addSubview(blurView)
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        addSubview(imageView)
        AnalyticsTracker.mask(imageView) // 사진 메모는 UT 녹화에서 가림
        playButton.addTarget(self, action: #selector(playAudio), for: .touchUpInside)
        addSubview(audioBadge)
        audioBadge.addSubview(playButton)
        audioIcon.contentMode = .scaleAspectFit
        playButton.addSubview(audioIcon)
        timeLabel.font = UIFont(name: "Pretendard-Regular", size: 14) ?? .systemFont(ofSize: 14)
        timeLabel.textAlignment = .left
        audioBadge.addSubview(timeLabel)
        addSubview(spinner)
        deleteButton.addTarget(self, action: #selector(deleteNote), for: .touchUpInside)
        deleteButton.accessibilityLabel = "내 메모 삭제"
        addSubview(deleteButton)
        resizeHandle.image = Self.icon(named: "arrow-right-down")
        resizeHandle.contentMode = .center
        resizeHandle.layer.cornerRadius = 12
        resizeHandle.layer.borderWidth = 1
        resizeHandle.isUserInteractionEnabled = true
        let resizePan = UIPanGestureRecognizer(target: self, action: #selector(resize(_:)))
        resizePan.maximumNumberOfTouches = 1
        resizeHandle.addGestureRecognizer(resizePan)
        resizeHandle.accessibilityLabel = "사진 크기 조절 핸들"
        addSubview(resizeHandle)
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        tap.delegate = self
        movePan.addTarget(self, action: #selector(drag(_:)))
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
        guard let attachment = value.attachment else { return }
        let participantColor = model.displayColor(for: value)
        let color = participantColor.annotationUIColor
        let isImage = attachment.kind == .image
        let editable = selected && value.authorId == model.userID
        movePan.isEnabled = editable && !model.usesDrawingCanvas
        imageView.isHidden = !isImage
        audioBadge.isHidden = isImage
        deleteButton.isHidden = !editable
        resizeHandle.isHidden = !editable || !isImage
        deleteButton.tintColor = color
        layer.cornerRadius = isImage ? 20 : 6
        // 테두리를 배경에 그려 모서리의 원형 버튼 위로 선이 올라오지 않게 한다.
        blurView.layer.borderColor = color.cgColor
        blurView.layer.borderWidth = 1
        blurView.isHidden = !editable || !isImage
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
            accessibilityLabel = "사진 메모"
            accessibilityHint = "탭하여 선택하고, 드래그하여 메모를 이동할 수 있어요."
            loadImage(attachment.storagePath, note: value)
        } else {
            accessibilityLabel = "음성 메모"
            accessibilityHint = nil
            audioBadge.backgroundColor = participantColor.annotationBackgroundUIColor
            timeLabel.textColor = color
            timeLabel.text = AnnotationTime.label(attachment.duration ?? 0, padsMinutes: true)
            let isPlaying = model.playingAudioID == id
            let isLoading = model.loadingAudioID == id
            audioIcon.image = isLoading ? nil : (isPlaying ? UIImage(systemName: "stop.fill")
                : UIImage(named: "mic")?.withRenderingMode(.alwaysTemplate))
            audioIcon.tintColor = color
            playButton.accessibilityLabel = isPlaying ? "음성 정지" : "음성 재생"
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
            playButton.frame = CGRect(x: 0, y: 0, width: 36, height: height)
            audioIcon.frame = CGRect(x: 12, y: (height - 20) / 2, width: 20, height: 20)
            timeLabel.frame = CGRect(x: 40, y: 0, width: max(width - 52, 0), height: height)
            spinner.center = convert(CGPoint(x: 22, y: height / 2), from: audioBadge)
            let canvas = superview?.bounds ?? frame.insetBy(dx: -12, dy: -12)
            deleteButton.frame = CGRect(x: max(audioBadge.frame.minX - 12, canvas.minX - frame.minX),
                                        y: max(audioBadge.frame.minY - 12, canvas.minY - frame.minY),
                                        width: 24, height: 24)
            return
        }
        // 이미지 비율에 맞춘 실제 표시 영역에 테두리와 핸들을 붙인다.
        var imageSize = CGSize(width: max(bounds.width - 24, 0), height: max(bounds.height - 24, 0))
        if let image = imageView.image, image.size.width > 0, image.size.height > 0 {
            let scale = min(imageSize.width / image.size.width, imageSize.height / image.size.height)
            imageSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        }
        imageView.frame = CGRect(origin: CGPoint(x: 12, y: 12), size: imageSize)
        let imageBounds = CGRect(x: 0, y: 0, width: imageSize.width + 24, height: imageSize.height + 24)
        blurView.frame = imageBounds
        blurView.layer.cornerRadius = layer.cornerRadius
        blurView.layer.cornerCurve = layer.cornerCurve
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
        if value?.attachment?.kind == .image, !blurView.frame.contains(point) { return nil }
        return super.hitTest(point, with: event)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard !(touch.view is UIControl), touch.view?.isDescendant(of: playButton) != true,
              touch.view !== resizeHandle else { return false }
        return true
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === movePan {
            return value?.authorId == model.userID
                && model.selectedID == id && !model.usesDrawingCanvas
        }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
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
    @objc private func playAudio() { model.toggleAudio(id) }
    @objc private func deleteNote() {
        guard value?.authorId == model.userID else { return }
        guard value?.attachment?.kind == .audio else { model.delete(id); return }
        var responder: UIResponder? = self
        while let current = responder {
            if let controller = current as? UIViewController {
                guard controller.presentedViewController == nil, window != nil else { return }
                let alert = UIAlertController(title: "음성 메모를 삭제하시겠습니까?", message: nil, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "취소", style: .cancel))
                alert.addAction(UIAlertAction(title: "삭제", style: .destructive) { [weak self] _ in
                    guard let self else { return }
                    self.model.delete(self.id)
                })
                controller.present(alert, animated: true)
                return
            }
            responder = current.next
        }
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
        let visibleFrame = CGRect(origin: frame.origin, size: blurView.bounds.size)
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
        let content = CGSize(width: visibleFrame.width - 24, height: visibleFrame.height - 24)
        guard content.width > 0, content.height > 0 else { return visibleFrame }
        let proposedScale = 1 + (delta.x * content.width + delta.y * content.height)
            / (content.width * content.width + content.height * content.height)
        let minimumWidth = canvas.width * 0.2
        let minimumHeight = canvas.height * 0.075
        // 저장 영역의 최소 폭·높이는 따로 확보해 이미지 자체가 갑자기 커지지 않게 한다.
        let minimumScale = min(max(minimumWidth - 24, 1) / content.width,
                               max(minimumHeight - 24, 1) / content.height)
        let maximumScale = min((canvas.maxX - visibleFrame.minX - 24) / content.width,
                               (canvas.maxY - visibleFrame.minY - 24) / content.height)
        let scale = min(max(proposedScale, minimumScale), maximumScale)
        guard scale > 0 else { return visibleFrame }
        return CGRect(origin: visibleFrame.origin,
                      size: CGSize(width: max(content.width * scale + 24, minimumWidth),
                                   height: max(content.height * scale + 24, minimumHeight)))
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

#if DEBUG
private struct ImageAnnotationPreview: View {
    @StateObject private var model: ReadingAnnotationsViewModel
    private let store: ReadingPreviewStore
    private let selected: Bool

    init(color: ParticipantColor, selected: Bool = true) {
        let participant = Participant(roomId: "image-preview-room", userId: "preview-user", color: color)
        let store = ReadingPreviewStore(participant: participant)
        let model = ReadingAnnotationsViewModel(
            bookID: "image-preview-book", participant: participant, service: store, mediaService: store
        )
        model.observe(AnnotationScope(roomId: participant.roomId, bookId: model.bookID,
                                      editionID: "preview-edition", pageKeys: ["preview-page"]))
        self.store = store
        self.selected = selected
        _model = StateObject(wrappedValue: model)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text("이미지 메모").font(.title2.bold())
            Text("이미지 상자 어디든 드래그해 이동하고, 오른쪽 아래 버튼으로 크기를 조절할 수 있어요.")
                .font(.callout)
                .foregroundStyle(.secondary)
            ZStack(alignment: .topLeading) {
                Text("함께 읽은 책에는 서로의 생각이 남습니다.\n\n마음에 드는 문장 곁에 사진을 남겨 보세요.\n\n한 줄의 기록이 다음 사람에게 새로운 이야기가 됩니다.")
                    .font(.system(size: 20))
                    .lineSpacing(14)
                    .padding(24)
                    .allowsHitTesting(false)
                ImageAnnotationPreviewLayer(model: model)
            }
            .frame(height: 360)
            .background(Color.surfaceCanvas)
            HStack {
                Button("선택") { model.select("preview-image") }
                Button("선택 해제") { model.finishEditing() }
            }
            .buttonStyle(.bordered)
            .tint(Color(model.color.annotationUIColor))
            Spacer(minLength: 0)
        }
        .padding(32)
        .background(Color.surfaceCanvas)
        .preferredColorScheme(.light)
        .task {
            guard model.annotations.isEmpty,
                  let data = UIImage(named: "book-4")?.jpegData(compressionQuality: 0.9) else { return }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("reading-\(UUID().uuidString).jpg")
            defer { try? FileManager.default.removeItem(at: url) }
            let path = AnnotationAttachment.path(roomId: model.roomID, authorId: model.userID,
                                                 annotationId: "preview-image", kind: .image)
            do {
                try data.write(to: url)
                try await store.upload(AnnotationMediaFile(url: url, kind: .image), path: path)
                let note = Annotation(
                    id: "preview-image", roomId: model.roomID, bookId: model.bookID, authorId: model.userID,
                    editionID: "preview-edition", pageKey: "preview-page", color: model.color, text: "",
                    attachment: AnnotationAttachment(kind: .image, storagePath: path, duration: nil),
                    x: 0.15, y: 0.22, width: 0.6, height: 0.6, fontSize: 18, createdAt: .now, updatedAt: .now
                )
                try await store.create(note, actorID: model.userID)
                if selected { model.select(note.id) }
            } catch {
                assertionFailure("이미지 메모 프리뷰를 준비하지 못했어요: \(error)")
            }
        }
    }
}

private struct ImageAnnotationPreviewLayer: UIViewRepresentable {
    let model: ReadingAnnotationsViewModel

    func makeUIView(context: Context) -> AnnotationOverlayView {
        AnnotationOverlayView(model: model, pageKey: "preview-page")
    }

    func updateUIView(_ uiView: AnnotationOverlayView, context: Context) {}
}

#Preview("이미지 메모 · 선택 중") {
    ImageAnnotationPreview(color: .color1)
}

#Preview("이미지 메모 · 선택 해제") {
    ImageAnnotationPreview(color: .color2, selected: false)
}
#endif
