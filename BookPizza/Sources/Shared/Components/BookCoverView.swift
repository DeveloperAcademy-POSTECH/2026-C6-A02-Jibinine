//
//  BookCoverView.swift
//  BookPizza
//

import SwiftUI
import UIKit

/// Preview Asset, 원격 이미지, 메타데이터 기반 기본 표지를 같은 규칙으로 표시합니다.
struct BookCoverView: View {
    /// 책장 기준 가로:세로 비율. 모든 화면의 표지는 이 값으로 높이를 계산한다.
    static let aspectRatio: CGFloat = 120 / 218

    static func height(forWidth width: CGFloat) -> CGFloat {
        width / aspectRatio
    }

    private let bookID: Book.ID
    private let title: String
    private let author: String
    private let coverURL: URL?
    private let coverAssetName: String?
    private let cornerRadius: CGFloat

    init(
        book: Book,
        coverAssetName: String? = nil,
        cornerRadius: CGFloat = Layout.defaultCornerRadius
    ) {
        bookID = book.id
        title = book.title
        author = book.author
        coverURL = Self.makeCoverURL(from: book.coverImageURL)
        self.coverAssetName = coverAssetName
        self.cornerRadius = cornerRadius
    }

    /// Book 전체 모델을 보유하지 않는 Room 표시 화면에서도 같은 표지 규칙을 사용한다.
    init(
        bookID: Book.ID,
        title: String,
        author: String,
        coverImageURL: URL?,
        coverAssetName: String? = nil,
        cornerRadius: CGFloat = Layout.defaultCornerRadius
    ) {
        self.bookID = bookID
        self.title = title
        self.author = author
        coverURL = Self.validatedCoverURL(coverImageURL)
        self.coverAssetName = coverAssetName
        self.cornerRadius = cornerRadius
    }

    var body: some View {
        ZStack {
            generatedCover

            if let coverURL {
                remoteCover(url: coverURL)
            } else if let coverAssetName {
                coverImage(Image(coverAssetName))
            }
        }
        .aspectRatio(Self.aspectRatio, contentMode: .fit)
        .clipShape(.rect(cornerRadius: cornerRadius))
        .contentShape(.rect(cornerRadius: cornerRadius))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(author) 표지")
    }
}

private extension BookCoverView {
    /// 원격 표지가 없거나 로딩에 실패해도 빈 영역 대신 항상 유지되는 기본 표지입니다.
    var generatedCover: some View {
        GeometryReader { proxy in
            let metrics = CoverMetrics(size: proxy.size)
            let palette = generatedPalette

            ZStack {
                palette.background

                LinearGradient(
                    colors: [
                        Color.surfaceCanvas.opacity(Layout.topHighlightOpacity),
                        Color.overlayScrim.opacity(Layout.bottomShadeOpacity)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                RoundedRectangle(cornerRadius: max(0, cornerRadius - Layout.innerBorderInset))
                    .stroke(
                        palette.foreground.opacity(Layout.innerBorderOpacity),
                        lineWidth: Layout.innerBorderWidth
                    )
                    .padding(Layout.innerBorderInset)

                Rectangle()
                    .fill(palette.foreground.opacity(Layout.spineOpacity))
                    .frame(width: Layout.spineWidth)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, Layout.spineLeadingInset)

                VStack(spacing: metrics.textSpacing) {
                    Text(title)
                        .font(
                            .custom(
                                "Pretendard-Bold",
                                size: metrics.titleFontSize,
                                relativeTo: .title3
                            )
                        )
                        .multilineTextAlignment(.center)
                        .lineLimit(Layout.titleLineLimit)
                        .minimumScaleFactor(Layout.minimumTitleScale)

                    Spacer(minLength: metrics.minimumSpacerLength)

                    Text(author)
                        .font(
                            .custom(
                                "Pretendard-SemiBold",
                                size: metrics.authorFontSize,
                                relativeTo: .caption
                            )
                        )
                        .lineLimit(1)
                        .minimumScaleFactor(Layout.minimumAuthorScale)
                }
                .foregroundStyle(palette.foreground)
                .padding(.horizontal, metrics.horizontalPadding)
                .padding(.vertical, metrics.verticalPadding)
            }
        }
    }

    /// 원격 표지 또는 Preview에서 주입한 Asset을 동일한 크기 규칙으로 표시합니다.
    func coverImage(_ image: Image) -> some View {
        image
            .resizable()
            .scaledToFill()
    }

    /// 다운로드 중에는 기본 표지를 유지하고 진행 상태만 겹쳐 표시합니다.
    @ViewBuilder
    func remoteCover(url: URL) -> some View {
        CachedRemoteBookCover(
            url: url,
            fallbackAssetName: coverAssetName,
            progressTint: generatedPalette.foreground
        )
    }

    /// 원격 표지 다운로드 실패 시 Preview Asset을 사용하고, Asset도 없으면 생성 표지를 유지합니다.
    @ViewBuilder
    var assetCover: some View {
        if let coverAssetName {
            coverImage(Image(coverAssetName))
        }
    }

    /// Firebase Storage 다운로드 URL로 사용할 수 있는 HTTP(S) 주소만 허용합니다.
    static func makeCoverURL(from rawURL: String?) -> URL? {
        guard
            let rawURL = rawURL?.trimmingCharacters(in: .whitespacesAndNewlines),
            !rawURL.isEmpty,
            let url = URL(string: rawURL)
        else {
            return nil
        }

        return validatedCoverURL(url)
    }

    static func validatedCoverURL(_ url: URL?) -> URL? {
        guard
            let url,
            let scheme = url.scheme?.lowercased(),
            scheme == "https" || scheme == "http"
        else {
            return nil
        }

        return url
    }

    /// Swift의 무작위 `hashValue` 대신 안정적인 해시를 사용해 앱을 다시 실행해도 같은 색상을 유지합니다.
    var generatedPalette: CoverPalette {
        let palettes = CoverPalette.all
        let index = Int(stableBookIDHash % UInt64(palettes.count))
        return palettes[index]
    }

    var stableBookIDHash: UInt64 {
        bookID.utf8.reduce(Layout.hashOffsetBasis) { partialResult, byte in
            (partialResult ^ UInt64(byte)) &* Layout.hashPrime
        }
    }
}

private struct CachedRemoteBookCover: View {
    let url: URL
    let fallbackAssetName: String?
    let progressTint: Color

