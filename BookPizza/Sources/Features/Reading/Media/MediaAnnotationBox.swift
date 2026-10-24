import UIKit

/// 페이지 위의 사진 또는 음성 메모 하나. 내 메모만 이동·삭제할 수 있다.
@MainActor
final class MediaAnnotationBox: UIView, UIGestureRecognizerDelegate {
    private let model: ReadingAnnotationsViewModel
    private let id: String
    private let imageView = UIImageView()
    private let playButton = UIButton(type: .system)
    private let timeLabel = UILabel()
    private let header = UILabel()
    private let deleteButton = UIButton(type: .system)
    private let resizeHandle = UIImageView(image: UIImage(systemName: "arrow.down.right"))
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let imagePan = UIPanGestureRecognizer()
    private var value: Annotation?
    private var initialFrame = CGRect.zero
    private var imagePath: String?
    private var imageTask: Task<Void, Never>?

    init(model: ReadingAnnotationsViewModel, id: String) {
        self.model = model
        self.id = id
        super.init(frame: .zero)
        layer.cornerRadius = 6
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        addSubview(imageView)
        AnalyticsTracker.mask(imageView) // 사진 메모는 UT 녹화에서 가림
        playButton.addTarget(self, action: #selector(playAudio), for: .touchUpInside)
        addSubview(playButton)
        timeLabel.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        timeLabel.textAlignment = .right
        playButton.addSubview(timeLabel)
        addSubview(spinner)
        header.text = "⠿"
        header.isUserInteractionEnabled = true
        header.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(drag(_:))))
        header.accessibilityLabel = "메모 이동 핸들"
        addSubview(header)
        deleteButton.setImage(UIImage(systemName: "trash"), for: .normal)
        deleteButton.addTarget(self, action: #selector(deleteNote), for: .touchUpInside)
        deleteButton.accessibilityLabel = "내 메모 삭제"
        addSubview(deleteButton)
        resizeHandle.contentMode = .center
        resizeHandle.isUserInteractionEnabled = true
        resizeHandle.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(resize(_:))))
        resizeHandle.accessibilityLabel = "사진 크기 조절 핸들"
        addSubview(resizeHandle)
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        tap.delegate = self
        imagePan.addTarget(self, action: #selector(drag(_:)))
        imagePan.delegate = self
        addGestureRecognizer(imagePan)
        tap.require(toFail: imagePan)
        addGestureRecognizer(tap)
        addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(longPressed(_:))))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 메모 종류에 따라 사진 또는 재생 버튼을 표시하고, 선택한 내 메모에 편집 핸들을 붙인다.
    func configure(_ value: Annotation, selected: Bool) {
        self.value = value
        guard let attachment = value.attachment else { return }
        let color = model.displayColor(for: value).annotationUIColor
        let isImage = attachment.kind == .image
        let editable = selected && value.authorId == model.userID
        imagePan.isEnabled = editable && isImage && !model.usesDrawingCanvas
        imageView.isHidden = !isImage
        playButton.isHidden = isImage
        header.isHidden = !editable
        deleteButton.isHidden = !editable
        resizeHandle.isHidden = !editable || !isImage
        header.textColor = color
        deleteButton.tintColor = color
        resizeHandle.tintColor = color
        playButton.tintColor = color
        timeLabel.textColor = color
        layer.borderColor = color.cgColor
        layer.borderWidth = editable ? 1 : 0
        if isImage {
            accessibilityLabel = "사진 메모"
            loadImage(attachment.storagePath, note: value)
        } else {
            timeLabel.text = AnnotationTime.label(attachment.duration ?? 0)
            let isPlaying = model.playingAudioID == id
            playButton.setImage(UIImage(systemName: isPlaying ? "stop.fill" : "mic.fill"), for: .normal)
            playButton.imageView?.contentMode = .scaleAspectFit
            playButton.contentHorizontalAlignment = .left
            playButton.accessibilityLabel = isPlaying ? "음성 정지" : "음성 재생"
            if model.loadingAudioID == id { spinner.startAnimating() }
            else { spinner.stopAnimating() }
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        header.frame = CGRect(x: 6, y: 0, width: max(bounds.width - 42, 0), height: 24)
        deleteButton.frame = CGRect(x: max(bounds.width - 36, 0), y: 0, width: 36, height: 28)
        let content = CGRect(x: 4, y: 24, width: max(bounds.width - 8, 0), height: max(bounds.height - 28, 0))
        imageView.frame = content
        playButton.frame = content
        timeLabel.frame = CGRect(x: 30, y: 0, width: max(content.width - 34, 0), height: content.height)
        spinner.center = CGPoint(x: bounds.midX, y: bounds.midY)
        resizeHandle.frame = CGRect(x: max(bounds.width - 28, 0), y: max(bounds.height - 28, 0), width: 28, height: 28)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard !(touch.view is UIControl), touch.view?.isDescendant(of: playButton) != true,
              touch.view !== header, touch.view !== resizeHandle else { return false }
        return true
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === imagePan {
            return value?.attachment?.kind == .image && value?.authorId == model.userID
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
            } catch {
                guard let self, self.imagePath == path, !Task.isCancelled else { return }
                self.imageView.image = UIImage(systemName: "photo.badge.exclamationmark")
                self.spinner.stopAnimating()
                self.imagePath = nil
            }
        }
    }

    @objc private func tapped() {
        if value?.attachment?.kind == .audio { model.toggleAudio(id) }
        else if value?.authorId == model.userID { model.select(id) }
        else { model.inspect(id) }
    }
    @objc private func playAudio() { model.toggleAudio(id) }
    @objc private func deleteNote() { model.delete(id) }
    @objc private func longPressed(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, value?.authorId == model.userID else { return }
        model.select(id)
    }
    @objc private func drag(_ gesture: UIPanGestureRecognizer) { transformBox(gesture, resizing: false) }
    @objc private func resize(_ gesture: UIPanGestureRecognizer) { transformBox(gesture, resizing: true) }

    /// 화면 좌표를 0~1 비율로 바꿔 전달하므로, 화면 방향이 달라져도 같은 곳에 표시된다.
    private func transformBox(_ gesture: UIPanGestureRecognizer, resizing: Bool) {
        guard value?.authorId == model.userID, model.selectedID == id,
              let canvas = superview, canvas.bounds.width > 0, canvas.bounds.height > 0 else { return }
        if gesture.state == .began { initialFrame = frame }
        let delta = gesture.translation(in: canvas)
        var rect = initialFrame
        if resizing { rect.size.width += delta.x; rect.size.height += delta.y }
        else { rect.origin.x += delta.x; rect.origin.y += delta.y }
        let ended = [.ended, .cancelled, .failed].contains(gesture.state)
        model.updateFrame(id: id, x: rect.minX / canvas.bounds.width, y: rect.minY / canvas.bounds.height,
                          width: rect.width / canvas.bounds.width, height: rect.height / canvas.bounds.height,
                          persist: ended)
    }
}
