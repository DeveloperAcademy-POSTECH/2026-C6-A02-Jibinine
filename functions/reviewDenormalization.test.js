const { test } = require("node:test");
const assert = require("node:assert/strict");
const { createReviewDenormalizationHandlers } = require("./reviewDenormalization");

// 실제 Firestore에 연결하지 않는 메모리 저장소. 컬렉션 조회(==)와 문서 get/update만 흉내 낸다.
function fixture() {
  const records = new Map();
  const updates = [];
  const snapshot = (path) => {
    const value = records.get(path);
    return { ref: doc(path), exists: value !== undefined, data: () => value, get: (key) => value?.[key] };
  };
  const doc = (path) => ({
    path,
    get: async () => snapshot(path),
    update: async (changes) => {
      assert.ok(records.has(path), `없는 문서 update: ${path}`);
      updates.push(path);
      records.set(path, { ...records.get(path), ...changes });
    },
  });
  const query = (name, filters = []) => ({
    doc: (id) => doc(`${name}/${id}`),
    where: (key, operator, value) => {
      assert.equal(operator, "==");
      return query(name, [...filters, [key, value]]);
    },
    get: async () => ({ docs: [...records.keys()].filter((key) =>
      key.startsWith(`${name}/`) && filters.every(([field, value]) => records.get(key)[field] === value)
    ).map(snapshot) }),
  });
  const handlers = createReviewDenormalizationHandlers({ db: { collection: (name) => query(name) } });
  const change = (before, after) => ({
    before: before && { data: () => before }, after: after && { data: () => after },
  });
  return { records, updates, handlers, change, put: (path, value) => records.set(path, value) };
}

test("닉네임을 바꾸면 내 리뷰의 authorNickname만 새 닉네임으로 바뀐다", async () => {
  const f = fixture();
  f.put("users/me", { nickname: "새이름" });
  f.put("reviews/r1", { userId: "me", bookId: "b1", rating: 4, authorNickname: "옛이름" });
  f.put("reviews/r2", { userId: "me", bookId: "b2", rating: 3 });
  f.put("reviews/r3", { userId: "you", bookId: "b1", rating: 5, authorNickname: "너" });

  await f.handlers.userUpdated({
    params: { userId: "me" }, data: f.change({ nickname: "옛이름" }, { nickname: "새이름" }),
  });

  assert.equal(f.records.get("reviews/r1").authorNickname, "새이름");
  assert.equal(f.records.get("reviews/r2").authorNickname, "새이름");
  assert.equal(f.records.get("reviews/r3").authorNickname, "너");
});

test("이벤트 순서가 뒤바뀌어도 지금 저장된 닉네임으로 맞춘다", async () => {
  const f = fixture();
  f.put("users/me", { nickname: "최신" });
  f.put("reviews/r1", { userId: "me", bookId: "b1", rating: 4, authorNickname: "최신" });

  // 늦게 도착한 예전 변경 이벤트
  await f.handlers.userUpdated({
    params: { userId: "me" }, data: f.change({ nickname: "처음" }, { nickname: "중간" }),
  });

  assert.equal(f.records.get("reviews/r1").authorNickname, "최신");
  assert.deepEqual(f.updates, []);
});

test("닉네임이 그대로면 리뷰를 건드리지 않는다", async () => {
  const f = fixture();
  f.put("users/me", { nickname: "그대로", isNotificationEnabled: false });
  f.put("reviews/r1", { userId: "me", bookId: "b1", rating: 4 });

  await f.handlers.userUpdated({
    params: { userId: "me" },
    data: f.change({ nickname: "그대로", isNotificationEnabled: true }, { nickname: "그대로", isNotificationEnabled: false }),
  });

  assert.deepEqual(f.updates, []);
});

test("리뷰를 쓰면 그 책의 별점 합계와 리뷰 수를 다시 계산한다", async () => {
  const f = fixture();
  f.put("books/b1", { title: "책" });
  f.put("reviews/r1", { userId: "me", bookId: "b1", rating: 4.5 });
  f.put("reviews/r2", { userId: "you", bookId: "b1", rating: 3 });
  f.put("reviews/r3", { userId: "you", bookId: "b2", rating: 1 });

  await f.handlers.reviewWritten({ data: f.change(undefined, { bookId: "b1", rating: 3 }) });

  assert.equal(f.records.get("books/b1").ratingSum, 7.5);
  assert.equal(f.records.get("books/b1").reviewCount, 2);
});

test("리뷰를 지우면 남은 리뷰로 다시 계산하고, 마지막 리뷰면 0이 된다", async () => {
  const f = fixture();
  f.put("books/b1", { title: "책", ratingSum: 4, reviewCount: 1 });

  await f.handlers.reviewWritten({ data: f.change({ bookId: "b1", rating: 4 }, undefined) });

  assert.equal(f.records.get("books/b1").ratingSum, 0);
  assert.equal(f.records.get("books/b1").reviewCount, 0);
});

test("같은 이벤트가 두 번 와도 결과가 같다", async () => {
  const f = fixture();
  f.put("books/b1", { title: "책" });
  f.put("reviews/r1", { userId: "me", bookId: "b1", rating: 5 });
  const event = { data: f.change(undefined, { bookId: "b1", rating: 5 }) };

  await f.handlers.reviewWritten(event);
  await f.handlers.reviewWritten(event);

  assert.equal(f.records.get("books/b1").ratingSum, 5);
  assert.equal(f.records.get("books/b1").reviewCount, 1);
});

test("닉네임만 바뀐 리뷰는 별점을 다시 계산하지 않는다", async () => {
  const f = fixture();
  f.put("books/b1", { title: "책" });

  await f.handlers.reviewWritten({
    data: f.change(
      { bookId: "b1", rating: 4, authorNickname: "옛이름" },
      { bookId: "b1", rating: 4, authorNickname: "새이름" }
    ),
  });

  assert.deepEqual(f.updates, []);
});

test("범위를 벗어난 별점은 빼고, 지워진 책 문서는 새로 만들지 않는다", async () => {
  const f = fixture();
  f.put("books/b1", { title: "책" });
  f.put("reviews/r1", { userId: "me", bookId: "b1", rating: 4 });
  f.put("reviews/r2", { userId: "you", bookId: "b1", rating: 9 });
  f.put("reviews/r3", { userId: "you", bookId: "gone", rating: 3 });

  await f.handlers.reviewWritten({ data: f.change(undefined, { bookId: "b1", rating: 4 }) });
  await f.handlers.reviewWritten({ data: f.change(undefined, { bookId: "gone", rating: 3 }) });

  assert.equal(f.records.get("books/b1").ratingSum, 4);
  assert.equal(f.records.get("books/b1").reviewCount, 1);
  assert.equal(f.records.has("books/gone"), false);
});
