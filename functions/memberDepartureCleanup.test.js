const { test } = require("node:test");
const assert = require("node:assert/strict");
const { createMemberDepartureHandlers } = require("./memberDepartureCleanup");

const DELETE = Symbol("deleteField");
const at = (ms) => ({ toMillis: () => ms });

// 실제 Firestore에 연결하지 않는 메모리 저장소. 필드 경로 "a.b" 삭제와 createTime만 흉내 낸다.
function fixture() {
  const records = new Map();
  const createTimes = new Map();
  let clock = 1;
  const put = (path, value, createTime = clock++) => {
    if (!records.has(path)) createTimes.set(path, createTime);
    // Timestamp 흉내(toMillis 함수)를 담기 위해 복제하지 않고 얕은 복사만 한다
    records.set(path, { ...value });
  };
  const remove = (path) => { records.delete(path); createTimes.delete(path); };
  const snapshot = (path) => {
    const value = records.get(path);
    return {
      id: path.split("/").at(-1), ref: doc(path), exists: value !== undefined,
      createTime: value === undefined ? undefined : at(createTimes.get(path)),
      data: () => value, get: (key) => value?.[key],
    };
  };
  const doc = (path) => ({
    path, get: async () => snapshot(path), delete: async () => remove(path),
    collection: (name) => query(`${path}/${name}`),
  });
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
  const update = (path, changes) => {
    const value = structuredClone(records.get(path));
    for (const [key, change] of Object.entries(changes)) {
      const [head, ...rest] = key.split(".");
      if (rest.length === 0) value[head] = change;
      else if (change === DELETE) delete value[head][rest.join(".")];
      else value[head][rest.join(".")] = change;
    }
    records.set(path, value);
  };
  const db = {
    collection: (name) => query(name),
    runTransaction: async (action) => {
      const writes = [];
      await action({
        get: (target) => target.get(),
        update: (ref, changes) => writes.push(() => update(ref.path, changes)),
      });
      writes.forEach((write) => write());
    },
  };
  const handlers = createMemberDepartureHandlers({ db, deleteField: () => DELETE });
  const addMember = (roomId, userId) => put(`participants/${roomId}_${userId}`, { id: `${roomId}_${userId}`, roomId, userId });
  const leave = async (roomId, userId, time = 10_000) => {
    const path = `participants/${roomId}_${userId}`;
    const data = records.get(path);
    remove(path);
    await handlers.participantDeleted({
      params: { participantId: `${roomId}_${userId}` }, time: new Date(time).toISOString(),
      data: { data: () => data },
    });
  };
  return { records, put, addMember, leave, handlers, has: (path) => records.has(path), get: (path) => records.get(path) };
}

test("방을 나가면 다른 사람 대화에 남은 내 투표만 지운다", async () => {
  const f = fixture();
  f.addMember("room", "me"); f.addMember("room", "you");
  f.put("discussions/d1", { roomId: "room", authorId: "you", votes: { me: "a", you: "b" } });
  f.put("discussions/other", { roomId: "other", authorId: "you", votes: { me: "a" } });
  await f.leave("room", "me");
  assert.deepEqual(f.get("discussions/d1").votes, { you: "b" });
  assert.deepEqual(f.get("discussions/other").votes, { me: "a" }, "다른 방 투표는 그대로");
});

test("방을 나가면 이 방에서 내가 한 신고와 나를 대상으로 한 신고를 지운다", async () => {
  const f = fixture();
  f.addMember("room", "me"); f.addMember("room", "you");
  f.put("reports/r1", { roomId: "room", reporterId: "me", targetAuthorId: "you", createdAt: at(1) });
  f.put("reports/r2", { roomId: "room", reporterId: "you", targetAuthorId: "me", createdAt: at(1) });
  f.put("reports/r3", { roomId: "room", reporterId: "you", targetAuthorId: "third", createdAt: at(1) });
  f.put("reports/r4", { roomId: "other", reporterId: "me", targetAuthorId: "you", createdAt: at(1) });
  await f.leave("room", "me");
  assert.equal(f.has("reports/r1"), false);
  assert.equal(f.has("reports/r2"), false);
  assert.equal(f.has("reports/r3"), true);
  assert.equal(f.has("reports/r4"), true);
});

test("방을 나가면 다른 멤버 알림함의 내 입장 알림을 지운다", async () => {
  const f = fixture();
  f.addMember("room", "me"); f.addMember("room", "you");
  f.put("users/you/notifications/join", { kind: "roomJoined", roomId: "room", authorId: "me", createdAt: at(1) });
  f.put("users/you/notifications/keep", { kind: "roomJoined", roomId: "room", authorId: "third", createdAt: at(1) });
  await f.leave("room", "me");
  assert.equal(f.has("users/you/notifications/join"), false);
  assert.equal(f.has("users/you/notifications/keep"), true);
});

