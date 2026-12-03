const { test, beforeEach, describe } = require("node:test");
const assert = require("node:assert");
const { db, clearFirestore, skip } = require("./helpers");
const { consumeQuota, COMPUTE_LEG_LIMITS } = require("../rate_limit");

const HOUR = 60 * 60 * 1000;
const t0 = Date.UTC(2026, 10, 19, 0, 0, 0);
const call = (key, now) => consumeQuota(db(), key, COMPUTE_LEG_LIMITS, now);

describe("#10 computeLeg quota", { skip }, () => {
  beforeEach(clearFirestore);

  test("30 calls an hour, then refused with a wait time", async () => {
    for (let i = 0; i < 30; i++) {
      assert.strictEqual((await call("computeLeg_alice", t0 + i)).allowed, true);
    }
    const refused = await call("computeLeg_alice", t0 + 10 * 60 * 1000);
    assert.strictEqual(refused.allowed, false);
    assert.strictEqual(refused.retryAfterMs, 50 * 60 * 1000);
  });

  test("refused calls are not counted, and the hour resets", async () => {
    for (let i = 0; i < 30; i++) await call("computeLeg_alice", t0);
    for (let i = 0; i < 5; i++) await call("computeLeg_alice", t0 + 1000);
    const saved = (await db().doc("rate_limits/computeLeg_alice").get()).data();
    assert.strictEqual(saved.hour.count, 30);
    assert.strictEqual((await call("computeLeg_alice", t0 + HOUR)).allowed, true);
  });

  test("100 a day even when spread across hours", async () => {
    for (let h = 0; h < 4; h++) {
      for (let i = 0; i < 25; i++) {
        assert.strictEqual((await call("computeLeg_alice", t0 + h * HOUR)).allowed, true);
      }
    }
    const refused = await call("computeLeg_alice", t0 + 5 * HOUR);
    assert.strictEqual(refused.allowed, false);
    assert.strictEqual(refused.retryAfterMs, 19 * HOUR);
    assert.strictEqual((await call("computeLeg_alice", t0 + 24 * HOUR)).allowed, true);
  });

  test("each user has their own quota", async () => {
    for (let i = 0; i < 30; i++) await call("computeLeg_alice", t0);
    assert.strictEqual((await call("computeLeg_alice", t0)).allowed, false);
    assert.strictEqual((await call("computeLeg_bob", t0)).allowed, true);
  });
});
