// 참여자 문서 생성만 처리한다. 방 상세 재진입·진도·토핑 변경에는 실행되지 않는다.
const { createHash } = require("node:crypto");
const { createPushSender } = require("./pushDelivery");
const { expireAt } = require("./retention");

const validId = (value) => typeof value === "string" && value.length > 0 &&
  value.length <= 1500 && !value.includes("/");
const validName = (value) => typeof value === "string" && value.trim().length > 0;
const validFID = (value) => typeof value === "string" && /^[\w-]{22}$/.test(value);

function timestampKey(value) {
  if (!Number.isSafeInteger(value?.seconds) || !Number.isInteger(value?.nanoseconds) ||
      value.nanoseconds < 0 || value.nanoseconds >= 1_000_000_000) return null;
  return `${value.seconds}:${value.nanoseconds}`;
}

function earlier(left, right) {
  return timestampKey(left) !== null && timestampKey(right) !== null &&
    (left.seconds < right.seconds ||
      (left.seconds === right.seconds && left.nanoseconds < right.nanoseconds));
}

function createRoomJoinHandler({ db, messaging, serverTimestamp, now = Date.now }) {
  const sendOnce = createPushSender({ db, messaging, serverTimestamp, now });

  return async function participantCreated(event) {
    const participant = event.data?.data();
    const participantId = event.params?.participantId;
    // joinedAt은 기기 시각이다. 수신자 판정과 재입장 구분에는 서버의 createTime을 사용한다.
    const createdAt = event.data?.createTime;
    const generation = timestampKey(createdAt);
    if (!validId(participantId) || !validId(participant?.roomId) || !validId(participant?.userId) ||
        participantId !== `${participant.roomId}_${participant.userId}` ||
        participant.id !== participantId || generation === null) return;

    const { roomId, userId: authorId } = participant;
    const sourceRef = db.collection("participants").doc(participantId);
    const roomRef = db.collection("rooms").doc(roomId);
    const authorRef = db.collection("users").doc(authorId);
    const [source, room, author, members] = await Promise.all([
      sourceRef.get(), roomRef.get(), authorRef.get(),
      db.collection("participants").where("roomId", "==", roomId).get(),
    ]);

    const sameAdmission = (snapshot) => snapshot.exists &&
      snapshot.id === participantId && snapshot.get("id") === participantId &&
      snapshot.get("roomId") === roomId && snapshot.get("userId") === authorId &&
      timestampKey(snapshot.createTime) === generation;
    const existingMember = (snapshot, userId) => snapshot.exists &&
      snapshot.id === `${roomId}_${userId}` && snapshot.get("roomId") === roomId &&
      snapshot.get("userId") === userId && earlier(snapshot.createTime, createdAt);

    if (!sameAdmission(source) || !room.exists || !validId(room.get("bookId")) ||
        !validName(room.get("name")) || !author.exists || !validName(author.get("nickname"))) return;

    const bookId = room.get("bookId");
    const book = await db.collection("books").doc(bookId).get();
    // 같은 roomId_userId라도 삭제 후 재입장하면 문서 생성 시각이 달라진다.
    const notificationId = `room-joined-${createHash("sha256").update(`${participantId}:${generation}`).digest("hex")}`;
    const recipients = [...new Set(members.docs
      .filter((member) => validId(member.get("userId")) && member.get("userId") !== authorId &&
        existingMember(member, member.get("userId")))
      .map((member) => member.get("userId")))];

    const results = await Promise.allSettled(recipients.map(async (userId) => {
      const notificationRef = db.collection("users").doc(userId).collection("notifications").doc(notificationId);
      const memberRef = db.collection("participants").doc(`${roomId}_${userId}`);
      const profileRef = db.collection("users").doc(userId);
      const stored = await db.runTransaction(async (tx) => {
        const [previous, member, currentSource, currentRoom, profile, currentAuthor] = await Promise.all([
          tx.get(notificationRef), tx.get(memberRef), tx.get(sourceRef), tx.get(roomRef),
          tx.get(profileRef), tx.get(authorRef),
        ]);
        if (!sameAdmission(currentSource) || !existingMember(member, userId) || !profile.exists ||
            !currentRoom.exists || currentRoom.get("bookId") !== bookId ||
            !validName(currentRoom.get("name")) || !currentAuthor.exists ||
            !validName(currentAuthor.get("nickname"))) return null;
        // 중복 실행 시 기존 문구·생성 시각·읽음 상태를 덮어쓰지 않는다.
        if (previous.exists) return previous.data();
        const value = {
          id: notificationId, kind: "roomJoined", recipientId: userId,
          authorId, authorName: currentAuthor.get("nickname"), roomId,
          roomName: currentRoom.get("name"), bookId,
          bookTitle: typeof book.get("title") === "string" ? book.get("title") : "",
          preview: currentRoom.get("name"), createdAt, isRead: false,
          expireAt: expireAt("notifications", now()), // 30일 뒤 TTL로 자동 삭제
        };
        tx.set(notificationRef, value);
        return value;
      });
      // 푸시 수신을 꺼 두었더라도 홈 알림은 저장한다.
      if (!stored || stored.isRead === true) return;
      const profile = await profileRef.get();
      if (profile.get("isNotificationEnabled") !== true) return;
      const devices = await db.collection("pushDevices").where("userId", "==", userId).get();
      let failure;
      for (const device of devices.docs) {
        if (!validFID(device.get("installationId"))) continue;
        try {
          await sendOnce({
            device, userId, roomId, deliveryKey: notificationId,
            metadata: { notificationId, participantId },
            notification: { title: `${stored.authorName}님이 방에 들어왔어요`, body: stored.roomName },
            data: { type: "roomJoined", notificationId, roomId, bookId, recipientId: userId },
            isCurrent: async ({ member }) => {
              const [currentSource, currentRoom, currentAuthor, currentNotification] = await Promise.all([
                sourceRef.get(), roomRef.get(), authorRef.get(), notificationRef.get(),
              ]);
              return sameAdmission(currentSource) && existingMember(member, userId) &&
                currentRoom.exists && currentRoom.get("bookId") === bookId && currentAuthor.exists &&
                currentNotification.exists && currentNotification.get("isRead") !== true;
            },
          });
        } catch (error) {
          // 한 기기의 일시 오류가 다른 기기의 알림 전송을 막지 않게 한다.
          failure = error;
        }
      }
      if (failure) throw failure;
    }));
    if (results.some((result) => result.status === "rejected")) {
      throw new Error("room-join-push-retry-required");
    }
  };
}

module.exports = { createRoomJoinHandler };
