const { test } = require("node:test");
const assert = require("node:assert/strict");
const { createHash } = require("node:crypto");
const { createDiscussionCommentHandler, createDeletedDiscussionCommentHandler } = require("./discussionCommentNotifications");

const notificationPath = (userId, commentId = "new") =>
  `users/${userId}/notifications/discussion-comment-${createHash("sha256").update(commentId).digest("hex")}`;

function fixture() {
  const records = new Map();
  let beforeTransaction;
  const doc = (path) => ({ path, id: path.split("/").at(-1),
    get: async () => snapshot(path), collection: (name) => query(`${path}/${name}`),
  });
  const snapshot = (path) => {
    const value = records.has(path) ? structuredClone(records.get(path)) : undefined;
    return { exists: value !== undefined, id: path.split("/").at(-1), ref: doc(path),
      createTime: value?._createdAt ?? 0, get: (key) => value?.[key], data: () => value };
  };
  const query = (name, filters = []) => ({
    doc: (id) => doc(`${name}/${id}`),
    where: (key, operator, value) => {
      assert.equal(operator, "==");
      return query(name, [...filters, [key, value]]);
    },
    get: async () => ({ docs: [...records.keys()].filter((path) =>
      path.startsWith(`${name}/`) && path.split("/").length === name.split("/").length + 1 &&
      filters.every(([key, value]) => records.get(path)[key] === value)).map(snapshot) }),
  });
  const db = { collection: query, runTransaction: async (action) => {
    await beforeTransaction?.();
    const writes = [];
    const result = await action({ get: (ref) => ref.get(),
      set: (ref, value) => writes.push(() => records.set(ref.path, value)),
      delete: (ref) => writes.push(() => records.delete(ref.path)) });
    writes.forEach((write) => write());
    return result;
  } };
  const put = (path, value) => records.set(path, value);
  const member = (userId, enabled = true) => {
    put(`users/${userId}`, { nickname: userId, isNotificationEnabled: enabled });
    put(`participants/room_${userId}`, { roomId: "room", userId });
  };
  const comment = (id, authorId, createdAt = 1000, roomId = "room", discussionId = "discussion") => {
    const value = { id, authorId, roomId, discussionId, text: `${authorId}의 댓글`, createdAt };
    put(`discussionComments/${id}`, value);
    return { params: { commentId: id }, data: { data: () => value } };
  };
  member("owner"); member("sender"); member("reader"); member("idle");
  put("rooms/room", { bookId: "book", name: "함께 읽기" });
  put("books/book", { title: "광염 소나타" });
  put("discussions/discussion", { id: "discussion", roomId: "room", bookId: "book", authorId: "owner", page: 12, isDeleting: false });
  const handler = createDiscussionCommentHandler({ db });
  const deletedHandler = createDeletedDiscussionCommentHandler({ db });
  return { records, put, member, comment, handler, deletedHandler, setBeforeTransaction: (value) => { beforeTransaction = value; } };
}

test("남의 새 댓글: 내 대화 작성자와 이전 댓글 작성자에게만 각각 한 건 저장", async () => {
  const f = fixture();
  f.comment("previous", "reader", 500);
  f.comment("anotherPrevious", "reader", 600);
  await f.handler(f.comment("new", "sender"));
  const own = f.records.get(notificationPath("owner"));
  const participated = f.records.get(notificationPath("reader"));
  assert.equal(own.kind, "commentOnOwnDiscussion");
  assert.equal(participated.kind, "commentOnParticipatedDiscussion");
  for (const value of [own, participated]) {
    assert.equal(value.preview, "sender의 댓글");
    assert.equal(value.authorName, "sender");
    assert.equal(value.roomName, "함께 읽기");
    assert.equal(value.bookTitle, "광염 소나타");
    assert.equal(value.page, 12);
    assert.equal(value.createdAt, 1000);
    assert.equal(value.isRead, false);
    assert.equal(value.commentId, "new");
  }
  assert.equal(f.records.has(notificationPath("sender")), false);
  assert.equal(f.records.has(notificationPath("idle")), false);
  assert.equal([...f.records.keys()].filter((path) => path.includes("/notifications/")).length, 2);
  assert.equal([...f.records.keys()].some((path) => path.startsWith("push")), false);
});

test("대화 작성자가 댓글도 썼어도 알림은 한 건, 자기 댓글에는 자기 알림 없음", async () => {
  const f = fixture();
  f.comment("ownerPrevious", "owner", 500);
  await f.handler(f.comment("new", "sender"));
  assert.equal([...f.records.keys()].filter((path) => path.startsWith("users/owner/notifications/")).length, 1);
  f.comment("readerPrevious", "reader", 500);
  await f.handler(f.comment("ownerNew", "owner", 2000));
  assert.equal(f.records.has(notificationPath("owner", "ownerNew")), false);
  assert.equal(f.records.has(notificationPath("reader", "ownerNew")), true);
});

