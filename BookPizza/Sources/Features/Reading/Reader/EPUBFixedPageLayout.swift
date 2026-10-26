import CoreGraphics
import Foundation

/// 고정형 EPUB은 원본 페이지를 다시 나누지 않고 기존 600×800 필기 캔버스 안에 비율대로 맞춘다.
/// 텍스트형의 분할 CSS·판본 식별자와 분리해 기존 필기의 위치를 유지한다.
nonisolated enum EPUBFixedPageLayout {
    static let identifier = "bookpizza-epub-fixed-canvas-600x800-v1"

    static func viewport(width: Double, height: Double) -> CGSize? {
        guard width.isFinite, height.isFinite, width > 0, height > 0,
              width <= 20_000, height <= 20_000 else { return nil }
        return CGSize(width: width, height: height)
    }

    /// 원본 HTML을 로딩하기 전에 WebView의 크기를 정해 WebKit의 초기 viewport 배율이 달라지지 않게 한다.
    static func viewport(in html: String) -> CGSize? {
        guard let tags = try? NSRegularExpression(pattern: #"<meta\b[^>]*>"#, options: [.caseInsensitive]) else { return nil }
        for tag in tags.matches(in: html, range: NSRange(html.startIndex..., in: html)) {
            guard let range = Range(tag.range, in: html) else { continue }
            let element = String(html[range])
            guard capture(#"(?:^|\s)name\s*=\s*["'](viewport)["']"#, in: element) != nil else { continue }
            guard let content = capture(#"(?:^|\s)content\s*=\s*["']([^"']*)["']"#, in: element),
                  let width = capture(#"\bwidth\s*=\s*([0-9]+(?:\.[0-9]+)?)"#, in: content).flatMap(Double.init),
                  let height = capture(#"\bheight\s*=\s*([0-9]+(?:\.[0-9]+)?)"#, in: content).flatMap(Double.init) else { return nil }
            return viewport(width: width, height: height)
        }
        return nil
    }

    private static func capture(_ pattern: String, in value: String) -> String? {
        guard let expression = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = expression.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)),
              let range = Range(match.range(at: 1), in: value) else { return nil }
        return String(value[range])
    }

    static func frame(viewport: CGSize, in canvas: CGSize) -> CGRect {
        guard viewport.width > 0, viewport.height > 0, canvas.width > 0, canvas.height > 0 else { return .zero }
        let scale = min(canvas.width / viewport.width, canvas.height / viewport.height)
        let size = CGSize(width: viewport.width * scale, height: viewport.height * scale)
        return CGRect(x: (canvas.width - size.width) / 2, y: (canvas.height - size.height) / 2,
                      width: size.width, height: size.height)
    }

    /// 출판사의 HTML·CSS·viewport는 수정하지 않는다. 페이지의 원래 크기와 자원 준비만 확인한다.
    /// 이후 WKWebView 자체를 그 크기로 배치하고 캔버스 안에서 함께 축소한다.
    static let readinessScript = #"""
    function withTimeout(promise, label) {
        return new Promise((resolve, reject) => {
            const timer = setTimeout(() => reject(new Error(label + " 준비 시간이 초과됐어요.")), 15000);
            Promise.resolve(promise).then(value => {
                clearTimeout(timer); resolve(value);
            }, error => { clearTimeout(timer); reject(error); });
        });
    }
    const viewport = document.querySelector("meta[name='viewport' i]");
    const content = viewport ? viewport.getAttribute("content") || "" : "";
    const width = Number((content.match(/\bwidth\s*=\s*([0-9]+(?:\.[0-9]+)?)/i) || [])[1]);
    const height = Number((content.match(/\bheight\s*=\s*([0-9]+(?:\.[0-9]+)?)/i) || [])[1]);
    if (!Number.isFinite(width) || !Number.isFinite(height) || width <= 0 || height <= 0 ||
        width > 20000 || height > 20000) {
        throw new Error("고정 페이지의 원본 크기를 확인할 수 없어요.");
    }
    if (document.fonts) {
        await withTimeout(document.fonts.ready, "폰트");
        if (Array.from(document.fonts).some(font => font.status === "error")) {
            throw new Error("본문 폰트를 불러오지 못했어요.");
        }
    }
    await Promise.all(Array.from(document.images).map(async image => {
        image.loading = "eager";
        if (!image.complete) {
            await withTimeout(new Promise((resolve, reject) => {
                image.addEventListener("load", resolve, { once: true });
                image.addEventListener("error", () => reject(new Error("본문 이미지를 불러오지 못했어요.")), { once: true });
            }), "이미지");
        }
        if (!image.naturalWidth || !image.naturalHeight) throw new Error("본문 이미지를 확인해 주세요.");
        if (image.decode) await withTimeout(image.decode(), "이미지");
    }));
    return { width, height };
    """#
}
