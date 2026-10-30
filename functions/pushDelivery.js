// 알림 종류와 분리한 기기별 푸시 전송. 발송 이력과 재시도 상태를 공통으로 관리한다.
const { createHash, randomUUID } = require("node:crypto");

const hash = (value) => createHash("sha256").update(value).digest("hex");
// 발송 이력 보관 기간. Firestore TTL 정책(pushDeliveries · expireAt)이 이 시각이 지나면 자동 삭제한다.
// 이벤트 재시도(최대 7일) 동안 중복 발송을 막을 수 있으면 충분하다.
const DELIVERY_RETENTION_MS = 30 * 24 * 60 * 60 * 1000;

function createPushSender({ db, messaging, serverTimestamp, now = Date.now }) {
  return async function sendOnce({
    device, userId, deliveryKey, roomId, metadata = {}, notification, data, isCurrent,
  }) {
    const delivery = db.collection("pushDeliveries").doc(hash(`${deliveryKey}:${device.id}`));
    const attemptId = randomUUID();
    const claimed = await db.runTransaction(async (tx) => {
      const previous = await tx.get(delivery);
      if (["sent", "invalid", "skipped", "failed"].includes(previous.get("status"))) return false;
      if (previous.get("leaseUntil") > now()) throw new Error("push-delivery-in-progress");
      tx.set(delivery, {
        ...metadata, roomId, userId, status: "sending", attemptId,
        leaseUntil: now() + 5 * 60 * 1000, updatedAt: serverTimestamp(),
        expireAt: new Date(now() + DELIVERY_RETENTION_MS),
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
      // 발송 직전에 수신 설정·참여 상태·기기 소유자를 다시 확인한다.
      const [profile, member, currentDevice] = await Promise.all([
        db.collection("users").doc(userId).get(),
        db.collection("participants").doc(`${roomId}_${userId}`).get(),
        device.ref.get(),
      ]);
      // 원본 문서와 참여 시점 등 알림 종류별 조건은 호출부에서 검사한다.
      if (profile.get("isNotificationEnabled") !== true ||
          member.get("roomId") !== roomId || member.get("userId") !== userId ||
          currentDevice.get("userId") !== userId ||
          currentDevice.get("installationId") !== device.get("installationId") ||
          !(await isCurrent({ member, profile, currentDevice }))) {
        await finish("skipped");
        return;
      }
      await messaging.send({
        // 기존 기기 등록 방식인 FID를 현재 Admin SDK의 token 필드로 전달한다.
        token: device.get("installationId"),
        notification,
        data,
        apns: {
          headers: { "apns-collapse-id": hash(`${deliveryKey}:${userId}`) },
          payload: { aps: { sound: "default" } },
        },
      });
      await finish("sent");
    } catch (error) {
      if (["messaging/registration-token-not-registered", "messaging/invalid-registration-token"]
        .includes(error.code)) {
        await db.runTransaction(async (tx) => {
          const current = await tx.get(device.ref);
          // 예전 계정의 전송 실패가 새 계정으로 바뀐 기기 등록을 지우지 않게 한다.
          if (current.get("userId") === userId &&
              current.get("installationId") === device.get("installationId")) tx.delete(device.ref);
        });
        await finish("invalid");
        return;
      }
      if (["messaging/invalid-argument", "messaging/payload-size-limit-exceeded", "messaging/invalid-payload"]
        .includes(error.code)) {
        // 잘못된 payload는 재시도하지 않으며 정상 기기 등록은 보존한다.
        await finish("failed");
        return;
      }
      await finish("pending");
      throw error;
    }
  };
}

module.exports = { createPushSender };