test("나간 뒤에 만들어진 알림·신고는 지우지 않는다 (늦게 도착한 이벤트)", async () => {
  const f = fixture();
  f.addMember("room", "me"); f.addMember("room", "you");
  f.put("users/you/notifications/new", { kind: "roomJoined", roomId: "room", authorId: "me", createdAt: at(20_000) });
  f.put("reports/new", { roomId: "room", reporterId: "me", targetAuthorId: "you", createdAt: at(20_000) });
  await f.leave("room", "me", 10_000);
  assert.equal(f.has("users/you/notifications/new"), true);
  assert.equal(f.has("reports/new"), true);
});

test("방을 나가면 이 방의 내 발송 이력과 내 입장 알림의 발송 이력을 지운다", async () => {
  const f = fixture();
  f.addMember("room", "me"); f.addMember("room", "you");
  f.put("pushDeliveries/mine", { roomId: "room", userId: "me", updatedAt: at(1) });
  f.put("pushDeliveries/myJoin", { roomId: "room", userId: "you", participantId: "room_me", updatedAt: at(1) });
  f.put("pushDeliveries/yours", { roomId: "room", userId: "you", updatedAt: at(1) });
  await f.leave("room", "me");
  assert.equal(f.has("pushDeliveries/mine"), false);
  assert.equal(f.has("pushDeliveries/myJoin"), false);
  assert.equal(f.has("pushDeliveries/yours"), true);
});

test("방장이 나가면 남은 멤버 중 가장 먼저 들어온 사람이 방장이 된다", async () => {
  const f = fixture();
  f.put("rooms/room", { id: "room", hostId: "me" });
  f.addMember("room", "me"); f.addMember("room", "first"); f.addMember("room", "second");
  await f.leave("room", "me");
  assert.equal(f.get("rooms/room").hostId, "first");
});

test("방장이 아닌 사람이 나가면 방장은 그대로다", async () => {
  const f = fixture();
  f.put("rooms/room", { id: "room", hostId: "host" });
  f.addMember("room", "host"); f.addMember("room", "me");
  await f.leave("room", "me");
  assert.equal(f.get("rooms/room").hostId, "host");
});

test("다시 들어와 있으면 투표와 방장은 건드리지 않는다", async () => {
  const f = fixture();
  f.put("rooms/room", { id: "room", hostId: "me" });
  f.addMember("room", "me"); f.addMember("room", "you");
  f.put("discussions/d1", { roomId: "room", votes: { me: "a" } });
  const data = f.get("participants/room_me");
  await f.handlers.participantDeleted({
    params: { participantId: "room_me" }, time: new Date(10_000).toISOString(), data: { data: () => data },
  });
  assert.deepEqual(f.get("discussions/d1").votes, { me: "a" });
  assert.equal(f.get("rooms/room").hostId, "me");
});

test("탈퇴하면 내 알림함 · 푸시 기기 · 발송 이력 · 신고를 모두 지운다", async () => {
  const f = fixture();
  f.put("users/me/notifications/n1", { roomId: "room" });
  f.put("pushDevices/d1", { userId: "me" });
  f.put("pushDevices/d2", { userId: "you" });
  f.put("pushDeliveries/p1", { userId: "me" });
  f.put("reports/r1", { reporterId: "me", targetAuthorId: "you" });
  f.put("reports/r2", { reporterId: "you", targetAuthorId: "me" });
  f.put("reports/r3", { reporterId: "you", targetAuthorId: "third" });
  await f.handlers.userDeleted({ params: { userId: "me" } });
  assert.equal(f.has("users/me/notifications/n1"), false);
  assert.equal(f.has("pushDevices/d1"), false);
  assert.equal(f.has("pushDevices/d2"), true);
  assert.equal(f.has("pushDeliveries/p1"), false);
  assert.equal(f.has("reports/r1"), false);
  assert.equal(f.has("reports/r2"), false);
  assert.equal(f.has("reports/r3"), true);
});

test("탈퇴 도중 같은 계정으로 프로필을 다시 만들었으면 지우지 않는다", async () => {
  const f = fixture();
  f.put("users/me", { nickname: "me" });
  f.put("pushDevices/d1", { userId: "me" });
  await f.handlers.userDeleted({ params: { userId: "me" } });
  assert.equal(f.has("pushDevices/d1"), true);
});