test("본인 댓글을 전부 삭제하면 이후 알림 중지, 내 대화 작성자는 계속 수신", async () => {
  const f = fixture();
  f.comment("readerPrevious", "reader", 500);
  f.comment("ownerPrevious", "owner", 500);
  f.records.delete("discussionComments/readerPrevious");
  f.records.delete("discussionComments/ownerPrevious");
  await f.handler(f.comment("new", "sender"));
  assert.equal(f.records.has(notificationPath("reader")), false);
  assert.equal(f.records.has(notificationPath("owner")), true);
});

test("내 이전 댓글이 하나라도 남아 있으면 이후 알림 수신, 다시 댓글을 달면 재개", async () => {
  const f = fixture();
  f.comment("readerPrevious", "reader", 500);
  f.comment("readerOther", "reader", 600);
  f.records.delete("discussionComments/readerPrevious");
  await f.handler(f.comment("new", "sender"));
  assert.equal(f.records.has(notificationPath("reader")), true);
  f.records.delete("discussionComments/readerOther");
  await f.handler(f.comment("between", "sender", 2000));
  assert.equal(f.records.has(notificationPath("reader", "between")), false);
  f.comment("return", "reader", 3000);
  await f.handler(f.comment("after", "sender", 4000));
  assert.equal(f.records.has(notificationPath("reader", "after")), true);
});

test("내 댓글보다 이전 또는 같은 시각의 댓글은 늦게 처리돼도 참여 알림을 만들지 않음", async () => {
  const f = fixture();
  f.comment("equal", "reader", 1000);
  f.comment("later", "reader", 2000);
  await f.handler(f.comment("new", "sender", 1000));
  assert.equal(f.records.has(notificationPath("reader")), false);
  assert.equal(f.records.has(notificationPath("owner")), true);
});

test("Firestore Timestamp의 나노초 순서도 비교", async () => {
  const f = fixture();
  f.comment("earlier", "reader", { seconds: 1000, nanoseconds: 100 });
  await f.handler(f.comment("new", "sender", { seconds: 1000, nanoseconds: 200 }));
  assert.equal(f.records.has(notificationPath("reader")), true);
});

test("알림·푸시 설정을 껐고 기기 등록이 없어도 홈에는 저장", async () => {
  const f = fixture();
  f.member("owner", false); f.member("reader", false);
  f.comment("previous", "reader", 500);
  await f.handler(f.comment("new", "sender"));
  assert.equal(f.records.has(notificationPath("owner")), true);
  assert.equal(f.records.has(notificationPath("reader")), true);
});

test("같은 댓글 이벤트 중복 처리 시 한 건만 유지하고 읽음 상태 보존", async () => {
  const f = fixture();
  const event = f.comment("new", "sender");
  await f.handler(event);
  f.records.get(notificationPath("owner")).isRead = true;
  await f.handler(event);
  assert.equal(f.records.get(notificationPath("owner")).isRead, true);
  assert.equal([...f.records.keys()].filter((path) => path.includes("/notifications/")).length, 1);
});

test("다른 방·대화의 댓글은 참여 조건에 포함하지 않음", async () => {
  const f = fixture();
  f.comment("wrongRoom", "reader", 500, "other");
  f.comment("wrongDiscussion", "idle", 500, "room", "other");
  await f.handler(f.comment("new", "sender"));
  assert.equal(f.records.has(notificationPath("reader")), false);
  assert.equal(f.records.has(notificationPath("idle")), false);
});

test("방을 나갔거나 댓글 이후 재입장한 사람에게는 기록하지 않음", async () => {
  const f = fixture();
  f.comment("previous", "reader", 500);
  f.records.delete("participants/room_reader");
  f.records.delete("participants/room_owner");
  await f.handler(f.comment("new", "sender"));
  assert.equal(f.records.has(notificationPath("reader")), false);
  assert.equal(f.records.has(notificationPath("owner")), false);
  f.put("participants/room_reader", { roomId: "room", userId: "reader", _createdAt: 2000 });
  await f.handler(f.comment("oldEvent", "sender", 1000));
  assert.equal(f.records.has(notificationPath("reader", "oldEvent")), false);
});

for (const [name, mutate] of [
  ["대화 삭제", (f) => f.records.delete("discussions/discussion")],
  ["대화 삭제 중", (f) => { f.records.get("discussions/discussion").isDeleting = true; }],
  ["원본 댓글 삭제", (f) => f.records.delete("discussionComments/new")],
  ["댓글 작성자 방 탈퇴", (f) => f.records.delete("participants/room_sender")],
  ["방 책 불일치", (f) => { f.records.get("rooms/room").bookId = "other"; }],
]) {
  test(`${name}: 알림 생성하지 않음`, async () => {
    const f = fixture();
    const event = f.comment("new", "sender");
    mutate(f);
    await f.handler(event);
    assert.equal(f.records.has(notificationPath("owner")), false);
  });
}

