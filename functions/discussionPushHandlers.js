// Firebase 연결과 분리한 알림 로직. node --test로 실제 발송 없이 검증한다.
const { createHash, randomUUID } = require("node:crypto");

const hash = (value) => createHash("sha256").update(value).digest("hex");
const validId = (value) => typeof value === "string" && value.length > 0 &&
  value.length <= 1500 && !value.includes("/");
const validFID = (value) => typeof value === "string" && /^[\w-]{22}$/.test(value);
const inboxId = (discussionId) => `discussion-created-${hash(discussionId)}`;
const milliseconds = (value) => value?.toMillis?.() ?? (typeof value === "number" ? value : 0);

function createPushHandlers({ db, auth, messaging, serverTimestamp, now = Date.now }) {
  // 앱은 Firestore에 직접 기기 정보를 쓰지 않는다. 인증된 계정의 기기만 서버가 등록/해제한다.
  async function updatePushDevice(req, res) {
    res.set("Cache-Control", "no-store");
    if (req.method !== "POST") return res.status(405).json({ error: "method-not-allowed" });
    const bearer = req.get("Authorization")?.match(/^Bearer (\S+)$/);
    if (!bearer) return res.status(401).json({ error: "unauthenticated" });
    let uid;
    try {
      ({ uid } = await auth.verifyIdToken(bearer[1], true));
    } catch {
      return res.status(401).json({ error: "unauthenticated" });
    }
    const { operation, installationId } = req.body ?? {};
    if (!validFID(installationId) || !["register", "unregister"].includes(operation)) {
      return res.status(400).json({ error: "invalid-request" });
    }
    const device = db.collection("pushDevices").doc(hash(installationId));
    const user = db.collection("users").doc(uid);
    const registered = await db.runTransaction(async (tx) => {
      const existing = await tx.get(device);
      if (operation === "unregister") {
        // 예전 계정의 늦은 해제 요청이 새 계정의 등록을 지우지 않도록 소유자를 확인한다.
        if (existing.get("userId") === uid) tx.delete(device);
        return false;
      }
      const profile = await tx.get(user);
      if (!profile.exists || profile.get("isNotificationEnabled") !== true) {
        if (existing.get("userId") === uid) tx.delete(device);
        return false;
      }
      tx.set(device, { userId: uid, installationId, updatedAt: serverTimestamp() });
      return true;
    });
    return res.status(200).json({ registered });
  }

  async function discussionCreated(event) {
    const discussion = event.data?.data();
    const discussionId = event.params?.discussionId;
    if (!discussion || !validId(discussionId) || !validId(discussion.roomId) ||
        !validId(discussion.authorId) || !validId(discussion.bookId) ||
        typeof discussion.title !== "string" || !discussion.title.trim() || discussion.isDeleting) return;
    const { roomId, authorId, bookId } = discussion;
    const [room, author, members, book] = await Promise.all([
      db.collection("rooms").doc(roomId).get(),
      db.collection("users").doc(authorId).get(),
      db.collection("participants").where("roomId", "==", roomId).get(),
      db.collection("books").doc(bookId).get(),
    ]);
    if (!room.exists || room.get("bookId") !== bookId || !author.exists ||
        typeof author.get("nickname") !== "string" || !author.get("nickname").trim() ||
        !members.docs.some((doc) => doc.get("userId") === authorId)) return;

    const recipients = [...new Set(members.docs.map((doc) => doc.get("userId")))]
      .filter((uid) => validId(uid) && uid !== authorId);
    // 방 인원이 늘어도 한꺼번에 무제한 요청하지 않는다.
    for (let start = 0; start < recipients.length; start += 10) {
      const results = await Promise.allSettled(recipients.slice(start, start + 10).map(async (userId) => {
        // 푸시 권한·기기 등록 여부와 무관하게 계정별 알림함에 먼저 한 건만 기록한다.
        const stored = await storeInbox({ userId, discussionId, discussion, room, author, book });
        if (!stored) return;
        const profile = await db.collection("users").doc(userId).get();
        if (profile.get("isNotificationEnabled") !== true) return;
        const devices = await db.collection("pushDevices").where("userId", "==", userId).get();
        for (const device of devices.docs) {
          if (!validFID(device.get("installationId"))) continue;
          await sendOnce({ device, userId, discussionId, discussion, nickname: author.get("nickname") });
        }
      }));
      const failed = results.find((result) => result.status === "rejected");
      if (failed) throw new Error("discussion-push-retry-required");
    }
  }

  function inbox(userId) {
    return db.collection("users").doc(userId).collection("notifications");
  }

  async function storeInbox({ userId, discussionId, discussion, room, author, book }) {
    const ref = inbox(userId).doc(inboxId(discussionId));
    return db.runTransaction(async (tx) => {
      const [previous, member, current, profile] = await Promise.all([
        tx.get(ref), tx.get(db.collection("participants").doc(`${discussion.roomId}_${userId}`)),
        tx.get(db.collection("discussions").doc(discussionId)), tx.get(db.collection("users").doc(userId)),
      ]);
      // 생성 이벤트 처리 중 탈퇴·삭제가 일어났거나 재입장 이전 대화라면 기록하지 않는다.
      if (!profile.exists || member.get("roomId") !== discussion.roomId || member.get("userId") !== userId ||
          !current.exists || current.get("isDeleting") ||
          milliseconds(member.createTime) > milliseconds(discussion.createdAt)) return false;
      if (!previous.exists) tx.set(ref, {
        id: ref.id, kind: "discussionCreated", recipientId: userId,
        authorId: discussion.authorId, authorName: author.get("nickname"),
        roomId: discussion.roomId, roomName: room.get("name") ?? "",
        bookId: discussion.bookId, bookTitle: book.get("title") ?? "",
        discussionId, page: discussion.page ?? 1, preview: discussion.title,
        createdAt: discussion.createdAt ?? serverTimestamp(), isRead: false,
      });
      // 중복 실행으로 읽음 상태를 false로 되돌리지 않는다.
      return true;
    });
  }

  async function discussionDeleted(event) {
    const discussion = event.data?.data();
    const discussionId = event.params?.discussionId;
    if (!validId(discussionId) || !validId(discussion?.roomId)) return;
    const members = await db.collection("participants").where("roomId", "==", discussion.roomId).get();
    // 이미 방을 나간 사람의 기록은 participantDeleted가 정리한다.
    for (const member of members.docs) {
      const userId = member.get("userId");
      if (!validId(userId)) continue;
      // 대화 생성 알림뿐 아니라 그 대화에 달린 댓글 알림도 함께 정리한다.
      const notifications = await inbox(userId).where("discussionId", "==", discussionId).get();
      for (const notification of notifications.docs) await notification.ref.delete();
    }
  }

  async function participantDeleted(event) {
    const participant = event.data?.data();
    if (!validId(participant?.userId) || !validId(participant?.roomId)) return;
    const notifications = await inbox(participant.userId).where("roomId", "==", participant.roomId).get();
    const deletedAt = Date.parse(event.time);
    for (const notification of notifications.docs) {
      await db.runTransaction(async (tx) => {
        const current = await tx.get(notification.ref);
        // 늦게 도착한 탈퇴 이벤트가 재입장 후 새로 받은 알림까지 지우지 않게 한다.
        if (current.exists && current.get("roomId") === participant.roomId &&
            Number.isFinite(deletedAt) && milliseconds(current.get("createdAt")) <= deletedAt) {
          tx.delete(notification.ref);
        }
      });
    }
  }

  async function sendOnce({ device, userId, discussionId, discussion, nickname }) {
    const { roomId, bookId } = discussion;
    const delivery = db.collection("pushDeliveries").doc(hash(`${discussionId}:${device.id}`));
    const attemptId = randomUUID();
    const claimed = await db.runTransaction(async (tx) => {
      const previous = await tx.get(delivery);
      if (["sent", "invalid", "skipped", "failed"].includes(previous.get("status"))) return false;
      if (previous.get("leaseUntil") > now()) throw new Error("push-delivery-in-progress");
      tx.set(delivery, {
        discussionId, roomId, userId, status: "sending", attemptId,
        leaseUntil: now() + 5 * 60 * 1000, updatedAt: serverTimestamp(),
      });
      return true;
    });
    if (!claimed) return;

    async function finish(status) {
      await db.runTransaction(async (tx) => {
        const current = await tx.get(delivery);
        if (current.get("attemptId") === attemptId) {
          tx.update(delivery, { status, leaseUntil: 0, updatedAt: serverTimestamp() });
        }
      });
    }

    try {
      // 재시도 사이에 탈퇴·알림 끄기·계정 전환·대화 삭제가 있었다면 발송하지 않는다.
      const [profile, member, currentDevice, currentDiscussion] = await Promise.all([
        db.collection("users").doc(userId).get(),
        db.collection("participants").doc(`${roomId}_${userId}`).get(),
        device.ref.get(),
        db.collection("discussions").doc(discussionId).get(),
      ]);
      if (profile.get("isNotificationEnabled") !== true ||
          member.get("roomId") !== roomId || member.get("userId") !== userId ||
          currentDevice.get("userId") !== userId ||
          currentDevice.get("installationId") !== device.get("installationId") ||
          !currentDiscussion.exists || currentDiscussion.get("isDeleting")) {
        await finish("skipped");
        return;
      }
      await messaging.send({
        // 잠긴 Admin SDK 버전의 Message 타입은 token 필드를 사용한다.
        // FCM은 이 필드에도 등록된 FID를 허용하므로 SDK 전체를 업그레이드하지 않는다.
        token: device.get("installationId"),
        notification: { title: `${nickname}님이 대화의 장을 열었어요`, body: discussion.title },
        data: { type: "discussionCreated", discussionId, roomId, bookId, recipientId: userId },
        apns: {
          headers: { "apns-collapse-id": hash(`${discussionId}:${userId}`) },
          payload: { aps: { sound: "default" } },
        },
      });
      await finish("sent");
    } catch (error) {
      if (["messaging/registration-token-not-registered", "messaging/invalid-registration-token"]
        .includes(error.code)) {
        await db.runTransaction(async (tx) => {
          const current = await tx.get(device.ref);
          if (current.get("userId") === userId &&
              current.get("installationId") === device.get("installationId")) tx.delete(device.ref);
        });
        await finish("invalid");
        return;
      }
      if (["messaging/invalid-argument", "messaging/payload-size-limit-exceeded", "messaging/invalid-payload"]
        .includes(error.code)) {
        // 잘못된 payload는 다시 보내도 성공하지 않는다. 정상 기기 등록은 지우지 않는다.
        await finish("failed");
        return;
      }
      await finish("pending");
      throw error; // 실패는 로그에 남긴다. 자동 재시도 여부는 트리거 설정을 따른다.
    }
  }

  return { updatePushDevice, discussionCreated, discussionDeleted, participantDeleted };
}

module.exports = { createPushHandlers };
