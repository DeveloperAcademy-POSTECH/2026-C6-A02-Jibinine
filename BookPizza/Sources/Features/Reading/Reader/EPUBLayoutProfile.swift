import CoreGraphics
import Foundation

/// 페이지 크기·서체·분할 CSS를 변경하면 저장된 필기와 구분하도록 identifier도 변경한다.
/// 줄높이의 OS별 소수점 처리만 보정할 때는 기존 메모 연결을 유지하고 스크립트 해시로 쪽수 캐시를 갱신한다.
struct EPUBLayoutProfile {
    static let shared = Self()

    // 모든 기기에서 같은 위치에 필기가 붙도록 기준 페이지 크기를 고정한다.
    // 세로·가로 전환 시 이 크기를 바꾸지 않고, 표시 배율과 한 화면의 쪽수만 바꾼다.
    let width: CGFloat = 600
    let height: CGFloat = 800
    let margin: CGFloat = 48
    let fontSize: CGFloat = 18
    let lineHeight: CGFloat = 1.65

    var pageSize: CGSize { CGSize(width: width, height: height) }
    var identifier: String { "bookpizza-epub-ltr-600x800-georgia18-v1" }

    /// 본문을 고정 크기의 CSS 단(column)으로 나누는 준비 코드를 WebKit에 주입한다.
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
            // OS가 계산한 line-height를 다시 반올림하지 않고, 공통 설정에서 직접 정수 px를 만든다.
            function fixedLineHeight(fontSize) {
                const size = parseFloat(fontSize);
                return Number.isFinite(size) && size >= 0 ? Math.round(size * profile.lineHeight) : null;
            }
            const bodyLineHeight = fixedLineHeight(profile.fontSize);
            const namespace = "http://www.w3.org/1999/xhtml";
            const knownCount = window.__bpKnownPageCount;
            const hasKnownCount = Number.isInteger(knownCount) && knownCount > 0 && knownCount <= 5000;
            const state = {
                count: hasKnownCount ? knownCount : 0, error: null, ready: null, column: 0,
                timings: { stylesMs: 0, fontsMs: 0, imagesMs: 0, framesMs: 0, scanMs: 0, scanCalls: 0,
                           reusedCount: hasKnownCount ? 1 : 0, visibleImagesMs: 0, decodedImages: 0 }
            };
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
                // 측정용 WebView는 로딩 화면 아래에 붙여 둔다.
                // 화면에서 떼거나 숨기면 애니메이션 프레임이 멈춰 측정도 끝나지 않을 수 있다.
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

                // atDocumentEnd는 HTML 파싱 완료 시점이다. 출판사 CSS가 준비되기 전에
                // 임시 글자 크기(예: 16px)로 줄높이를 고정하지 않도록 리소스 로드를 기다린다.
                if (document.readyState !== "complete") {
                    await withTimeout(new Promise(resolve => {
                        window.addEventListener("load", resolve, { once: true });
                    }), "본문 스타일");
                }

                for (const element of [root, body]) {
                    const style = getComputedStyle(element);
                    if (style.writingMode !== "horizontal-tb" || style.direction === "rtl") {
                        fail("지원하지 않는 본문 방향이에요.");
                    }
                }

                // 기기마다 달라지는 viewport 설정만 교체한다.
                // 출판사의 스타일시트와 본문 구조, 줄바꿈 태그는 지우지 않는다.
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
                        line-height: ${bodyLineHeight}px !important;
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
                        line-height: ${bodyLineHeight}px !important;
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