    @State private var state = State.loading

    var body: some View {
        Group {
            switch state {
            case .loading:
                ProgressView()
                    .tint(progressTint)
            case .loaded(let image):
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            case .failed:
                if let fallbackAssetName {
                    Image(fallbackAssetName)
                        .resizable()
                        .scaledToFill()
                }
            }
        }
        .task(id: url) {
            state = .loading

            do {
                let image = try await BookCoverImageCache.shared.image(for: url)
                try Task.checkCancellation()
                state = .loaded(image)
            } catch is CancellationError {
                return
            } catch {
                state = .failed
            }
        }
    }

    private enum State {
        case loading
        case loaded(UIImage)
        case failed
    }
}

private extension BookCoverView {
    struct CoverPalette {
        let background: Color
        let foreground: Color

        static var all: [CoverPalette] {
            [
                CoverPalette(
                    background: .illustrationTomatoBase,
                    foreground: .textOnAccent
                ),
                CoverPalette(
                    background: .illustrationBasilBase,
                    foreground: .textOnAccent
                ),
                CoverPalette(
                    background: .illustrationOliveBase,
                    foreground: .textOnAccent
                ),
                CoverPalette(
                    background: .actionPrimaryBackground,
                    foreground: .textOnAccent
                ),
                CoverPalette(
                    background: .illustrationPineappleBase,
                    foreground: .textPrimary
                ),
                CoverPalette(
                    background: .illustrationMushroomBase,
                    foreground: .textPrimary
                ),
                CoverPalette(
                    background: .illustrationShrimpBase,
                    foreground: .textPrimary
                )
            ]
        }
    }

    struct CoverMetrics {
        let size: CGSize

        var titleFontSize: CGFloat {
            min(max(size.width * 0.16, 12), 28)
        }

        var authorFontSize: CGFloat {
            min(max(size.width * 0.09, 10), 16)
        }

        var horizontalPadding: CGFloat {
            min(max(size.width * 0.12, 10), 28)
        }

        var verticalPadding: CGFloat {
            min(max(size.height * 0.12, 14), 40)
        }

        var textSpacing: CGFloat {
            min(max(size.height * 0.035, 6), 16)
        }

        var minimumSpacerLength: CGFloat {
            min(max(size.height * 0.08, 12), 32)
        }
    }

    enum Layout {
        static let defaultCornerRadius: CGFloat = 8
        static let innerBorderInset: CGFloat = 8
        static let innerBorderWidth: CGFloat = 1
        static let innerBorderOpacity: CGFloat = 0.36
        static let spineWidth: CGFloat = 2
        static let spineLeadingInset: CGFloat = 7
        static let spineOpacity: CGFloat = 0.2
        static let topHighlightOpacity: CGFloat = 0.08
        static let bottomShadeOpacity: CGFloat = 0.2
        static let titleLineLimit = 3
        static let minimumTitleScale: CGFloat = 0.65
        static let minimumAuthorScale: CGFloat = 0.75
        static let hashOffsetBasis: UInt64 = 14_695_981_039_346_656_037
        static let hashPrime: UInt64 = 1_099_511_628_211
    }
}

#Preview("Generated Covers") {
    HStack(alignment: .top, spacing: 24) {
        ForEach(Book.mocks.prefix(4)) { book in
            BookCoverView(book: book)
                .frame(width: 120, height: BookCoverView.height(forWidth: 120))
        }
    }
}
