// 보관 기간 정책. 각 문서의 expireAt이 지나면 Firestore TTL 정책이 자동으로 삭제한다.
// (Google Cloud 콘솔 → Firestore → TTL: 아래 컬렉션 그룹마다 expireAt 필드로 정책 생성)
// 기간을 바꾸면 개인정보 처리방침(PolicyDocument+Privacy.swift)의 보유 기간도 함께 수정할 것
const DAY_MS = 24 * 60 * 60 * 1000;

const RETENTION_MS = {
  /** users/{uid}/notifications: 앱 안 알림함 */
  notifications: 30 * DAY_MS,
  /** reports: 신고 처리·부정 이용 방지. 방 나가기·탈퇴와 상관없이 접수 후 30일 */
  reports: 30 * DAY_MS,
  /** pushDeliveries: 중복 발송 방지용 발송 이력. 이벤트 재시도(최대 7일)보다 길면 충분하다 */
  pushDeliveries: 30 * DAY_MS,
};

/** 기준 시각(밀리초)부터 보관 기간이 지난 시각 */
const expireAt = (kind, fromMs) => new Date(fromMs + RETENTION_MS[kind]);

const milliseconds = (value) => value?.toMillis?.() ?? (typeof value === "number" ? value : NaN);

/**
 * 신고 접수 시 보관 기한(expireAt)을 붙인다.
 * 신고는 앱이 보안 규칙에 정해진 필드만 쓸 수 있어서, 규칙을 바꾸지 않고 서버가 대신 기록한다.
 * 기준 시각은 기기 시각(createdAt)이 아니라 서버의 문서 생성 시각이다.
 */
function createReportRetentionHandler({ db, now = Date.now }) {
  return async function reportCreated(event) {
    const reportId = event.params?.reportId;
    if (typeof reportId !== "string" || !reportId || reportId.includes("/")) return;
    const created = milliseconds(event.data?.createTime);
    const ref = db.collection("reports").doc(reportId);
    await db.runTransaction(async (tx) => {
      const current = await tx.get(ref);
      // 그 사이 지워졌거나 이미 기한이 있으면 그대로 둔다.
      if (!current.exists || current.get("expireAt")) return;
      tx.update(ref, { expireAt: expireAt("reports", Number.isFinite(created) ? created : now()) });
    });
  };
}

module.exports = { RETENTION_MS, expireAt, createReportRetentionHandler };