                function normalizeStyles() {
                    // 출판사의 페이지 나눔 설정을 앱의 가로 단 나눔으로 바꾼다.
                    // 마지막에 생긴 빈 단은 아래에서 실제 글자·이미지 위치를 측정해 제외한다.
                    const stylesStarted = performance.now();
                    const elements = Array.from(flow.querySelectorAll("*"));
                    const breakValues = ["page", "always", "left", "right", "recto", "verso"];
                    const styleChanges = [{ element: flow, before: false, after: false,
                        lineHeight: bodyLineHeight }];
                    for (const element of elements) {
                        const computed = getComputedStyle(element);
                        const hidden = computed.display === "none" || computed.visibility === "hidden";
                        if (!hidden && (computed.writingMode !== "horizontal-tb" || computed.direction === "rtl")) {
                            fail("세로쓰기 또는 오른쪽에서 왼쪽으로 쓰는 본문은 아직 지원하지 않아요.");
                        }
                        // getComputedStyle은 live 객체이므로 바꿀 값만 먼저 복사한다.
                        styleChanges.push({ element,
                            before: breakValues.includes(computed.breakBefore),
                            after: breakValues.includes(computed.breakAfter),
                            lineHeight: parseFloat(computed.lineHeight) === 0 ? 0 : fixedLineHeight(computed.fontSize) });
                    }
                    // 읽기와 쓰기를 분리해 요소마다 스타일 재계산을 반복하지 않는다.
                    for (const change of styleChanges) {
                        if (change.before) change.element.style.setProperty("break-before", "column", "important");
                        if (change.after) change.element.style.setProperty("break-after", "column", "important");
                        // normal이나 책 자체의 줄높이 설정도 공통 비율로 확정한다. 폰트·글자 크기는 바꾸지 않는다.
                        // 제목은 자신의 글자 크기로 계산하며, 명시적인 0 높이는 유지한다.
                        if (Number.isFinite(change.lineHeight) && change.lineHeight >= 0) {
                            change.element.style.setProperty("line-height", change.lineHeight + "px", "important");
                        }
                    }

                    // 본문 HTML 파일마다 이미 새 쪽에서 시작하므로,
                    // 첫 요소의 강제 나눔 때문에 맨 앞에 빈 쪽이 하나 더 생기지 않게 한다.
                    let firstContainer = flow;
                    while (firstContainer) {
                        const first = Array.from(firstContainer.children).find(element =>
                            !["SCRIPT", "STYLE", "LINK", "NOSCRIPT"].includes(element.tagName.toUpperCase()) &&
                            !isHidden(element));
                        if (!first) break;
                        first.style.setProperty("break-before", "auto", "important");
                        firstContainer = first;
                    }
                    state.timings.stylesMs = performance.now() - stylesStarted;
                }

                // 서로 독립적인 폰트 준비와 이미지 준비를 동시에 기다린다.
                const prepareFonts = async () => {
                    const fontsStarted = performance.now();
                    if (document.fonts) {
                        await withTimeout(document.fonts.ready, "폰트");
                        const failedFonts = Array.from(document.fonts).filter(font => font.status === "error");
                        if (failedFonts.length) fail("본문 폰트를 불러오지 못했어요. EPUB의 폰트 파일을 확인해 주세요.");
                    }
                    state.timings.fontsMs = performance.now() - fontsStarted;
                };

