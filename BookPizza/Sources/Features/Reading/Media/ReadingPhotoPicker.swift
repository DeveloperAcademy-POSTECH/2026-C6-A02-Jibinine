import ImageIO
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// iPad의 기본 사진 선택 화면을 SwiftUI에서 연다. 선택한 사진 한 장을 임시 JPEG로 전달한다.
struct ReadingPhotoPicker: UIViewControllerRepresentable {
    let onSelection: @MainActor (Result<AnnotationMediaFile?, Error>) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration()
        configuration.filter = .images
        configuration.selectionLimit = 1
        let controller = PHPickerViewController(configuration: configuration)
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: PHPickerViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(onSelection: onSelection) }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        private let onSelection: @MainActor (Result<AnnotationMediaFile?, Error>) -> Void
        private var finished = false

        init(onSelection: @escaping @MainActor (Result<AnnotationMediaFile?, Error>) -> Void) {
            self.onSelection = onSelection
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            guard let provider = results.first?.itemProvider else { finish(.success(nil)); return }
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { [weak self] data, error in
                // 큰 사진을 줄이는 작업은 메인 화면 밖에서 처리해 선택 화면이 멈추지 않게 한다.
                Task.detached {
                    let result: Result<AnnotationMediaFile?, Error>
                    do {
                        guard let data else { throw error ?? AnnotationError.invalidData }
                        result = .success(try ReadingImageFile.prepare(data))
                    } catch { result = .failure(error) }
                    guard let self else {
                        if case .success(let file) = result { file?.removeTemporaryFile() }
                        return
                    }
                    await self.finish(result)
                }
            }
        }

        private func finish(_ result: Result<AnnotationMediaFile?, Error>) {
            guard !finished else {
                if case .success(let file) = result { file?.removeTemporaryFile() }
                return
            }
            finished = true
            onSelection(result)
        }
    }
}

/// 표시용 축소 이미지와 업로드용 JPEG를 만든다. 원본 크기를 그대로 메모리에 올리지 않는다.
nonisolated enum ReadingImageFile {
    static func thumbnail(at url: URL) throws -> CGImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1800
              ] as CFDictionary) else { throw AnnotationError.invalidData }
        return image
    }

    /// 사진 방향을 반영해 최대 1800px로 줄이고, 업로드할 임시 파일과 가로세로 비율을 만든다.
    static func prepare(_ data: Data) throws -> AnnotationMediaFile {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1800
              ] as CFDictionary) else { throw AnnotationError.invalidData }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("reading-\(UUID().uuidString).jpg")
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw AnnotationError.invalidData }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            try? FileManager.default.removeItem(at: url)
            throw AnnotationError.invalidData
        }
        return AnnotationMediaFile(url: url, kind: .image, aspectRatio: Double(image.width) / Double(image.height))
    }
}

/// 사진 선택 → 업로드 요청을 연결한다. 실패하면 파일을 유지해 같은 사진으로 재시도할 수 있다.
struct ImageMemoAttachmentView: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    let onSave: @MainActor (AnnotationMediaFile) async -> Bool
    let onCancel: () -> Void
    @State private var file: AnnotationMediaFile?
    @State private var isSaving = false
    @State private var hasFailed = false

    var body: some View {
        Group {
            if file == nil && !hasFailed {
                ReadingPhotoPicker { result in
                    switch result {
                    case .success(let selected):
                        guard let selected else { onCancel(); return }
                        file = selected
                        save()
                    case .failure: hasFailed = true
                    }
                }
            } else {
                VStack(spacing: 20) {
                    if isSaving {
                        Color.clear
                            .frame(width: 112, height: 112)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(voiceOver("reading.photo.saving", "사진 메모 저장 중"))
                    }
                    if hasFailed {
                        Text("사진을 저장하지 못했어요.")
                        if file != nil { Button("다시 저장") { save() } }
                        Button("취소") { file?.removeTemporaryFile(); onCancel() }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .interactiveDismissDisabled(isSaving)
        .onDisappear { if !isSaving { file?.removeTemporaryFile() } }
    }

    private func save() {
        guard let file, !isSaving else { return }
        isSaving = true
        hasFailed = false
        Task {
            let saved = await onSave(file)
            isSaving = false
            hasFailed = !saved
            if saved { file.removeTemporaryFile() }
        }
    }
}

/// 사진 메모를 누르면 열리는 읽기 전용 상세 이미지. 파일 경로가 바뀌면 다시 불러온다.
struct ReadingAttachmentImage: View {
    @Environment(\.voiceOverLocalization) private var voiceOver
    let note: Annotation
    let model: ReadingAnnotationsViewModel
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let image { Image(uiImage: image).resizable().scaledToFit() }
            else if failed { Image(systemName: "photo.badge.exclamationmark") }
            else {
                Color.clear
                    .frame(width: 112, height: 112)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(voiceOver("reading.photo.loading", "사진 메모 불러오는 중"))
            }
        }
        .task(id: note.attachment?.storagePath) {
            do {
                let url = try await model.mediaFile(for: note)
                let thumbnail = try await Task.detached { try ReadingImageFile.thumbnail(at: url) }.value
                try Task.checkCancellation()
                image = UIImage(cgImage: thumbnail)
            } catch is CancellationError {
            } catch { failed = true }
        }
    }
}
