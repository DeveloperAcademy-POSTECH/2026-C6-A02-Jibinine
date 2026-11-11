import Foundation

nonisolated enum ReadingParagraphMemoScript {
    /// 시각적 본문과 단 나눔은 유지하고 문단 다음에 접근성 버튼만 삽입한다.
    /// memos에는 본문이나 작성자 정보가 아닌 id와 비율 좌표만 전달한다.
    static let update = #"""
    const flow = document.getElementById("bp-flow");
    const viewport = document.getElementById("bp-viewport");
    if (!flow || !viewport) return [];
    const bounds = viewport.getBoundingClientRect();
    if (bounds.width <= 0 || bounds.height <= 0) return [];
    let state = window.__bpParagraphMemos;
    const column = window.__bpLayout.column;
    if (!state || state.column !== column) {
        if (state) for (const paragraph of state.paragraphs) paragraph.button?.remove();
        const selector = "p, h1, h2, h3, h4, h5, h6, li, blockquote";
        const blocks = Array.from(flow.querySelectorAll(selector));
        const paragraphs = [];
        for (let index = 0; index < blocks.length; index++) {
            const element = blocks[index];
            // 중첩 블록은 가장 안쪽 문단에 한 번만 연결한다.
            if (element.querySelector(selector) || element.closest('[aria-hidden="true"]') || !element.textContent.trim()) continue;
            const style = getComputedStyle(element);
            if (style.display === "none" || style.visibility === "hidden") continue;
            const fragments = Array.from(element.getClientRects()).map(rect => ({
                left: Math.max(rect.left, bounds.left), top: Math.max(rect.top, bounds.top),
                right: Math.min(rect.right, bounds.right), bottom: Math.min(rect.bottom, bounds.bottom)
            })).filter(rect => rect.right > rect.left && rect.bottom > rect.top);
            if (!fragments.length) continue;
            paragraphs.push({ id: "bp-memos-" + index, element, fragments, fallback: false });
        }
        if (!paragraphs.length) paragraphs.push({
            id: "bp-memos-page", element: flow, fallback: true,
            fragments: [{left: bounds.left, top: bounds.top, right: bounds.right, bottom: bounds.bottom}]
        });
        state = { column, paragraphs };
        window.__bpParagraphMemos = state;
    }
    const assigned = state.paragraphs.map(() => []);
    for (const memo of memos) {
        if (typeof memo.id !== "string" || !Number.isFinite(memo.x) || !Number.isFinite(memo.y)) continue;
        const x = bounds.left + memo.x * bounds.width, y = bounds.top + memo.y * bounds.height;
        let nearest = 0, bestDistance = Infinity;
        state.paragraphs.forEach((paragraph, index) => {
            const distance = Math.min(...paragraph.fragments.map(rect => {
                const dx = Math.max(rect.left - x, 0, x - rect.right);
                const dy = Math.max(rect.top - y, 0, y - rect.bottom);
                return dx * dx + dy * dy;
            }));
            if (distance < bestDistance) { bestDistance = distance; nearest = index; }
        });
        assigned[nearest].push(memo.id);
    }
    const result = [];
    state.paragraphs.forEach((paragraph, index) => {
        const ids = assigned[index];
        if (!ids.length) { paragraph.button?.remove(); paragraph.button = null; return; }
        let button = paragraph.button;
        if (!button) {
            button = document.createElement("button");
            button.type = "button";
            button.setAttribute("data-bp-memo-summary", "true");
            // 빈 투명 버튼은 문서 흐름을 차지하지 않으며 본문 줄바꿈에도 영향을 주지 않는다.
            button.style.cssText = "all:initial!important;position:absolute!important;display:block!important;" +
                "width:2px!important;height:2px!important;padding:0!important;margin:0!important;" +
                "border:0!important;background:transparent!important;color:transparent!important;" +
                "outline:0!important;box-shadow:none!important;overflow:hidden!important;";
            button.addEventListener("click", event => {
                event.preventDefault();
                window.webkit.messageHandlers.readingParagraphMemos.postMessage({ id: paragraph.id });
            });
            if (paragraph.fallback) flow.appendChild(button);
            else paragraph.element.after(button);
            paragraph.button = button;
        }
        const template = paragraph.fallback ? memoLabels.page : memoLabels.paragraph;
        const label = template.replace(memoLabels.countToken, String(ids.length));
        button.setAttribute("aria-label", label);
        const last = paragraph.fragments[paragraph.fragments.length - 1];
        const origin = (button.offsetParent || document.documentElement).getBoundingClientRect();
        button.style.setProperty("left", (last.left - origin.left) + "px", "important");
        button.style.setProperty("top", (Math.min(last.bottom, bounds.bottom - 2) - origin.top) + "px", "important");
        result.push({ id: paragraph.id, memoIDs: ids, label });
    });
    return result;
    """#

    /// 목록을 연 문단 다음에 있는 실제 본문으로 이동한다. 안내 버튼이 삭제돼도 문단 위치는 유지한다.
    static let focusNextParagraph = #"""
    const state = window.__bpParagraphMemos;
    const viewport = document.getElementById("bp-viewport");
    if (!state || !viewport || state.column !== window.__bpLayout.column) return null;
    const index = state.paragraphs.findIndex(paragraph => paragraph.id === groupID);
    if (index < 0) return null;
    const bounds = viewport.getBoundingClientRect();
    for (const paragraph of state.paragraphs.slice(index + 1)) {
        const element = paragraph.element;
        if (paragraph.fallback || !element.isConnected || element.closest('[aria-hidden="true"]')) continue;
        const style = getComputedStyle(element);
        if (style.display === "none" || style.visibility === "hidden") continue;
        const rects = Array.from(element.getClientRects()).map(rect => ({
            x: Math.max(rect.left, bounds.left), y: Math.max(rect.top, bounds.top),
            width: Math.min(rect.right, bounds.right) - Math.max(rect.left, bounds.left),
            height: Math.min(rect.bottom, bounds.bottom) - Math.max(rect.top, bounds.top)
        })).filter(rect => rect.width > 1 && rect.height > 1);
        if (!rects.length) continue;
        // 책의 스크롤이나 단 위치는 바꾸지 않고 다음 문단에만 초점을 둔다.
        if (!element.hasAttribute("tabindex")) element.setAttribute("tabindex", "-1");
        if (document.activeElement !== element) element.focus({ preventScroll: true });
        return { kind: "paragraph", text: element.textContent.trim(), rects };
    }
    return { kind: "pageEnd" };
    """#
}
