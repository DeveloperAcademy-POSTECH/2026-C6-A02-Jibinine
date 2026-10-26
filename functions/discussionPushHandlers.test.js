const { test } = require("node:test");
const assert = require("node:assert/strict");
const { createHash } = require("node:crypto");
const { createPushHandlers } = require("./discussionPushHandlers");
const fidA = "cAAAAAAAAAAAAAAAAAAAAA";
const fidB = "cBBBBBBBBBBBBBBBBBBBBB";
const digest = (value) => createHash("sha256").update(value).digest("hex");
const inboxPath = (uid) => `users/${uid}/notifications/discussion-created-${digest("discussion")}`;

// Admin Firestore의 필요한 인터페이스만 흉내 낸다. 실제 DB/FCM에는 연결하지 않는다.
function fixture() {
  const records = new Map();
  const sent = [];
  let sendError;
  let beforeSend;
  let clock = 1000;
  let transactionTail = Promise.resolve();
  const doc = (path) => ({
    path, id: path.split("/").at(-1),
    get: async () => snapshot(path),
    collection: (name) => query(`${path}/${name}`),
    delete: async () => { records.delete(path); },
  });
  const snapshot = (path) => {
    const data = records.has(path) ? structuredClone(records.get(path)) : undefined;
    return { id: path.split("/").at(-1), ref: doc(path), exists: data !== undefined, createTime: data?.joinedAt,
      data: () => data, get: (key) => data?.[key] };
  };
  const query = (name, filters = []) => ({
    doc: (id) => doc(`${name}/${id}`),
    where: (key, operator, value) => {
      assert.equal(operator, "==");
      return query(name, [...filters, [key, value]]);
    },
    get: async () => ({ docs: [...records.keys()].filter((path) =>
      path.startsWith(`${name}/`) && path.split("/").length === name.split("/").length + 1 &&
      filters.every(([key, value]) => records.get(path)[key] === value))
      .map(snapshot) }),
  });
  const db = {
    collection: query,
    runTransaction: (action) => {
      const result = transactionTail.then(async () => {
        const writes = [];
        const output = await action({
          get: (ref) => ref.get(),
          set: (ref, value) => writes.push(() => records.set(ref.path, value)),
          update: (ref, value) => writes.push(() => records.set(ref.path, { ...records.get(ref.path), ...value })),
          delete: (ref) => writes.push(() => records.delete(ref.path)),
        });
        writes.forEach((write) => write());
        return output;
      });
      transactionTail = result.catch(() => {});
      return result;
    },
  };
  const handlers = createPushHandlers({
    db, now: () => clock, serverTimestamp: () => clock,
    auth: { verifyIdToken: async (token, checkRevoked) => {
      assert.equal(checkRevoked, true);
      if (token === "invalid") throw new Error("invalid");
      return { uid: token };
    } },
    messaging: { send: async (message) => {
      await beforeSend?.(message);
      if (sendError) throw Object.assign(new Error("send failed"), { code: sendError });
      sent.push(message);
      return "message-id";
    } },
  });
  const put = (path, value) => records.set(path, value);
  put("rooms/room", { bookId: "book", name: "같이 읽기" });
  put("books/book", { title: "광염 소나타" });
  put("users/author", { nickname: "정빈", isNotificationEnabled: true });
  put("participants/room_author", { roomId: "room", userId: "author" });
  const discussion = { roomId: "room", bookId: "book", authorId: "author", title: "이 장면 어땠어?", page: 12, createdAt: 1000 };
  put("discussions/discussion", discussion);
  const addRecipient = (uid, fid, enabled = true, roomId = "room") => {
    put(`users/${uid}`, { nickname: uid, isNotificationEnabled: enabled });
    put(`participants/${roomId}_${uid}`, { roomId, userId: uid });
    put(`pushDevices/${digest(fid)}`, { userId: uid, installationId: fid });
  };
  const event = () => ({ params: { discussionId: "discussion" }, data: { data: () => discussion } });
  const request = async (uid, operation, installationId, method = "POST") => {
    const response = { code: 200, set() {}, status(code) { this.code = code; return this; },
      json(body) { this.body = body; return this; } };
    await handlers.updatePushDevice({ method, body: { operation, installationId },
      get: () => uid ? `Bearer ${uid}` : undefined }, response);
    return response;
  };
  return { handlers, records, sent, put, addRecipient, event, request,
    failSend: (code) => { sendError = code; }, setBeforeSend: (fn) => { beforeSend = fn; },
    advance: (duration) => { clock += duration; } };
}

