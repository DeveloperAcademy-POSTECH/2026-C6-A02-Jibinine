//
//  BookCoverView.swift
//  BookPizza
//

import SwiftUI
import UIKit

/// Preview Asset, 원격 이미지, 메타데이터 기반 기본 표지를 같은 규칙으로 표시합니다.
struct BookCoverView: View {
    /// 모든 화면 공통 표지 가로:세로 비율 (일반 단행본과 같은 2:3)
    /// - 각 화면은 표지 세로 길이를 정하고 가로는 이 비율로 계산한다
    static let aspectRatio: CGFloat = 2 / 3

    /// 미리 받기 등 화면 밖에서 쓰는 표지 주소 (표시할 때와 같은 검사 규칙)
    static func coverURL(for book: Book) -> URL? {
        makeCoverURL(from: book.coverImageURL)
    }

    static func height(forWidth width: CGFloat) -> CGFloat {
        width / aspectRatio
    }

    static func width(forHeight height: CGFloat) -> CGFloat {
        height * aspectRatio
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
        GeometryReader { geometry in
            ZStack {
                generatedCover

                if let coverURL {
                    remoteCover(url: coverURL)
                } else if let coverAssetName {
                    coverImage(Image(coverAssetName))
                }
            }
            .frame(
                width: geometry.size.width,
                height: geometry.size.height
            )
            .clipped()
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

            VStack(spacing: 0) {
                BookCoverArtworkView(
                    bookID: bookID,
                    title: title,
                    tint: bandColor
                )
                .frame(height: proxy.size.height * 0.36)

                VStack(alignment: .leading, spacing: 0) {
                    VStack(
                        alignment: .leading,
                        spacing: metrics.bandSpacing
                    ) {
                        Rectangle()
                            .fill(bandColor)
                            .frame(
                                width: metrics.titleWidth(for: title),
                                height: metrics.bandHeight
                            )

                        Text(title)
                            .font(
                                .custom(
                                    CoverMetrics.titleFontName,
                                    fixedSize: metrics.titleFontSize
                                )
                            )
                            .foregroundStyle(Color.textPrimary)
                            .multilineTextAlignment(.leading)
                            .lineLimit(Layout.titleLineLimit)
                            .minimumScaleFactor(Layout.minimumTitleScale)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(
                                maxWidth: .infinity,
                                alignment: .leading
                            )

                        Rectangle()
                            .fill(bandColor)
                            .frame(
                                width: metrics.titleWidth(for: title),
                                height: metrics.bandHeight
                            )
                    }
                    .frame(
                        maxWidth: .infinity,
                        alignment: .leading
                    )
                    .padding(.top, metrics.titleTopPadding)
                    .padding(.horizontal, metrics.horizontalPadding)

//
//                    Spacer(minLength: 0)
//
//                    Text(author)
//                        .font(.custom("Pretendard-Regular", fixedSize: metrics.authorFontSize))
//                        .foregroundStyle(Color.textSecondary)
//                        .lineLimit(1)
//                        .minimumScaleFactor(0.65)
//                        .frame(maxWidth: .infinity, alignment: .leading)
//                        .padding(.horizontal, metrics.horizontalPadding)
//                        .padding(.bottom, metrics.authorBottomPadding)
                }
                .frame(
                    maxWidth: .infinity,
                    maxHeight: .infinity,
                    alignment: .topLeading
                )
                .background(.white)
            }
        }
    }

    /// 원격 표지 또는 Preview에서 주입한 Asset을 동일한 크기 규칙으로 표시합니다.
    func coverImage(_ image: Image) -> some View {
        GeometryReader { geometry in
            image
                .resizable()
                .scaledToFill()
                .frame(
                    width: geometry.size.width,
                    height: geometry.size.height
                )
                .clipped()
        }
    }

