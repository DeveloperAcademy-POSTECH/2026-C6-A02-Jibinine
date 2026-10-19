import ImageIO
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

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

struct ImageMemoAttachmentView: View {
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
                    if isSaving { ProgressView() }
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

struct ReadingAttachmentImage: View {
    let note: Annotation
    let model: ReadingAnnotationsViewModel
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let image { Image(uiImage: image).resizable().scaledToFit() }
            else if failed { Image(systemName: "photo.badge.exclamationmark") }
            else { ProgressView() }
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