test("같은 방의 작성자 외 알림 허용 참여자에게 요청한 문구 그대로 발송", async () => {
  const f = fixture();
  f.addRecipient("reader", fidA);
  f.addRecipient("disabled", fidB, false);
  f.addRecipient("otherRoom", "cCCCCCCCCCCCCCCCCCCCCC", true, "other");
  f.put("pushDevices/author-device", { userId: "author", installationId: "cDDDDDDDDDDDDDDDDDDDDD" });
  await f.handlers.discussionCreated(f.event());
  assert.equal(f.sent.length, 1);
  assert.equal(f.sent[0].token, fidA);
  assert.deepEqual(f.sent[0].notification, {
    title: "정빈님이 대화의 장을 열었어요", body: "이 장면 어땠어?",
  });
  assert.equal(f.sent[0].data.recipientId, "reader");
});

test("기기 여러 개 지원, 같은 생성 이벤트 재실행은 발송 완료 기기 제외", async () => {
  const f = fixture();
  f.addRecipient("reader", fidA);
  f.put(`pushDevices/${digest(fidB)}`, { userId: "reader", installationId: fidB });
  await f.handlers.discussionCreated(f.event());
  await f.handlers.discussionCreated(f.event());
  assert.equal(f.sent.length, 2);
  assert.equal([...f.records.keys()].filter((path) => path.startsWith("users/reader/notifications/")).length, 1);
});

test("푸시를 껐거나 등록 기기가 없어도 본인 외 같은 방 참여자의 알림함에는 기록", async () => {
  const f = fixture();
  f.addRecipient("disabled", fidA, false);
  f.addRecipient("noDevice", fidB);
  f.records.delete(`pushDevices/${digest(fidB)}`);
  await f.handlers.discussionCreated(f.event());
  assert.equal(f.sent.length, 0);
  for (const uid of ["disabled", "noDevice"]) {
    const value = f.records.get(inboxPath(uid));
    assert.equal(value.recipientId, uid);
    assert.equal(value.authorName, "정빈");
    assert.equal(value.roomName, "같이 읽기");
    assert.equal(value.bookTitle, "광염 소나타");
    assert.equal(value.preview, "이 장면 어땠어?");
    assert.equal(value.page, 12);
    assert.equal(value.isRead, false);
  }
  assert.equal(f.records.has(inboxPath("author")), false);
});

test("중복 생성 이벤트는 읽음 상태·기존 기록을 덮어쓰지 않음", async () => {
  const f = fixture();
  f.addRecipient("reader", fidA);
  await f.handlers.discussionCreated(f.event());
  f.records.get(inboxPath("reader")).isRead = true;
  f.advance(1000);
  await f.handlers.discussionCreated(f.event());
  assert.equal(f.records.get(inboxPath("reader")).isRead, true);
  assert.equal(f.records.get(inboxPath("reader")).createdAt, 1000);
});

test("푸시 전송이 실패해도 알림함 기록은 유지", async () => {
  const f = fixture();
  f.addRecipient("reader", fidA);
  f.failSend("messaging/server-unavailable");
  await assert.rejects(f.handlers.discussionCreated(f.event()));
  assert.equal(f.records.has(inboxPath("reader")), true);
});