    /// 다운로드 중에는 기본 표지를 유지하고 진행 상태만 겹쳐 표시합니다.
    @ViewBuilder
    func remoteCover(url: URL) -> some View {
        CachedRemoteBookCover(
            url: url,
            fallbackAssetName: coverAssetName,
            progressTint: bandColor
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
    var bandColor: Color {
        let colors: [Color] = [
            .illustrationTomatoBase,
            .illustrationPineappleBase,
            .illustrationMushroomBase,
            .illustrationBasilBase,
            .illustrationShrimpBase,
            .illustrationOliveBase
        ]

        return colors[
            Int(stableBookIDHash % UInt64(colors.count))
        ]
    }

    var stableBookIDHash: UInt64 {
        bookID.utf8.reduce(Layout.hashOffsetBasis) { partialResult, byte in
            (partialResult ^ UInt64(byte)) &* Layout.hashPrime
        }
    }
}

// MARK: - Cached Remote Book Cover

private struct CachedRemoteBookCover: View {
    let url: URL
    let fallbackAssetName: String?
    let progressTint: Color

    @State private var state: State

    init(url: URL, fallbackAssetName: String?, progressTint: Color) {
        self.url = url
        self.fallbackAssetName = fallbackAssetName
        self.progressTint = progressTint
        // 이미 받아 둔 표지면 로딩 표시 없이 첫 화면부터 표지를 그린다
        _state = SwiftUI.State(
            initialValue: BookCoverImageCache.shared.cachedImage(for: url).map(State.loaded) ?? .loading
        )
    }

    var body: some View {
        GeometryReader { geometry in
            Group {
                switch state {
                case .loading:
                    ProgressView()
                        .tint(progressTint)
                        .frame(
                            width: geometry.size.width,
                            height: geometry.size.height
                        )

                case .loaded(let image):
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(
                            width: geometry.size.width,
                            height: geometry.size.height
                        )
                        .clipped()

                case .failed:
                    if let fallbackAssetName {
                        Image(fallbackAssetName)
                            .resizable()
                            .scaledToFill()
                            .frame(
                                width: geometry.size.width,
                                height: geometry.size.height
                            )
                            .clipped()
                    }
                }
            }
            .frame(
                width: geometry.size.width,
                height: geometry.size.height
            )
        }
        .task(id: url) {
            if let cachedImage = BookCoverImageCache.shared.cachedImage(for: url) {
                state = .loaded(cachedImage)
                return
            }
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

// MARK: - Cover Metrics

private extension BookCoverView {
    struct CoverMetrics {
        static let titleFontName = "Pretendard-SemiBold"

        let size: CGSize

        var titleFontSize: CGFloat {
            size.width * 0.14
        }

        var authorFontSize: CGFloat {
            size.width * 0.10
        }

        var authorBottomPadding: CGFloat {
            size.width * 0.12
        }

        var horizontalPadding: CGFloat {
            size.width * 0.055
        }

        var titleTopPadding: CGFloat {
            size.width * 0.11
        }

        var bandHeight: CGFloat {
            size.width * 0.045
        }

        var bandSpacing: CGFloat {
            size.width * 0.03
        }

        /// 띠만 글자 너비에 맞춘다. 제목 자체는 안쪽 전체 너비로 줄바꿈한다.
        func titleWidth(for title: String) -> CGFloat {
            let available = max(
                1,
                size.width - horizontalPadding * 2
            )

            let font = UIFont(
                name: Self.titleFontName,
                size: titleFontSize
            ) ?? UIFont.boldSystemFont(ofSize: titleFontSize)

            let singleLineWidth = (title as NSString)
                .size(withAttributes: [.font: font])
                .width

            return min(
                available,
                max(1, ceil(singleLineWidth))
            )
        }
    }

    enum Layout {
        static let defaultCornerRadius: CGFloat = 12
        static let titleLineLimit = 3
        static let minimumTitleScale: CGFloat = 0.65
        static let hashOffsetBasis: UInt64 = 14_695_981_039_346_656_037
        static let hashPrime: UInt64 = 1_099_511_628_211
    }
}

// MARK: - Previews

#Preview("Generated Covers") {
    HStack(alignment: .top, spacing: 24) {
        ForEach(Book.mocks.prefix(4)) { book in
            BookCoverView(book: book)
                .frame(
                    width: 120,
                    height: BookCoverView.height(forWidth: 120)
                )
        }
    }
}

#Preview("표지 양식 · 짧은 제목과 긴 제목") {
    HStack(alignment: .top, spacing: 24) {
        ForEach(
            ["이방인", "제목이 겁나 긴 경우는 이런 식으로 표기"],
            id: \.self
        ) { title in
            BookCoverView(
                bookID: title,
                title: title,
                author: "작가 이름",
                coverImageURL: nil
            )
            .frame(
                width: 180,
                height: BookCoverView.height(forWidth: 180)
            )
        }
    }
    .padding(24)
}

#Preview("공통 일러스트 표지 · 책장 전체") {
    ScrollView {
        LazyVGrid(
            columns: Array(
                repeating: GridItem(.fixed(120), spacing: 20),
                count: 6
            ),
            spacing: 24
        ) {
            ForEach(BookCoverArtwork.entries) { entry in
                BookCoverView(
                    bookID: entry.id,
                    title: entry.title,
                    author: "",
                    coverImageURL: nil
                )
                .frame(
                    width: 120,
                    height: BookCoverView.height(forWidth: 120)
                )
            }
        }
        .padding(24)
    }
    .frame(width: 900, height: 760)
    .background(Color.surfaceCanvas)
}
