const { test } = require("node:test");
const assert = require("node:assert/strict");
const { createHash } = require("node:crypto");
const { createRoomJoinHandler } = require("./roomJoinNotifications");
const { createPushHandlers } = require("./discussionPushHandlers");

const fidA = "cAAAAAAAAAAAAAAAAAAAAA";
const fidB = "cBBBBBBBBBBBBBBBBBBBBB";
const fidC = "cCCCCCCCCCCCCCCCCCCCCC";
const digest = (value) => createHash("sha256").update(value).digest("hex");
const timestamp = (seconds, nanoseconds = 0) => ({ seconds, nanoseconds });

// 문서의 서버 생성 시각과 joinedAt을 따로 관리한다. 실제 Firestore/FCM에는 연결하지 않는다.
function fixture() {
  const records = new Map();
  const createTimes = new Map();
  const sent = [];
  const attempts = [];
  const failures = new Map();
  let clock = 1000;
  let transactionTail = Promise.resolve();
  let afterCommit;
  let beforeSend;
  const remove = (path) => { records.delete(path); createTimes.delete(path); };
  const put = (path, value, createTime = timestamp(1)) => {
    if (!records.has(path)) createTimes.set(path, structuredClone(createTime));
    records.set(path, structuredClone(value));
  };
  const doc = (path) => ({
    path, id: path.split("/").at(-1),
    get: async () => snapshot(path),
    collection: (name) => query(`${path}/${name}`),
    delete: async () => remove(path),
  });
  const snapshot = (path) => {
    const value = records.has(path) ? structuredClone(records.get(path)) : undefined;
    if (Number.isInteger(value?.createdAt?.seconds)) {
      Object.defineProperty(value.createdAt, "toMillis", {
        value: () => value.createdAt.seconds * 1000 + value.createdAt.nanoseconds / 1_000_000,
      });
    }
    return {
      id: path.split("/").at(-1), ref: doc(path), exists: value !== undefined,
      createTime: value === undefined ? undefined : structuredClone(createTimes.get(path)),
      data: () => value, get: (key) => value?.[key],
    };
  };
  const query = (path, filters = []) => ({
    doc: (id) => doc(`${path}/${id}`),
    where: (key, operator, value) => {
      assert.equal(operator, "==");
      return query(path, [...filters, [key, value]]);
    },
    get: async () => ({ docs: [...records.keys()].filter((key) =>
      key.startsWith(`${path}/`) && key.split("/").length === path.split("/").length + 1 &&
      filters.every(([field, value]) => records.get(key)[field] === value)).map(snapshot) }),
  });
  const db = {
    collection: query,
    runTransaction: (action) => {
      const result = transactionTail.then(async () => {
        const writes = [];
        const output = await action({
          get: (ref) => {
            assert.equal(writes.length, 0, "트랜잭션은 모든 읽기를 쓰기보다 먼저 수행해야 한다.");
            return ref.get();
          },
          set: (ref, value) => writes.push({ path: ref.path, apply: () => put(ref.path, value) }),
          update: (ref, value) => writes.push({ path: ref.path,
            apply: () => { assert(records.has(ref.path)); put(ref.path, { ...records.get(ref.path), ...value }); } }),
          delete: (ref) => writes.push({ path: ref.path, apply: () => remove(ref.path) }),
        });
        writes.forEach((write) => write.apply());
        await afterCommit?.(writes.map((write) => write.path));
        return output;
      });
      transactionTail = result.catch(() => {});
      return result;
    },
  };
  const messaging = { send: async (message) => {
    attempts.push(message);
    await beforeSend?.(message);
    if (failures.has(message.token)) {
      throw Object.assign(new Error("fake send failure"), { code: failures.get(message.token) });
    }
    sent.push(message);
    return "fake-message-id";
  } };
  const dependencies = { db, messaging, serverTimestamp: () => clock, now: () => clock };
  const handle = createRoomJoinHandler(dependencies);
  const cleanup = createPushHandlers({ ...dependencies, auth: {} }).participantDeleted;
  const addDevice = (userId, installationId) => put(`pushDevices/${digest(installationId)}`, { userId, installationId });
  const addMember = (userId, { createdAt = timestamp(1), enabled = true, fid, roomId = "room", joinedAt = 0 } = {}) => {
    put(`users/${userId}`, { nickname: userId, isNotificationEnabled: enabled });
    put(`participants/${roomId}_${userId}`, { id: `${roomId}_${userId}`, roomId, userId, joinedAt }, createdAt);
    if (fid) addDevice(userId, fid);
  };
  const enter = (userId = "joiner", createdAt = timestamp(10)) => {
    remove(`participants/room_${userId}`);
    addMember(userId, { createdAt });
    if (userId === "joiner") put("users/joiner", { nickname: "잭키", isNotificationEnabled: true });
    return { params: { participantId: `room_${userId}` }, data: snapshot(`participants/room_${userId}`) };
  };
  const inbox = (userId) => [...records.entries()].filter(([path]) => path.startsWith(`users/${userId}/notifications/`));
  const deliveries = () => [...records.entries()].filter(([path]) => path.startsWith("pushDeliveries/"));
  put("rooms/room", { id: "room", hostId: "host", bookId: "book", name: "지빈이네" });
  put("books/book", { title: "광염 소나타" });
  return { records, sent, attempts, put, remove, addMember, addDevice, enter, inbox, deliveries, handle, cleanup,
    fail: (fid, code) => code ? failures.set(fid, code) : failures.delete(fid),
    setAfterCommit: (hook) => { afterCommit = hook; },
    setBeforeSend: (hook) => { beforeSend = hook; },
    advance: (duration) => { clock += duration; } };
}