test("대화 삭제 시 관련 알림만 삭제하고 늦은 생성 이벤트도 되살리지 않음", async () => {
  const f = fixture();
  f.addRecipient("reader", fidA);
  await f.handlers.discussionCreated(f.event());
  f.put("users/reader/notifications/other", { discussionId: "other", roomId: "room" });
  f.put("users/reader/notifications/comment", { discussionId: "discussion", kind: "commentOnOwnDiscussion", roomId: "room" });
  f.records.delete("discussions/discussion");
  await f.handlers.discussionDeleted(f.event());
  await f.handlers.discussionCreated(f.event());
  assert.equal(f.records.has(inboxPath("reader")), false);
  assert.equal(f.records.has("users/reader/notifications/comment"), false);
  assert.equal(f.records.has("users/reader/notifications/other"), true);
});

test("방 탈퇴 시 그 계정의 해당 방 알림만 삭제, 재입장 후 새 알림은 유지", async () => {
  const f = fixture();
  f.addRecipient("reader", fidA);
  f.addRecipient("mate", fidB);
  await f.handlers.discussionCreated(f.event());
  f.put("users/reader/notifications/otherRoom", { roomId: "other", createdAt: 1000 });
  f.put("users/reader/notifications/afterRejoin", { roomId: "room", createdAt: 3000 });
  f.records.delete("participants/room_reader");
  const event = { time: new Date(2000).toISOString(), data: { data: () => ({ roomId: "room", userId: "reader" }) } };
  await f.handlers.participantDeleted(event);
  await f.handlers.participantDeleted(event);
  assert.equal(f.records.has(inboxPath("reader")), false);
  assert.equal(f.records.has(inboxPath("mate")), true);
  assert.equal(f.records.has("users/reader/notifications/otherRoom"), true);
  assert.equal(f.records.has("users/reader/notifications/afterRejoin"), true);
  f.put("participants/room_reader", { roomId: "room", userId: "reader", joinedAt: 3000 });
  await f.handlers.discussionCreated(f.event());
  assert.equal(f.records.has(inboxPath("reader")), false);
});

test("일시 발송 오류는 재시도하고, 이미 성공한 기기는 중복 발송하지 않음", async () => {
  const f = fixture();
  f.addRecipient("reader", fidA);
  f.failSend("messaging/server-unavailable");
  await assert.rejects(f.handlers.discussionCreated(f.event()), /retry-required/);
  f.failSend(undefined);
  await f.handlers.discussionCreated(f.event());
  assert.equal(f.sent.length, 1);
});

test("다른 실행이 처리 중이면 기다렸다 재시도하고 만료된 lease는 회수", async () => {
  const f = fixture();
  f.addRecipient("reader", fidA);
  f.put(`pushDeliveries/${digest(`discussion:${digest(fidA)}`)}`, { status: "sending", leaseUntil: 2000 });
  await assert.rejects(f.handlers.discussionCreated(f.event()), /retry-required/);
  f.advance(2000);
  await f.handlers.discussionCreated(f.event());
  assert.equal(f.sent.length, 1);
});

test("유효하지 않은 수신 주소는 제거하고 재시도하지 않음", async () => {
  const f = fixture();
  f.addRecipient("reader", fidA);
  f.failSend("messaging/registration-token-not-registered");
  await f.handlers.discussionCreated(f.event());
  assert.equal(f.records.has(`pushDevices/${digest(fidA)}`), false);
  assert.equal(f.sent.length, 0);
});

test("실패 사이에 다른 계정으로 바뀐 기기 등록은 삭제하지 않음", async () => {
  const f = fixture();
  f.addRecipient("reader", fidA);
  f.setBeforeSend(() => f.put(`pushDevices/${digest(fidA)}`, { userId: "newAccount", installationId: fidA }));
  f.failSend("messaging/registration-token-not-registered");
  await f.handlers.discussionCreated(f.event());
  assert.equal(f.records.get(`pushDevices/${digest(fidA)}`).userId, "newAccount");
});

