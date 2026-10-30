const { test } = require("node:test");
const assert = require("node:assert/strict");
const { createReportRetentionHandler, expireAt, RETENTION_MS } = require("./retention");

const DAY_MS = 24 * 60 * 60 * 1000;

function fixture(records) {
  const doc = (path) => ({
    path,
    get: async () => ({ exists: records.has(path), get: (key) => records.get(path)?.[key] }),
  });
  const db = {
    collection: (name) => ({ doc: (id) => doc(`${name}/${id}`) }),
    runTransaction: async (action) => {
      const writes = [];
      await action({
        get: (ref) => ref.get(),
        update: (ref, changes) => writes.push(() => records.set(ref.path, { ...records.get(ref.path), ...changes })),
      });
      writes.forEach((write) => write());
    },
  };
  return createReportRetentionHandler({ db, now: () => 5_000 });
}

test("보관 기간은 알림·신고·발송 이력 모두 30일", () => {
  assert.deepEqual(RETENTION_MS, { notifications: 30 * DAY_MS, reports: 30 * DAY_MS, pushDeliveries: 30 * DAY_MS });
  assert.deepEqual(expireAt("reports", 1_000), new Date(1_000 + 30 * DAY_MS));
});

test("신고가 접수되면 서버 생성 시각 기준 30일 뒤 expireAt을 기록한다", async () => {
  const records = new Map([["reports/r1", { reporterId: "me" }]]);
  await fixture(records)({ params: { reportId: "r1" }, data: { createTime: { toMillis: () => 2_000 } } });
  assert.deepEqual(records.get("reports/r1").expireAt, new Date(2_000 + 30 * DAY_MS));
});

test("이미 expireAt이 있거나 신고가 지워졌으면 건드리지 않는다", async () => {
  const fixed = new Date(1);
  const records = new Map([["reports/r1", { expireAt: fixed }]]);
  const handle = fixture(records);
  await handle({ params: { reportId: "r1" }, data: { createTime: { toMillis: () => 2_000 } } });
  await handle({ params: { reportId: "gone" }, data: { createTime: { toMillis: () => 2_000 } } });
  assert.equal(records.get("reports/r1").expireAt, fixed);
  assert.equal(records.has("reports/gone"), false);
});
