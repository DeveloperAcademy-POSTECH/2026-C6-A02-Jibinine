// 댓글 알림은 홈 알림함에만 저장한다. FCM/푸시 발송 코드는 사용하지 않는다.
const { createHash } = require("node:crypto");
const { expireAt } = require("./retention");
const validId = (value) => typeof value === "string" && value.length > 0 &&
  value.length <= 1500 && !value.includes("/");
const milliseconds = (value) => value?.toMillis?.() ?? (typeof value === "number" ? value : 0);
const earlier = (left, right) => left?.seconds !== undefined && right?.seconds !== undefined
  ? left.seconds < right.seconds || (left.seconds === right.seconds && left.nanoseconds < right.nanoseconds)
  : milliseconds(left) < milliseconds(right);
const notificationIdForComment = (id) => `discussion-comment-${createHash("sha256").update(id).digest("hex")}`;

function createDiscussionCommentHandler({ db, now = Date.now }) {
  return async function commentCreated(event) {
    const commentId = event.params?.commentId;
    const comment = event.data?.data();
    if (!validId(commentId) || !validId(comment?.discussionId) || !validId(comment?.roomId) ||
        !validId(comment?.authorId) || typeof comment.text !== "string" || !comment.text.trim() ||
        !comment.createdAt) return;
    const { discussionId, roomId, authorId } = comment;
    const discussionRef = db.collection("discussions").doc(discussionId);
    const sourceRef = db.collection("discussionComments").doc(commentId);
    // discussionId 하나로 조회하므로 새 복합 인덱스를 요구하지 않는다.
    const commentsQuery = db.collection("discussionComments").where("discussionId", "==", discussionId);
    const [discussion, comments, author] = await Promise.all([
      discussionRef.get(), commentsQuery.get(), db.collection("users").doc(authorId).get(),
    ]);
    if (!discussion.exists || discussion.get("isDeleting") || discussion.get("roomId") !== roomId ||
        !validId(discussion.get("bookId")) || !author.exists ||
        typeof author.get("nickname") !== "string" || !author.get("nickname").trim()) return;

    const hasEarlierComment = (value, userId) => value.roomId === roomId && value.discussionId === discussionId &&
      value.authorId === userId && value.createdAt && earlier(value.createdAt, comment.createdAt);
    const recipients = new Set([discussion.get("authorId")]);
    for (const previous of comments.docs) {
      const value = previous.data();
      if (hasEarlierComment(value, value.authorId)) recipients.add(value.authorId);
    }
    recipients.delete(authorId); // 내 댓글에는 내 알림을 만들지 않는다.
    const bookId = discussion.get("bookId");
    const book = await db.collection("books").doc(bookId).get();
    const notificationId = notificationIdForComment(commentId);

    for (const userId of recipients) {
      if (!validId(userId)) continue;
      const notificationRef = db.collection("users").doc(userId).collection("notifications").doc(notificationId);
      await db.runTransaction(async (tx) => {
        const [existing, currentDiscussion, currentComment, member, senderMember, profile, room] = await Promise.all([
          tx.get(notificationRef), tx.get(discussionRef), tx.get(sourceRef),
          tx.get(db.collection("participants").doc(`${roomId}_${userId}`)),
          tx.get(db.collection("participants").doc(`${roomId}_${authorId}`)),
          tx.get(db.collection("users").doc(userId)), tx.get(db.collection("rooms").doc(roomId)),
        ]);
        if (existing.exists) return; // 중복 이벤트도 한 건만 저장하며 기존 읽음 상태를 유지한다.
        if (!currentDiscussion.exists || currentDiscussion.get("isDeleting") ||
            currentDiscussion.get("roomId") !== roomId || currentDiscussion.get("bookId") !== bookId ||
            !currentComment.exists || currentComment.get("discussionId") !== discussionId ||
            currentComment.get("roomId") !== roomId || currentComment.get("authorId") !== authorId ||
            member.get("roomId") !== roomId || member.get("userId") !== userId ||
            senderMember.get("roomId") !== roomId || senderMember.get("userId") !== authorId ||
            !profile.exists || !room.exists || room.get("bookId") !== bookId ||
            earlier(comment.createdAt, member.createTime)) return;

        const isOwner = currentDiscussion.get("authorId") === userId;
        if (!isOwner) {
          // 현재 남아 있는 이전 댓글로만 구독을 판단한다. 내 댓글을 전부 지우면 이후 알림은 멈춘다.
          // 트랜잭션에서 다시 조회하므로 저장 도중 댓글 삭제가 겹쳐도 조건을 재검사한다.
          const remaining = await tx.get(commentsQuery);
          if (!remaining.docs.some((document) => hasEarlierComment(document.data(), userId))) return;
        }
        tx.set(notificationRef, {
          id: notificationId, kind: isOwner ? "commentOnOwnDiscussion" : "commentOnParticipatedDiscussion",
          recipientId: userId, authorId, authorName: author.get("nickname"),
          roomId, roomName: room.get("name") ?? "", bookId, bookTitle: book.get("title") ?? "",
          discussionId, commentId, page: currentDiscussion.get("page"), preview: comment.text,
          createdAt: comment.createdAt, isRead: false,
          expireAt: expireAt("notifications", now()), // 30일 뒤 TTL로 자동 삭제
        });
      });
    }
  };
}

function createDeletedDiscussionCommentHandler({ db }) {
  return async function commentDeleted(event) {
    const commentId = event.params?.commentId;
    const comment = event.data?.data();
    if (!validId(commentId) || !validId(comment?.discussionId) || !validId(comment?.roomId) ||
        !validId(comment?.authorId) || !comment.createdAt) return;

    // 방을 나간 사람의 기록은 기존 탈퇴 알림 정리 함수가 지운다.
    // 같은 알림 ID를 직접 조회하므로 collection-group 인덱스나 앱의 타인 알림 접근 권한이 필요 없다.
    const members = await db.collection("participants").where("roomId", "==", comment.roomId).get();
    const recipients = [...new Set(members.docs.map((member) => member.get("userId")))].filter(validId);
    for (let start = 0; start < recipients.length; start += 10) {
      await Promise.all(recipients.slice(start, start + 10).map(async (userId) => {
        const reference = db.collection("users").doc(userId).collection("notifications")
          .doc(notificationIdForComment(commentId));
        await db.runTransaction(async (tx) => {
          const notification = await tx.get(reference);
          const createdAt = notification.get("createdAt");
          if (!notification.exists || notification.get("commentId") !== commentId ||
              notification.get("discussionId") !== comment.discussionId ||
              notification.get("roomId") !== comment.roomId ||
              notification.get("authorId") !== comment.authorId ||
              notification.get("recipientId") !== userId ||
              !["commentOnOwnDiscussion", "commentOnParticipatedDiscussion"].includes(notification.get("kind")) ||
              !createdAt || earlier(createdAt, comment.createdAt) || earlier(comment.createdAt, createdAt)) return;
          // 늦게 도착한 삭제 이벤트가 같은 ID로 새로 만들어진 댓글의 알림을 지우지 않게 시각도 확인한다.
          tx.delete(reference);
        });
      }));
    }
  };
}

module.exports = { createDiscussionCommentHandler, createDeletedDiscussionCommentHandler };