test("입장 전부터 있던 같은 방 참여자에게만 알림과 요청한 푸시 문구를 전달", async () => {
  const f = fixture();
  f.addMember("reader", { fid: fidA });
  f.addMember("other", { roomId: "otherRoom", fid: fidB });
  const event = f.enter();
  f.addDevice("joiner", fidC);
  f.addMember("late", { createdAt: timestamp(11) });
  await f.handle(event);
  assert.equal(f.sent.length, 1);
  assert.equal(f.sent[0].token, fidA);
  assert.deepEqual(f.sent[0].notification, { title: "잭키님이 방에 들어왔어요", body: "지빈이네" });
  const [path, value] = f.inbox("reader")[0];
  assert.deepEqual(value, {
    id: path.split("/").at(-1), kind: "roomJoined", recipientId: "reader", authorId: "joiner",
    authorName: "잭키", roomId: "room", roomName: "지빈이네", bookId: "book", bookTitle: "광염 소나타",
    preview: "지빈이네", createdAt: timestamp(10), isRead: false,
    expireAt: new Date(1000 + 30 * 24 * 60 * 60 * 1000),
  });
  assert.deepEqual(f.sent[0].data, {
    type: "roomJoined", notificationId: value.id, roomId: "room", bookId: "book", recipientId: "reader",
  });
  assert.equal(f.sent[0].apns.payload.aps.sound, "default");
  assert.match(f.sent[0].apns.headers["apns-collapse-id"], /^[a-f0-9]{64}$/);
  for (const uid of ["joiner", "late", "other"]) assert.equal(f.inbox(uid).length, 0);
});

test("최초 방장 생성 이벤트가 늦게 실행돼도 이후 들어온 참여자에게 알리지 않음", async () => {
  const f = fixture();
  const event = f.enter("host", timestamp(1));
  f.addMember("later", { fid: fidA, createdAt: timestamp(2) });
  await f.handle(event);
  assert.equal(f.inbox("later").length, 0);
  assert.equal(f.sent.length, 0);
});

test("같은 입장 이벤트의 반복·동시 실행에도 기기별 성공한 푸시는 중복 전송하지 않음", async () => {
  const f = fixture();
  f.addMember("reader", { fid: fidA });
  f.addDevice("reader", fidB);
  const event = f.enter();
  await Promise.allSettled([f.handle(event), f.handle(event)]);
  await f.handle(event);
  assert.equal(f.inbox("reader").length, 1);
  assert.deepEqual(f.sent.map((message) => message.token).sort(), [fidA, fidB]);
  assert.equal(new Set(f.sent.map((message) => message.apns.headers["apns-collapse-id"])).size, 1);
});

test("반복 이벤트는 기존 문구·생성 시각·읽음 상태를 보존", async () => {
  const f = fixture();
  f.addMember("reader", { fid: fidA });
  const event = f.enter();
  await f.handle(event);
  const [path, original] = f.inbox("reader")[0];
  f.put(path, { ...original, isRead: true });
  f.put("rooms/room", { bookId: "book", name: "바뀐 방 이름" });
  f.put("users/joiner", { nickname: "새 닉네임" });
  await f.handle(event);
  assert.deepEqual(f.records.get(path), { ...original, isRead: true });
  assert.equal(f.sent.length, 1);
});

