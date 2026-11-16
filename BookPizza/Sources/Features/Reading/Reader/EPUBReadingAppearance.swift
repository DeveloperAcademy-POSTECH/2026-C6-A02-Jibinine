import UIKit

/// 색상만 바꾸며 본문 배치와 공용 페이지·필기 좌표는 유지한다.
@MainActor
enum EPUBReadingAppearance {
    static let background = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(named: "color-semantic/surface-reading-background")!.resolvedColor(with: traits)
            : .white
    }

    /// 페이지 분할 스크립트와 분리하여 테마 변경으로 페이지 캐시를 무효화하지 않는다.
    /// 텍스트 EPUB의 삽화와 SVG 내부 색상은 원본을 유지한다. 고정형은 별도 이미지 처리를 덧붙인다.
    static var installScript: String {
        let dark = UITraitCollection(userInterfaceStyle: .dark)
        let background = cssColor(Self.background.resolvedColor(with: dark))
        let text = cssColor(UIColor(named: "color-semantic/text-reading")!.resolvedColor(with: dark))
        return """
        (() => {
            const style = document.createElementNS('http://www.w3.org/1999/xhtml', 'style');
            style.textContent = `
                :root { color-scheme: light dark; }
                @media (prefers-color-scheme: dark) {
                    :root, :root body { background: \(background) !important; color: \(text) !important; }
                    #bp-flow { color: \(text) !important; background-color: transparent !important; }
                    #bp-flow *:not(img, svg, svg *, video, canvas, math, math *) {
                        color: \(text) !important;
                        -webkit-text-fill-color: \(text) !important;
                        background-color: transparent !important;
                    }
                    #bp-flow a { color: \(text) !important; }
                }
            `;
            document.head.appendChild(style);
        })();
        """
    }

    /// 이미지로 만든 고정형 책도 흑백 종이 페이지만 변환한다. 표지·컬러 사진은 유지한다.
    static func fixedLayoutInstallScript(preservesCover: Bool) -> String {
        let color = background.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return installScript + """
        (() => {
            window.__bpAppearanceReady = (async () => {
                if (\(preservesCover ? "true" : "false")) return;
                const ns = 'http://www.w3.org/2000/svg';
                const svg = document.createElementNS(ns, 'svg');
                svg.setAttribute('aria-hidden', 'true');
                svg.style.cssText = 'position:absolute;width:0;height:0;pointer-events:none';
                svg.innerHTML = `<defs><filter id="bp-paper-tone" color-interpolation-filters="sRGB">
                    <feColorMatrix type="matrix" values="-1 0 0 0 1 0 -1 0 0 1 0 0 -1 0 1 0 0 0 1 0"/>
                    <feComponentTransfer>
                        <feFuncR type="table" tableValues="\(r) 1"/>
                        <feFuncG type="table" tableValues="\(g) 1"/>
                        <feFuncB type="table" tableValues="\(b) 1"/>
                    </feComponentTransfer></filter></defs>`;
                document.body.appendChild(svg);
                const style = document.createElementNS('http://www.w3.org/1999/xhtml', 'style');
                style.textContent = '@media (prefers-color-scheme:dark) { img.bp-paper-image { filter:url("#bp-paper-tone") !important; } }';
                document.head.appendChild(style);
                for (const image of Array.from(document.images)) {
                    try {
                        await image.decode();
                        // 작은 삽화는 제외하고 페이지 크기의 종이 이미지만 검사한다.
                        if (image.naturalWidth < 400 || image.naturalHeight < 400) continue;
                        const canvas = document.createElementNS('http://www.w3.org/1999/xhtml', 'canvas');
                        canvas.width = 96; canvas.height = 96;
                        const context = canvas.getContext('2d', { willReadFrequently:true });
                        context.drawImage(image, 0, 0, 96, 96);
                        const data = context.getImageData(0, 0, 96, 96).data;
                        let paper = 0, colored = 0;
                        for (let i = 0; i < data.length; i += 4) {
                            const hi = Math.max(data[i],data[i+1],data[i+2]);
                            const lo = Math.min(data[i],data[i+1],data[i+2]);
                            if (lo > 225) paper++;
                            if (hi - lo > 45) colored++;
                        }
                        if (paper / 9216 > 0.60 && colored / 9216 < 0.015) image.classList.add('bp-paper-image');
                    } catch (_) { /* 디코딩·픽셀 검사가 불가능한 이미지는 원본 유지 */ }
                }
            })();
        })();
        """
    }

    private static func cssColor(_ color: UIColor) -> String {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return "rgb(\(Int((red * 255).rounded())), \(Int((green * 255).rounded())), \(Int((blue * 255).rounded())))"
    }
}
