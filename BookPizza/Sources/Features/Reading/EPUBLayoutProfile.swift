import CoreGraphics
import Foundation

/// One app-owned edition geometry. Rotation scales pages; it must not repaginate them.
/// Bump `identifier` whenever typography, pagination CSS, or the page dimensions change.
/// This is a reflowable-EPUB prototype, not a replacement for EPUB conformance testing.
struct EPUBLayoutProfile {
    static let shared = Self()

    let width: CGFloat = 600
    let height: CGFloat = 800
    let margin: CGFloat = 48
    let fontSize: CGFloat = 18
    let lineHeight: CGFloat = 1.65

    var pageSize: CGSize { CGSize(width: width, height: height) }
    var identifier: String { "bookpizza-epub-ltr-600x800-georgia18-v1" }

    /// Install at document end in an isolated content world. The page's original scripts
    /// must be disabled independently in WKWebpagePreferences. Keep the publisher's head
    /// styles and markup, then constrain the chapter to an app-owned column geometry.
    var installScript: String {
        #"""
        (() => {
            "use strict";
            const profile = {
                width: \#(Int(width)), height: \#(Int(height)), margin: \#(Int(margin)),
                fontSize: \#(Int(fontSize)), lineHeight: \#(Double(lineHeight))
            };
            const contentWidth = profile.width - 2 * profile.margin;
            const contentHeight = profile.height - 2 * profile.margin;
            const namespace = "http://www.w3.org/1999/xhtml";
            const state = { count: 0, error: null, ready: null, column: 0 };
            window.__bpLayout = state;

            function fail(message) {
                throw new Error("EPUB 페이지 구성: " + message);
            }

            function withTimeout(promise, label, milliseconds = 15000) {
                return new Promise((resolve, reject) => {
                    const timer = setTimeout(() => reject(new Error(label + " 로딩 시간이 초과됐어요.")), milliseconds);
                    Promise.resolve(promise).then(value => {
                        clearTimeout(timer);
                        resolve(value);
                    }, error => {
                        clearTimeout(timer);
                        reject(error);
                    });
                });
            }

            function nextFrame() {
                // Keep the measuring WKWebView mounted underneath the loading UI.
                // An unattached/hidden WebView can suspend animation frames entirely.
                return withTimeout(new Promise(resolve => requestAnimationFrame(resolve)), "본문 화면 준비", 5000);
            }

            function isHidden(element) {
                const style = getComputedStyle(element);
                return style.display === "none" || style.visibility === "hidden";
            }

            state.ready = (async () => {
                const root = document.documentElement;
                const body = document.body || document.getElementsByTagNameNS(namespace, "body")[0];
                if (!root || !body) fail("본문 HTML을 찾을 수 없어요.");
                if (document.getElementById("bp-viewport") || document.getElementById("bp-flow")) {
                    fail("본문에 앱이 예약한 HTML 식별자가 있어요.");
                }

                for (const element of [root, body]) {
                    const style = getComputedStyle(element);
                    if (style.writingMode !== "horizontal-tb" || style.direction === "rtl") {
                        fail("현재 고정 페이지 시제품은 가로쓰기·왼쪽에서 오른쪽 읽기만 지원해요.");
                    }
                }

                // A publisher viewport is device dependent. Replace only that metadata;
                // do not remove the publisher's stylesheets, semantic markup, or <br>s.
                for (const meta of Array.from(document.querySelectorAll("meta[name='viewport']"))) meta.remove();
                const viewportMeta = document.createElementNS(namespace, "meta");
                viewportMeta.setAttribute("name", "viewport");
                viewportMeta.setAttribute("content", "width=" + profile.width + ", initial-scale=1, minimum-scale=1, maximum-scale=1, user-scalable=no");
                document.head.appendChild(viewportMeta);

                const viewport = document.createElementNS(namespace, "div");
                viewport.id = "bp-viewport";
                const flow = document.createElementNS(namespace, "div");
                flow.id = "bp-flow";
                while (body.firstChild) flow.appendChild(body.firstChild);
                viewport.appendChild(flow);
                body.appendChild(viewport);

                const style = document.createElementNS(namespace, "style");
                style.textContent = `
                    html, body {
                        width: ${profile.width}px !important; height: ${profile.height}px !important;
                        min-width: 0 !important; min-height: 0 !important;
                        max-width: ${profile.width}px !important; max-height: ${profile.height}px !important;
                        margin: 0 !important; padding: 0 !important; border: 0 !important;
                        display: block !important; overflow: hidden !important;
                        font-family: Georgia, "Times New Roman", serif !important;
                        font-size: ${profile.fontSize}px !important;
                        line-height: ${profile.lineHeight} !important;
                        -webkit-text-size-adjust: 100% !important;
                        text-size-adjust: 100% !important;
                        background: #fff !important;
                    }
                    #bp-viewport {
                        position: relative !important; display: block !important;
                        width: ${profile.width}px !important; height: ${profile.height}px !important;
                        margin: 0 !important; padding: 0 !important; border: 0 !important;
                        overflow: hidden !important; box-sizing: border-box !important;
                    }
                    #bp-flow {
                        position: absolute !important; display: block !important;
                        left: ${profile.margin}px !important; top: ${profile.margin}px !important;
                        width: ${contentWidth}px !important; height: ${contentHeight}px !important;
                        min-width: 0 !important; min-height: 0 !important;
                        max-width: none !important; max-height: none !important;
                        margin: 0 !important; padding: 0 !important; border: 0 !important;
                        box-sizing: border-box !important; overflow: visible !important;
                        column-width: ${contentWidth}px !important; column-count: auto !important;
                        column-gap: ${2 * profile.margin}px !important;
                        column-fill: auto !important; column-rule: none !important;
                        transform: translateX(0); transform-origin: left top !important;
                        font-family: Georgia, "Times New Roman", serif !important;
                        font-size: ${profile.fontSize}px !important;
                        line-height: ${profile.lineHeight} !important;
                    }
                    #bp-flow, #bp-flow * { overflow-wrap: anywhere !important; }
                    #bp-flow img, #bp-flow svg, #bp-flow video, #bp-flow canvas {
                        max-width: ${contentWidth}px !important;
                        max-height: ${contentHeight}px !important;
                        object-fit: contain !important; box-sizing: border-box !important;
                        break-inside: avoid !important;
                    }
                    #bp-flow img { height: auto !important; }
                    #bp-flow table {
                        table-layout: fixed !important; width: 100% !important;
                        max-width: 100% !important; min-width: 0 !important;
                    }
                    #bp-flow th, #bp-flow td { min-width: 0 !important; overflow-wrap: anywhere !important; }
                    #bp-flow pre { white-space: pre-wrap !important; overflow-wrap: anywhere !important; }
                `;
                document.head.appendChild(style);

                // Page breaks in publisher CSS need to become column breaks in this
                // fixed-height horizontal flow. Empty forced final columns are trimmed
                // by measuring actual text and visible media below.
                const elements = Array.from(flow.querySelectorAll("*"));
                for (const element of elements) {
                    const computed = getComputedStyle(element);
                    if (!isHidden(element) && (computed.writingMode !== "horizontal-tb" || computed.direction === "rtl")) {
                        fail("세로쓰기 또는 오른쪽에서 왼쪽으로 쓰는 본문은 아직 지원하지 않아요.");
                    }
                    if (["page", "always", "left", "right", "recto", "verso"].includes(computed.breakBefore)) {
                        element.style.setProperty("break-before", "column", "important");
                    }
                    if (["page", "always", "left", "right", "recto", "verso"].includes(computed.breakAfter)) {
                        element.style.setProperty("break-after", "column", "important");
                    }
                }

                // Each spine resource already begins on a new app page. A forced
                // break on its first visible ancestor chain must not add an empty leaf.
                let firstContainer = flow;
                while (firstContainer) {
                    const first = Array.from(firstContainer.children).find(element =>
                        !["SCRIPT", "STYLE", "LINK", "NOSCRIPT"].includes(element.tagName.toUpperCase()) &&
                        !isHidden(element));
                    if (!first) break;
                    first.style.setProperty("break-before", "auto", "important");
                    firstContainer = first;
                }

                if (document.fonts) {
                    await withTimeout(document.fonts.ready, "폰트");
                    const failedFonts = Array.from(document.fonts).filter(font => font.status === "error");
                    if (failedFonts.length) fail("본문 폰트를 불러오지 못했어요. EPUB의 폰트 파일을 확인해 주세요.");
                }

                await Promise.all(Array.from(flow.querySelectorAll("img")).map(async image => {
                    image.loading = "eager";
                    if (!image.complete) {
                        await withTimeout(new Promise((resolve, reject) => {
                            image.addEventListener("load", resolve, { once: true });
                            image.addEventListener("error", () => reject(new Error("본문 이미지를 불러오지 못했어요: " + (image.getAttribute("src") || "이름 없음"))), { once: true });
                        }), "이미지");
                    }
                    if (!image.naturalWidth || !image.naturalHeight) fail("본문 이미지가 손상됐거나 경로가 잘못됐어요.");
                    if (image.decode) await withTimeout(image.decode(), "이미지 디코딩");
                }));
                await nextFrame();
                await nextFrame();

                function actualContentCount() {
                    const flowBounds = flow.getBoundingClientRect();
                    const untranslatedLeft = flowBounds.left;
                    let lastColumn = -1;
                    function inspectRect(rect) {
                        if (rect.width < 0.1 || rect.height < 0.1) return;
                        const x = rect.left - untranslatedLeft;
                        const y = rect.top - flowBounds.top;
                        const column = Math.max(0, Math.floor((x + 1) / profile.width));
                        const localLeft = x - column * profile.width;
                        // Wide media or unbreakable tables must not silently create
                        // fictitious pages or be clipped while claiming success.
                        if (localLeft < -3 || localLeft + rect.width > contentWidth + 3 ||
                            y < -3 || y + rect.height > contentHeight + 3) {
                            fail("페이지 영역을 벗어나는 본문·이미지·표가 있어요. 이 EPUB의 레이아웃을 확인해 주세요.");
                        }
                        lastColumn = Math.max(lastColumn, column);
                    }

                    const walker = document.createTreeWalker(flow, NodeFilter.SHOW_TEXT);
                    let node;
                    while ((node = walker.nextNode())) {
                        if (!node.nodeValue || !node.nodeValue.trim()) continue;
                        const parent = node.parentElement;
                        if (!parent || ["SCRIPT", "STYLE", "NOSCRIPT"].includes(parent.tagName.toUpperCase()) || isHidden(parent)) continue;
                        const range = document.createRange();
                        range.selectNodeContents(node);
                        for (const rect of Array.from(range.getClientRects())) inspectRect(rect);
                    }
                    for (const element of Array.from(flow.querySelectorAll("img, svg, video, canvas, hr"))) {
                        if (isHidden(element) || element.closest("svg") !== null && element.tagName.toLowerCase() !== "svg") continue;
                        for (const rect of Array.from(element.getClientRects())) inspectRect(rect);
                    }

                    // The scroll-width formula gives the browser's fragmented extent.
                    // Actual occupied fragments remove only trailing blank columns.
                    const browserCount = Math.max(1, Math.ceil((flow.scrollWidth + 2 * profile.margin - 0.5) / profile.width));
                    if (!Number.isFinite(browserCount) || browserCount > 10000) fail("본문의 페이지 수를 안전하게 계산할 수 없어요.");
                    const occupiedCount = Math.max(1, lastColumn + 1);
                    if (occupiedCount > browserCount) fail("본문 위치와 페이지 수 계산이 일치하지 않아요.");
                    return Math.min(browserCount, occupiedCount);
                }

                state.measure = () => {
                    const count = actualContentCount();
                    state.count = count;
                    return count;
                };
                state.show = column => {
                    const count = state.measure();
                    if (!Number.isInteger(column) || column < 0 || column >= count) fail("요청한 페이지가 본문 범위를 벗어났어요.");
                    state.column = column;
                    flow.style.setProperty("transform", "translateX(" + (-column * profile.width) + "px)", "important");
                    return count;
                };
                state.count = state.measure();
                return state.count;
            })().catch(error => {
                state.error = error && error.message ? error.message : String(error);
                return null;
            });
        })();
        """#
    }

    /// Async JavaScript function body for WKWebView.callAsyncJavaScript.
    /// Returns the chapter's actual column count (an integer), not a spine-item count.
    static var measureScript: String {
        #"""
        const layout = window.__bpLayout;
        if (!layout) throw new Error("EPUB 페이지 구성 스크립트가 준비되지 않았어요.");
        await layout.ready;
        if (layout.error) throw new Error(layout.error);
        return layout.measure();
        """#
    }

    /// Call in the same isolated WKContentWorld used for `installScript`.
    /// Returns the actual chapter page count after moving the requested local column.
    func pageScript(column: Int) -> String {
        #"""
        const layout = window.__bpLayout;
        if (!layout) throw new Error("EPUB 페이지 구성 스크립트가 준비되지 않았어요.");
        await layout.ready;
        if (layout.error) throw new Error(layout.error);
        return layout.show(\#(column));
        """#
    }
}