test("대상 조회 후 내 댓글이 전부 삭제돼도 저장 직전에 조건을 다시 확인", async () => {
  const f = fixture();
  f.comment("previous", "reader", 500);
  f.setBeforeTransaction(() => f.records.delete("discussionComments/previous"));
  await f.handler(f.comment("new", "sender"));
  assert.equal(f.records.has(notificationPath("reader")), false);
  assert.equal(f.records.has(notificationPath("owner")), true);
});

test("댓글 삭제: 그 댓글로 발생한 모든 수신자의 홈 알림만 정리", async () => {
  const f = fixture();
  f.comment("previous", "reader", 500);
  const removed = f.comment("new", "sender", 1000);
  await f.handler(removed);
  await f.handler(f.comment("another", "sender", 2000));
  const otherPath = notificationPath("owner", "another");
  const other = structuredClone(f.records.get(otherPath));
  const createdPath = "users/owner/notifications/discussion-created-keep";
  f.put(createdPath, { kind: "discussionCreated", discussionId: "discussion" });
  f.records.delete("discussionComments/new");
  await f.deletedHandler(removed);
  assert.equal(f.records.has(notificationPath("owner")), false);
  assert.equal(f.records.has(notificationPath("reader")), false);
  assert.deepEqual(f.records.get(otherPath), other);
  assert.equal(f.records.has(createdPath), true);
  assert.equal(f.records.has("discussionComments/another"), true);
  assert.equal(f.records.has("discussions/discussion"), true);
});

test("댓글 삭제: 읽은 알림도 정리하고 중복 이벤트는 안전하게 무시", async () => {
  const f = fixture();
  const event = f.comment("new", "sender");
  await f.handler(event);
  f.records.get(notificationPath("owner")).isRead = true;
  f.records.delete("discussionComments/new");
  await f.deletedHandler(event);
  await f.deletedHandler(event);
  assert.equal(f.records.has(notificationPath("owner")), false);
});

test("댓글 삭제 후 늦게 실행된 생성 이벤트가 홈 알림을 되살리지 않음", async () => {
  const f = fixture();
  const event = f.comment("new", "sender");
  await f.handler(event);
  f.records.delete("discussionComments/new");
  await f.deletedHandler(event);
  await f.handler(event);
  assert.equal(f.records.has(notificationPath("owner")), false);
});

test("대화도 함께 삭제된 경우 댓글 알림 정리는 부모 문서 없이 동작", async () => {
  const f = fixture();
  const event = f.comment("new", "sender");
  await f.handler(event);
  f.records.delete("discussionComments/new");
  f.records.delete("discussions/discussion");
  await f.deletedHandler(event);
  assert.equal(f.records.has(notificationPath("owner")), false);
});

for (const [name, changed] of [
  ["다른 댓글", {commentId:"other"}], ["다른 대화", {discussionId:"other"}],
  ["다른 방", {roomId:"other"}], ["다른 작성자", {authorId:"other"}],
  ["다른 수신자", {recipientId:"other"}], ["대화 생성 알림", {kind:"discussionCreated"}],
  ["같은 ID를 재사용한 새 댓글", {createdAt:2000}],
]) test(`댓글 삭제: ${name}의 알림은 지우지 않음`, async () => {
  const f = fixture();
  const event = f.comment("new", "sender");
  await f.handler(event);
  Object.assign(f.records.get(notificationPath("owner")), changed);
  f.records.delete("discussionComments/new");
  await f.deletedHandler(event);
  assert.equal(f.records.has(notificationPath("owner")), true);
});

test("댓글 삭제: 같은 초 안에서 생성 시각의 나노초도 구분", async () => {
  const f = fixture();
  const event = f.comment("new", "sender", {seconds:1,nanoseconds:100});
  await f.handler(event);
  f.records.get(notificationPath("owner")).createdAt = {seconds:1,nanoseconds:200};
  f.records.delete("discussionComments/new");
  await f.deletedHandler(event);
  assert.equal(f.records.has(notificationPath("owner")), true);
});

test("댓글 삭제: 이미 알림이 없거나 잘못된 이벤트여도 다른 데이터는 보존", async () => {
  const f = fixture();
  await f.deletedHandler(f.comment("new", "sender"));
  const before = structuredClone([...f.records]);
  for (const event of [null, {}, {params:{commentId:"bad/id"},data:{data:()=>({})}}]) {
    if (event) await f.deletedHandler(event);
  }
  assert.deepEqual([...f.records], before);
});
