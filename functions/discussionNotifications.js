const { onRequest } = require("firebase-functions/v2/https");
const { onDocumentCreated, onDocumentDeleted } = require("firebase-functions/v2/firestore");
const { getAuth } = require("firebase-admin/auth");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");
const { getMessaging } = require("firebase-admin/messaging");
const logger = require("firebase-functions/logger");
const { createPushHandlers } = require("./discussionPushHandlers");
const { createDiscussionCommentHandler, createDeletedDiscussionCommentHandler } = require("./discussionCommentNotifications");
const { createRoomJoinHandler } = require("./roomJoinNotifications");

const handlers = createPushHandlers({
  db: getFirestore(), auth: getAuth(), messaging: getMessaging(),
  serverTimestamp: () => FieldValue.serverTimestamp(),
});

exports.updatePushDevice = onRequest(
  { region: "asia-northeast3", invoker: "public" },
  async (req, res) => {
    try {
      await handlers.updatePushDevice(req, res);
    } catch {
      // ID 토큰·기기 수신 주소가 로그에 남지 않도록 원본 요청/에러를 출력하지 않는다.
      logger.error("푸시 기기 등록/해제 실패");
      res.status(500).json({ error: "internal" });
    }
  }
);

// 수정·댓글·투표에는 실행되지 않고, 새 대화 문서가 만들어질 때만 실행된다.
exports.notifyDiscussionCreated = onDocumentCreated(
  { document: "discussions/{discussionId}", region: "asia-northeast3", retry: false },
  handlers.discussionCreated
);

exports.removeDeletedDiscussionNotifications = onDocumentDeleted(
  { document: "discussions/{discussionId}", region: "asia-northeast3", retry: false },
  handlers.discussionDeleted
);

exports.removeDepartedRoomNotifications = onDocumentDeleted(
  { document: "participants/{participantId}", region: "asia-northeast3", retry: false },
  handlers.participantDeleted
);

// 댓글에는 푸시를 보내지 않고 기존 홈 알림함에만 기록한다.
exports.notifyDiscussionCommentCreated = onDocumentCreated(
  { document: "discussionComments/{commentId}", region: "asia-northeast3", retry: false },
  createDiscussionCommentHandler({ db: getFirestore() })
);

exports.removeDeletedCommentNotifications = onDocumentDeleted(
  { document: "discussionComments/{commentId}", region: "asia-northeast3", retry: false },
  createDeletedDiscussionCommentHandler({ db: getFirestore() })
);

// 같은 참여자 문서를 지웠다가 재입장한 경우도 새로운 입장 이벤트로 처리한다.
exports.notifyRoomJoined = onDocumentCreated(
  { document: "participants/{participantId}", region: "asia-northeast3", retry: true },
  createRoomJoinHandler({
    db: getFirestore(), messaging: getMessaging(), serverTimestamp: () => FieldValue.serverTimestamp(),
  })
);
