// 방 나가기·회원 탈퇴 후 남는 개인 기록 정리. Firebase 연결과 분리해 node --test로 검증한다.
// 서버(관리자 권한)에서 실행되므로 보안 규칙을 바꾸지 않고 다른 사람 문서의 내 흔적까지 지울 수 있다.
const validId = (value) => typeof value === "string" && value.length > 0 &&
  value.length <= 1500 && !value.includes("/");
// votes.{uid} 필드 경로에 그대로 쓸 수 있는 ID만 허용한다. (Firebase Auth uid는 영문·숫자)
const fieldSafeId = (value) => validId(value) && /^[\w-]+$/.test(value);
const milliseconds = (value) => value?.toMillis?.() ?? (typeof value === "number" ? value : 0);
const createdBefore = (value, deletedAt) => !Number.isFinite(deletedAt) || milliseconds(value) <= deletedAt;

function createMemberDepartureHandlers({ db, deleteField }) {
  /** 검색 결과 중 조건에 맞는 문서를 지운다. 문서가 이미 없으면 그대로 넘어간다. */
  async function deleteMatching(query, shouldDelete = () => true) {
    const snapshot = await query.get();
    for (const document of snapshot.docs) {
      if (shouldDelete(document)) await document.ref.delete();
    }
  }

  /**
   * 방 나가기 (회원 탈퇴도 방마다 나가기를 거친다)
   * 1. 다른 사람 대화에 남은 내 투표
   * 2. 이 방에서 내가 한 신고 · 나를 대상으로 한 신고
   * 3. 다른 멤버 알림함에 남은 내 알림 (입장 알림 등)
   * 4. 이 방의 내 알림 발송 이력 · 내 입장 알림의 발송 이력
   * 5. 내가 방장이면 남은 멤버 중 가장 먼저 들어온 사람에게 넘김
   * 내 콘텐츠(메모·대화·댓글)와 내 알림함은 앱의 leaveRoom과 기존 함수가 지운다.
   */
  async function participantDeleted(event) {
    const participant = event.data?.data();
    const participantId = event.params?.participantId;
    const userId = participant?.userId;
    const roomId = participant?.roomId;
    if (!validId(participantId) || !validId(userId) || !validId(roomId)) return;
    const deletedAt = Date.parse(event.time);
    const memberRef = db.collection("participants").doc(participantId);

    // 늦게 도착한 이벤트가 재입장 후의 기록까지 지우지 않도록, 다시 들어와 있으면 시각 기준으로만 지운다.
    const rejoined = (await memberRef.get()).exists;

    // 1. 투표: 투표에는 시각이 없어서 재입장한 상태면 건드리지 않는다.
    if (!rejoined && fieldSafeId(userId)) {
      const discussions = await db.collection("discussions").where("roomId", "==", roomId).get();
      for (const discussion of discussions.docs) {
        if (!Object.hasOwn(discussion.get("votes") ?? {}, userId)) continue;
        await db.runTransaction(async (tx) => {
          const [current, member] = await Promise.all([tx.get(discussion.ref), tx.get(memberRef)]);
          if (!current.exists || member.exists || !Object.hasOwn(current.get("votes") ?? {}, userId)) return;
          tx.update(discussion.ref, { [`votes.${userId}`]: deleteField() });
        });
      }
    }

    // 2. 신고
    const reports = db.collection("reports").where("roomId", "==", roomId);
    const beforeLeaving = (document) => createdBefore(document.get("createdAt"), deletedAt);
    await deleteMatching(reports.where("reporterId", "==", userId), beforeLeaving);
    await deleteMatching(reports.where("targetAuthorId", "==", userId), beforeLeaving);

    // 3. 다른 멤버 알림함의 내 알림 (내 대화·댓글 알림은 삭제 때 이미 정리되고, 입장 알림이 남는다)
    const members = await db.collection("participants").where("roomId", "==", roomId).get();
    const others = [...new Set(members.docs.map((member) => member.get("userId")))]
      .filter((id) => validId(id) && id !== userId);
    for (const otherId of others) {
      await deleteMatching(
        db.collection("users").doc(otherId).collection("notifications")
          .where("roomId", "==", roomId).where("authorId", "==", userId),
        beforeLeaving
      );
    }

    // 4. 발송 이력
    const deliveries = db.collection("pushDeliveries");
    const updatedBeforeLeaving = (document) => createdBefore(document.get("updatedAt"), deletedAt);
    await deleteMatching(deliveries.where("roomId", "==", roomId).where("userId", "==", userId), updatedBeforeLeaving);
    await deleteMatching(deliveries.where("participantId", "==", participantId), updatedBeforeLeaving);

    // 5. 방장 넘기기
    const roomRef = db.collection("rooms").doc(roomId);
    await db.runTransaction(async (tx) => {
      const [room, remaining] = await Promise.all([
        tx.get(roomRef), tx.get(db.collection("participants").where("roomId", "==", roomId)),
      ]);
      if (!room.exists || room.get("hostId") !== userId) return;
      const candidates = remaining.docs.filter((member) => validId(member.get("userId")));
      // 다시 들어와 있으면 그대로 방장, 아무도 없으면 빈 방 정리 함수가 방을 지운다.
      if (candidates.length === 0 || candidates.some((member) => member.get("userId") === userId)) return;
      candidates.sort((left, right) =>
        milliseconds(left.createTime) - milliseconds(right.createTime) ||
        left.get("userId").localeCompare(right.get("userId")));
      tx.update(roomRef, { hostId: candidates[0].get("userId") });
    });
  }

  /**
   * 회원 탈퇴 (users 문서 삭제). 방 나가기 단계에서 놓친 기록을 계정 단위로 한 번 더 지운다.
   * - 내 알림함: users 문서를 지워도 하위 notifications는 남기 때문
   * - 푸시 기기 정보: 앱의 해제 요청이 실패해도 남지 않게
   * - 발송 이력 · 신고 (모든 방)
   */
  async function userDeleted(event) {
    const userId = event.params?.userId;
    if (!validId(userId)) return;
    // 탈퇴 도중 실패해 같은 계정으로 프로필을 다시 만든 경우는 지우지 않는다.
    if ((await db.collection("users").doc(userId).get()).exists) return;

    await deleteMatching(db.collection("users").doc(userId).collection("notifications"));
    await deleteMatching(db.collection("pushDevices").where("userId", "==", userId));
    await deleteMatching(db.collection("pushDeliveries").where("userId", "==", userId));
    await deleteMatching(db.collection("reports").where("reporterId", "==", userId));
    await deleteMatching(db.collection("reports").where("targetAuthorId", "==", userId));
  }

  return { participantDeleted, userDeleted };
}

module.exports = { createMemberDepartureHandlers };