test("잘못된 알림 payload는 무한 재시도하지 않고 정상 기기는 유지", async () => {
  const f = fixture();
  f.addRecipient("reader", fidA);
  f.failSend("messaging/invalid-argument");
  await f.handlers.discussionCreated(f.event());
  f.failSend(undefined);
  await f.handlers.discussionCreated(f.event());
  assert.equal(f.sent.length, 0);
  assert.equal(f.records.has(`pushDevices/${digest(fidA)}`), true);
});

for (const [name, mutate] of [
  ["작성자가 참여자가 아님", (f) => f.records.delete("participants/room_author")],
  ["방 책과 대화 책이 다름", (f) => f.put("rooms/room", { bookId: "other" })],
  ["삭제 중인 대화", (f) => { f.event().data.data().isDeleting = true; }],
  ["이미 삭제된 대화", (f) => f.records.delete("discussions/discussion")],
]) {
  test(`${name}: 발송하지 않음`, async () => {
    const f = fixture();
    f.addRecipient("reader", fidA);
    mutate(f);
    await f.handlers.discussionCreated(f.event());
    assert.equal(f.sent.length, 0);
  });
}

test("이전 실패 후 방에서 나간 사용자는 재시도 때 제외", async () => {
  const f = fixture();
  f.addRecipient("reader", fidA);
  f.failSend("messaging/server-unavailable");
  await assert.rejects(f.handlers.discussionCreated(f.event()));
  f.records.delete("participants/room_reader");
  f.failSend(undefined);
  await f.handlers.discussionCreated(f.event());
  assert.equal(f.sent.length, 0);
});

test("기기 등록은 인증된 계정에 저장되고 로그아웃 전 해제 가능", async () => {
  const f = fixture();
  const result = await f.request("author", "register", fidA);
  assert.equal(result.code, 200);
  assert.equal(result.body.registered, true);
  assert.equal(f.records.get(`pushDevices/${digest(fidA)}`).userId, "author");
  await f.request("author", "unregister", fidA);
  assert.equal(f.records.has(`pushDevices/${digest(fidA)}`), false);
});

test("프로필 삭제 뒤에도 유효한 인증으로 수신 정보 해제 가능", async () => {
  const f = fixture();
  await f.request("author", "register", fidA);
  f.records.delete("users/author");
  assert.equal((await f.request("author", "unregister", fidA)).code, 200);
  assert.equal(f.records.has(`pushDevices/${digest(fidA)}`), false);
});

test("계정 전환 뒤 이전 계정의 해제 요청은 새 등록을 지우지 않음", async () => {
  const f = fixture();
  f.put("users/newAccount", { isNotificationEnabled: true });
  await f.request("author", "register", fidA);
  await f.request("newAccount", "register", fidA);
  await f.request("author", "unregister", fidA);
  assert.equal(f.records.get(`pushDevices/${digest(fidA)}`).userId, "newAccount");
});

test("알림 미허용 또는 프로필 미완료 계정은 등록하지 않음", async () => {
  const f = fixture();
  f.put("users/disabled", { isNotificationEnabled: false });
  for (const uid of ["disabled", "missing"]) {
    assert.equal((await f.request(uid, "register", fidA)).body.registered, false);
  }
  assert.equal(f.records.has(`pushDevices/${digest(fidA)}`), false);
});

test("인증 누락/유효하지 않은 인증/잘못된 요청은 거부", async () => {
  const f = fixture();
  assert.equal((await f.request(undefined, "register", fidA)).code, 401);
  assert.equal((await f.request("invalid", "register", fidA)).code, 401);
  assert.equal((await f.request("author", "register", "invalid")).code, 400);
  assert.equal((await f.request("author", "deleteEverything", fidA)).code, 400);
  assert.equal((await f.request("author", "register", fidA, "GET")).code, 405);
});
