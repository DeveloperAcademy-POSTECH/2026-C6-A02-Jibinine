// BookPizza 서버 함수 (Cloud Functions for Firebase, 2nd gen)
// 배포: 프로젝트 루트에서 `firebase deploy --only functions`
// 로그: `firebase functions:log` 또는 Firebase 콘솔 → Functions → 로그

const {
  onDocumentCreated, onDocumentDeleted, onDocumentUpdated, onDocumentWritten,
} = require("firebase-functions/v2/firestore");
const logger = require("firebase-functions/logger");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");
const { getStorage } = require("firebase-admin/storage");
const { createMemberDepartureHandlers } = require("./memberDepartureCleanup");
const { createReportRetentionHandler } = require("./retention");
const { createReviewDenormalizationHandlers } = require("./reviewDenormalization");

initializeApp();

// 대화·댓글·방 입장 알림 함수를 같은 Firebase 코드베이스에서 제공한다.
Object.assign(exports, require("./discussionNotifications"));

const departure = createMemberDepartureHandlers({
  db: getFirestore(), deleteField: () => FieldValue.delete(),
});

/**
 * 방 나가기·회원 탈퇴 후 남는 기록 정리 (투표 · 다른 멤버 알림함의 내 알림 · 발송 이력 · 방장)
 * 자세한 내용은 memberDepartureCleanup.js
 */
exports.cleanUpDepartedMember = onDocumentDeleted(
  { document: "participants/{participantId}", region: "asia-northeast3", retry: false },
  departure.participantDeleted
);

/** 회원 탈퇴(users 문서 삭제) 후 내 알림함 · 푸시 기기 정보 · 발송 이력 정리 */
exports.cleanUpDeletedUser = onDocumentDeleted(
  { document: "users/{userId}", region: "asia-northeast3", retry: false },
  departure.userDeleted
);

/** 신고 접수 시 보관 기한(접수 후 30일) 기록 → TTL로 자동 삭제 */
exports.setReportRetention = onDocumentCreated(
  { document: "reports/{reportId}", region: "asia-northeast3", retry: true },
  createReportRetentionHandler({ db: getFirestore() })
);

const reviewData = createReviewDenormalizationHandlers({ db: getFirestore() });

/** 닉네임 변경 시 내 리뷰의 작성자 닉네임(authorNickname) 갱신 → 책 상세에서 작성자 조회 생략 */
exports.syncReviewAuthorNickname = onDocumentUpdated(
  { document: "users/{userId}", region: "asia-northeast3", retry: true },
  reviewData.userUpdated
);

/** 리뷰 작성·수정·삭제 시 책의 별점 합계·리뷰 수(ratingSum, reviewCount) 다시 계산 → 상세에서 별점 바로 표시 */
exports.updateBookRating = onDocumentWritten(
  { document: "reviews/{reviewId}", region: "asia-northeast3", retry: true },
  reviewData.reviewWritten
);

/**
 * 빈 방 정리
 *
 * 참여 정보(participants)가 지워질 때마다 실행된다. (방 나가기, 회원 탈퇴)
 * 그 방에 남은 참여자가 없으면 방과 초대코드, 남아 있는 메모·대화·댓글·발송 이력·첨부 파일을 모두 지운다.
 *
 * - 앱의 leaveRoom이 나가는 사람의 콘텐츠를 먼저 지우기 때문에, 보통은 방·초대코드만 남아 있다.
 *   그래도 예전 데이터나 중간에 실패한 경우를 위해 남은 콘텐츠까지 한 번 더 지운다.
 * - 서버(관리자 권한)에서 실행되므로 보안 규칙의 영향을 받지 않는다. (rooms delete: false여도 삭제 가능)
 * - region은 Firestore 데이터베이스 위치(asia-northeast3, 서울)와 같아야 한다.
 */
exports.cleanUpEmptyRoom = onDocumentDeleted(
  { document: "participants/{participantId}", region: "asia-northeast3" },
  async (event) => {
    const participant = event.data?.data();
    const roomId = participant?.roomId;
    if (!roomId) return;

    const db = getFirestore();

    // 1. 아직 참여자가 남아 있으면 아무것도 하지 않는다
    const remaining = await db
      .collection("participants")
      .where("roomId", "==", roomId)
      .limit(1)
      .get();
    if (!remaining.empty) return;

    logger.info(`빈 방 정리 시작: ${roomId}`);

    // 2. 남아 있는 콘텐츠 (댓글 → 대화 → 메모 순서)
    await deleteQuery(db.collection("discussionComments").where("roomId", "==", roomId));
    await deleteQuery(db.collection("discussions").where("roomId", "==", roomId));
    await deleteQuery(db.collection("annotations").where("roomId", "==", roomId));

    // 알림 발송 이력도 이 방 것은 남기지 않는다 (신고는 접수 후 30일 보관 뒤 TTL로 삭제)
    await deleteQuery(db.collection("pushDeliveries").where("roomId", "==", roomId));

    // 3. 이 방의 사진·음성 파일 (annotation-media/{roomId}/...)
    await getStorage().bucket().deleteFiles({ prefix: `annotation-media/${roomId}/` });

    // 4. 방과 초대코드 예약을 한 번에 삭제
    const roomRef = db.collection("rooms").doc(roomId);
    const room = await roomRef.get();
    if (room.exists) {
      const batch = db.batch();
      const code = room.get("code");
      if (code) {
        const codeRef = db.collection("roomCodes").doc(code);
        const codeDoc = await codeRef.get();
        // 혹시 다른 방의 예약이면 지우지 않는다
        if (codeDoc.exists && codeDoc.get("roomId") === roomId) batch.delete(codeRef);
      }
      batch.delete(roomRef);
      await batch.commit();
    }

    logger.info(`빈 방 정리 완료: ${roomId}`);
  }
);

/** 검색 결과 문서를 모두 삭제 (BulkWriter가 500개 제한·재시도를 알아서 처리) */
async function deleteQuery(query) {
  const snapshot = await query.get();
  if (snapshot.empty) return;
  const writer = getFirestore().bulkWriter();
  snapshot.docs.forEach((doc) => writer.delete(doc.ref));
  await writer.close();
}