                const prepareImages = async () => {
                    const imagesStarted = performance.now();
                    await Promise.all(Array.from(flow.querySelectorAll("img")).map(async image => {
                        image.loading = "eager";
                        if (!image.complete) {
                            await withTimeout(new Promise((resolve, reject) => {
                                image.addEventListener("load", resolve, { once: true });
                                image.addEventListener("error", () => reject(new Error("본문 이미지를 불러오지 못했어요: " + (image.getAttribute("src") || "이름 없음"))), { once: true });
                            }), "이미지");
                        }
                        if (!image.naturalWidth || !image.naturalHeight) fail("본문 이미지가 손상됐거나 경로가 잘못됐어요.");
                        // 쪽수 계산에는 원본 크기만 필요하다. 화면 밖 이미지의 픽셀 디코딩은 강제하지 않는다.
                    }));
                    state.timings.imagesMs = performance.now() - imagesStarted;
                };
                await Promise.all([prepareFonts(), prepareImages()]);
                let framesStarted = performance.now();
                // viewport와 폰트가 반영된 스타일에서 값을 읽고, 변경 후 한 프레임 더 기다린다.
                await nextFrame();
                const firstFrameMs = performance.now() - framesStarted;
                normalizeStyles();
                framesStarted = performance.now();
                await nextFrame();
                state.timings.framesMs = firstFrameMs + performance.now() - framesStarted;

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
                        // 너무 넓은 이미지나 나눌 수 없는 표가 영역을 넘으면 실패로 처리한다.
                        // 내용이 잘렸는데도 페이지 구성이 성공한 것처럼 표시하지 않는다.
                        if (localLeft < -3 || localLeft + rect.width > contentWidth + 3 ||
                            y < -3 || y + rect.height > contentHeight + 3) {
                            fail("페이지 영역을 벗어나는 본문·이미지·표가 있어요. 이 EPUB의 레이아웃을 확인해 주세요.");
                        }
                        lastColumn = Math.max(lastColumn, column);
                    }

                    const walker = document.createTreeWalker(flow, NodeFilter.SHOW_TEXT);
                    const range = document.createRange();
                    let node;
                    while ((node = walker.nextNode())) {
                        if (!node.nodeValue || !node.nodeValue.trim()) continue;
                        const parent = node.parentElement;
                        if (!parent || ["SCRIPT", "STYLE", "NOSCRIPT"].includes(parent.tagName.toUpperCase()) || isHidden(parent)) continue;
                        range.selectNodeContents(node);
                        for (const rect of Array.from(range.getClientRects())) inspectRect(rect);
                    }
                    for (const element of Array.from(flow.querySelectorAll("img, svg, video, canvas, hr"))) {
                        if (isHidden(element) || element.closest("svg") !== null && element.tagName.toLowerCase() !== "svg") continue;
                        for (const rect of Array.from(element.getClientRects())) inspectRect(rect);
                    }

                    // 스크롤 폭으로 전체 단 수를 구한 뒤, 실제 내용이 있는 마지막 단을 확인한다.
                    // 중간의 빈 쪽은 유지하고 끝에 붙은 빈 단만 제외한다.
                    const browserCount = Math.max(1, Math.ceil((flow.scrollWidth + 2 * profile.margin - 0.5) / profile.width));
                    if (!Number.isFinite(browserCount) || browserCount > 10000) fail("본문의 페이지 수를 안전하게 계산할 수 없어요.");
                    const occupiedCount = Math.max(1, lastColumn + 1);
                    if (occupiedCount > browserCount) fail("본문 위치와 페이지 수 계산이 일치하지 않아요.");
                    return Math.min(browserCount, occupiedCount);
                }

                state.measure = () => {
                    // 최초 측정은 한 번만 검사하고, 실제 표시는 문서에서 검증한 쪽수를 쓴다.
                    // 어느 경로든 폰트·이미지·배치 준비를 마친 뒤에만 호출한다.
                    if (state.count > 0) return state.count;
                    const started = performance.now();
                    try {
                        state.count = actualContentCount();
                        return state.count;
                    } finally {
                        state.timings.scanCalls += 1;
                        state.timings.scanMs += performance.now() - started;
                    }
                };
                state.show = column => {
                    const count = state.measure();
                    if (!Number.isInteger(column) || column < 0 || column >= count) fail("요청한 페이지가 본문 범위를 벗어났어요.");
                    state.column = column;
                    flow.style.setProperty("transform", "translateX(" + (-column * profile.width) + "px)", "important");
                    return count;
                };
                state.decodeVisibleImages = async () => {
                    const started = performance.now();
                    const bounds = viewport.getBoundingClientRect();
                    const visible = Array.from(flow.querySelectorAll("img")).filter(image => {
                        if (isHidden(image)) return false;
                        return Array.from(image.getClientRects()).some(rect =>
                            Math.min(rect.right, bounds.right) - Math.max(rect.left, bounds.left) > 0.5 &&
                            Math.min(rect.bottom, bounds.bottom) - Math.max(rect.top, bounds.top) > 0.5);
                    });
                    await Promise.all(visible.map(async image => {
                        if (image.decode) await withTimeout(image.decode(), "이미지 디코딩");
                    }));
                    state.timings.decodedImages = visible.length;
                    state.timings.visibleImagesMs = performance.now() - started;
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

    #if DEBUG
    /// OS 간 배치 차이를 비교하기 위한 수치만 수집한다. 책 본문은 로그에 포함하지 않는다.
    static let layoutMetricsScript = #"""
    const flow = document.getElementById("bp-flow");
    const sample = flow && (flow.querySelector("p") || flow);
    const sampleStyle = sample && getComputedStyle(sample);
    const metrics = flow && sampleStyle ? {
        policy: "settled-font-size-integer-line-height-v3",
        viewportWidth: window.innerWidth, viewportHeight: window.innerHeight,
        flowWidth: flow.clientWidth, flowHeight: flow.clientHeight,
        fontFamily: sampleStyle.fontFamily, fontSize: sampleStyle.fontSize,
        lineHeight: sampleStyle.lineHeight, fontWeight: sampleStyle.fontWeight,
        marginTop: sampleStyle.marginTop, marginBottom: sampleStyle.marginBottom,
        letterSpacing: sampleStyle.letterSpacing, wordSpacing: sampleStyle.wordSpacing
    } : null;
    """#
    #endif

    /// 폰트·이미지 배치가 끝난 뒤 현재 HTML이 총 몇 쪽인지 반환한다.
    static var measureScript: String {
        #"""
        const layout = window.__bpLayout;
        if (!layout) throw new Error("EPUB 페이지 구성 스크립트가 준비되지 않았어요.");
        await layout.ready;
        if (layout.error) throw new Error(layout.error);
        return layout.measure();
        """#
    }

    /// HTML 전체를 다시 나누지 않고, 이미 계산된 column 위치로 본문을 옮겨 해당 쪽만 보여 준다.
    func pageScript(column: Int) -> String {
        #"""
        const layout = window.__bpLayout;
        if (!layout) throw new Error("EPUB 페이지 구성 스크립트가 준비되지 않았어요.");
        await layout.ready;
        if (layout.error) throw new Error(layout.error);
        const count = layout.show(\#(column));
        await layout.decodeVisibleImages();
        return count;
        """#
    }
}