test("같은 ID로 재입장하면 새 알림을 만들고 예전 입장 이벤트는 무시", async () => {
  const f = fixture();
  f.addMember("reader", { fid: fidA });
  const previous = f.enter("host", timestamp(10));
  await f.handle(previous);
  const current = f.enter("host", timestamp(20));
  await f.handle(previous);
  await f.handle(current);
  await f.handle(current);
  assert.equal(f.inbox("reader").length, 2);
  assert.equal(f.sent.length, 2);
  assert.notEqual(f.sent[0].data.notificationId, f.sent[1].data.notificationId);
});

test("알림 처리 전에 탈퇴·재입장한 수신자는 예전 입장 알림 대상에서 제외", async () => {
  const f = fixture();
  f.addMember("reader", { fid: fidA });
  const event = f.enter();
  f.remove("participants/room_reader");
  f.addMember("reader", { fid: fidA, createdAt: timestamp(11), joinedAt: -9999 });
  await f.handle(event);
  assert.equal(f.inbox("reader").length, 0);
  assert.equal(f.sent.length, 0);
});

test("서버 생성 시각은 나노초까지 비교하고 같은 시각·뒤에 생성된 참여자는 제외", async () => {
  const f = fixture();
  f.addMember("earlier", { createdAt: timestamp(10, 1), joinedAt: 999999 });
  f.addMember("same", { createdAt: timestamp(10, 2), joinedAt: -999999 });
  f.addMember("later", { createdAt: timestamp(10, 3), joinedAt: -999999 });
  await f.handle(f.enter("joiner", timestamp(10, 2)));
  assert.equal(f.inbox("earlier").length, 1);
  assert.equal(f.inbox("same").length, 0);
  assert.equal(f.inbox("later").length, 0);
});

test("푸시를 껐거나 기기 등록이 없어도 홈 알림은 저장", async () => {
  const f = fixture();
  f.addMember("disabled", { enabled: false, fid: fidA });
  f.addMember("noDevice");
  await f.handle(f.enter());
  assert.equal(f.inbox("disabled").length, 1);
  assert.equal(f.inbox("noDevice").length, 1);
  assert.equal(f.sent.length, 0);
});

test("책 문서가 없어도 알림의 필수 문자열 필드를 유지", async () => {
  const f = fixture();
  f.addMember("reader");
  f.remove("books/book");
  await f.handle(f.enter());
  assert.equal(f.inbox("reader")[0][1].bookTitle, "");
});

for (const [name, mutate] of [
  ["입장자 참여 정보 삭제", (f) => f.remove("participants/room_joiner")],
  ["방 삭제", (f) => f.remove("rooms/room")],
  ["방 이름 누락", (f) => f.put("rooms/room", { bookId: "book" })],
  ["잘못된 책 ID", (f) => f.put("rooms/room", { bookId: "../book", name: "지빈이네" })],
  ["입장자 프로필 삭제", (f) => f.remove("users/joiner")],
  ["입장자 닉네임 누락", (f) => f.put("users/joiner", {})],
  ["수신자 프로필 삭제", (f) => f.remove("users/reader")],
  ["수신자 참여 정보 삭제", (f) => f.remove("participants/room_reader")],
]) {
  test(`${name}: 알림 생성·발송 제외`, async () => {
    const f = fixture();
    f.addMember("reader", { fid: fidA });
    const event = f.enter();
    mutate(f);
    await f.handle(event);
    assert.equal(f.inbox("reader").length, 0);
    assert.equal(f.sent.length, 0);
  });
}

test("잘못된 문서 ID·필드·생성 시각의 이벤트는 처리하지 않음", async () => {
  const f = fixture();
  f.addMember("reader", { fid: fidA });
  const event = f.enter();
  for (const invalid of [
    {}, { params: { participantId: "wrong" }, data: event.data },
    { ...event, data: { ...event.data, createTime: undefined } },
    { ...event, data: { ...event.data, createTime: timestamp(10, -1) } },
    { ...event, data: { ...event.data, data: () => ({ ...event.data.data(), id: "wrong" }) } },
    { ...event, data: { ...event.data, data: () => ({ ...event.data.data(), roomId: "a/b" }) } },
  ]) await f.handle(invalid);
  assert.equal(f.inbox("reader").length, 0);
  assert.equal(f.sent.length, 0);
});

test("한 기기 일시 오류가 다른 기기·수신자를 막지 않고 실패한 기기만 재시도", async () => {
  const f = fixture();
  f.addMember("reader", { fid: fidA });
  f.addDevice("reader", fidB);
  f.addMember("mate", { fid: fidC });
  const event = f.enter();
  f.fail(fidA, "messaging/server-unavailable");
  await assert.rejects(f.handle(event), /room-join-push-retry-required/);
  assert.equal(f.inbox("reader").length, 1);
  assert.equal(f.inbox("mate").length, 1);
  assert.deepEqual(f.sent.map((message) => message.token).sort(), [fidB, fidC]);
  f.fail(fidA, undefined);
  await f.handle(event);
  assert.deepEqual(f.sent.map((message) => message.token).sort(), [fidA, fidB, fidC]);
  assert.equal(f.attempts.filter((message) => message.token === fidA).length, 2);
});

