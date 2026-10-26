// 댓글 알림은 홈 알림함에만 저장한다. FCM/푸시 발송 코드는 사용하지 않는다.
const { createHash } = require("node:crypto");
const validId = (value) => typeof value === "string" && value.length > 0 &&
  value.length <= 1500 && !value.includes("/");
const milliseconds = (value) => value?.toMillis?.() ?? (typeof value === "number" ? value : 0);
const earlier = (left, right) => left?.seconds !== undefined && right?.seconds !== undefined
  ? left.seconds < right.seconds || (left.seconds === right.seconds && left.nanoseconds < right.nanoseconds)
  : milliseconds(left) < milliseconds(right);

function createDiscussionCommentHandler({ db }) {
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
    const notificationId = `discussion-comment-${createHash("sha256").update(commentId).digest("hex")}`;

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
        });
      });
    }
  };
}

module.exports = { createDiscussionCommentHandler };