test("처리 중인 기기의 lease 만료 후 전송을 회수", async () => {
  const f = fixture();
  f.addMember("reader", { fid: fidA });
  const event = f.enter();
  f.fail(fidA, "messaging/server-unavailable");
  await assert.rejects(f.handle(event));
  const [path, delivery] = f.deliveries()[0];
  f.put(path, { ...delivery, status: "sending", leaseUntil: 2000 });
  f.fail(fidA, undefined);
  await assert.rejects(f.handle(event));
  f.advance(2000);
  await f.handle(event);
  assert.equal(f.sent.length, 1);
  assert.equal(f.records.get(path).status, "sent");
});

test("유효하지 않은 기기는 정리하고 홈 알림은 유지", async () => {
  const f = fixture();
  f.addMember("reader", { fid: fidA });
  f.fail(fidA, "messaging/registration-token-not-registered");
  await f.handle(f.enter());
  assert.equal(f.records.has(`pushDevices/${digest(fidA)}`), false);
  assert.equal(f.inbox("reader").length, 1);
  assert.equal(f.deliveries()[0][1].status, "invalid");
});

test("무효 기기를 정리할 때 다른 계정으로 바뀐 등록은 보존", async () => {
  const f = fixture();
  f.addMember("reader", { fid: fidA });
  f.setBeforeSend(() => f.addDevice("newAccount", fidA));
  f.fail(fidA, "messaging/invalid-registration-token");
  await f.handle(f.enter());
  assert.equal(f.records.get(`pushDevices/${digest(fidA)}`).userId, "newAccount");
});

test("영구 payload 오류는 재시도하지 않고 기기 등록을 보존", async () => {
  const f = fixture();
  f.addMember("reader", { fid: fidA });
  const event = f.enter();
  f.fail(fidA, "messaging/invalid-argument");
  await f.handle(event);
  f.fail(fidA, undefined);
  await f.handle(event);
  assert.equal(f.attempts.length, 1);
  assert.equal(f.records.has(`pushDevices/${digest(fidA)}`), true);
  assert.equal(f.deliveries()[0][1].status, "failed");
});

for (const [name, mutate] of [
  ["수신 설정 해제", (f) => f.put("users/reader", { isNotificationEnabled: false })],
  ["기기 계정 변경", (f) => f.addDevice("otherAccount", fidA)],
  ["수신자 탈퇴", (f) => f.remove("participants/room_reader")],
  ["수신자 재입장", (f) => { f.remove("participants/room_reader"); f.addMember("reader", { createdAt: timestamp(11) }); }],
  ["입장자 탈퇴", (f) => f.remove("participants/room_joiner")],
  ["입장자 재입장", (f) => f.enter("joiner", timestamp(11))],
  ["방 삭제", (f) => f.remove("rooms/room")],
  ["알림 읽기", (f) => { const [path, value] = f.inbox("reader")[0]; f.put(path, { ...value, isRead: true }); }],
]) {
  test(`알림 저장 직후 ${name}: 오래된 푸시는 발송하지 않음`, async () => {
    const f = fixture();
    f.addMember("reader", { fid: fidA });
    f.setAfterCommit((paths) => {
      if (paths.some((path) => path.startsWith("users/reader/notifications/"))) {
        f.setAfterCommit(undefined);
        mutate(f);
      }
    });
    await f.handle(f.enter());
    assert.equal(f.sent.length, 0);
  });
}

test("기존 탈퇴 정리 함수는 방 입장 알림도 삭제하고 재입장 후 새 알림은 유지", async () => {
  const f = fixture();
  f.addMember("reader");
  await f.handle(f.enter("first", timestamp(10)));
  const [oldPath] = f.inbox("reader")[0];
  f.remove("participants/room_reader");
  f.addMember("reader", { createdAt: timestamp(20) });
  await f.handle(f.enter("second", timestamp(30)));
  const newPath = f.inbox("reader").find(([path]) => path !== oldPath)[0];
  await f.cleanup({ time: new Date(15000).toISOString(), data: { data: () => ({ roomId: "room", userId: "reader" }) } });
  assert.equal(f.records.has(oldPath), false);
  assert.equal(f.records.has(newPath), true);
});
