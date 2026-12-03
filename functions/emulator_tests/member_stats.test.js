const { test, beforeEach, describe } = require("node:test");
const assert = require("node:assert");
const { db, clearFirestore, skip } = require("./helpers");
const { recomputeMemberStats, statsOf } = require("../member_stats");

const member = () => db().doc("groups/g1/members/alice");
const pay = (id, data) =>
  db().doc(`payments/${id}`).set({ groupId: "g1", userId: "alice", paymentStatus: "pending", ...data });

describe("#5 reconcile member stats from payments", { skip }, () => {
  beforeEach(async () => {
    await clearFirestore();
    await member().set({ userId: "alice", isAdmin: false, totalPaid: 0, paymentCount: 0 });
  });

  test("sums every payment of the member in that group, any status", async () => {
    await pay("p1", { amount: 50, paymentStatus: "confirmed" });
    await pay("p2", { amount: 25.5 });
    await pay("p3", { amount: 10, paymentStatus: "rejected" });
    await pay("other-user", { amount: 999, userId: "bob" });
    await pay("other-group", { amount: 999, groupId: "g2" });

    const result = await recomputeMemberStats(db(), "g1", "alice");
    assert.deepStrictEqual(result, { totalPaid: 85.5, paymentCount: 3, changed: true });
    const saved = (await member().get()).data();
    assert.strictEqual(saved.totalPaid, 85.5);
    assert.strictEqual(saved.paymentCount, 3);
    assert.strictEqual(saved.isAdmin, false); // nothing else touched
  });

  test("an inflated figure is put back to the truth", async () => {
    await pay("p1", { amount: 50 });
    await member().update({ totalPaid: 999999, paymentCount: 25 });
    await recomputeMemberStats(db(), "g1", "alice");
    const saved = (await member().get()).data();
    assert.strictEqual(saved.totalPaid, 50);
    assert.strictEqual(saved.paymentCount, 1);
  });

  test("a deleted payment comes off the total", async () => {
    await pay("p1", { amount: 50 });
    await pay("p2", { amount: 30 });
    await recomputeMemberStats(db(), "g1", "alice");
    await db().doc("payments/p2").delete();
    await recomputeMemberStats(db(), "g1", "alice");
    assert.strictEqual((await member().get()).data().totalPaid, 50);
  });

  test("matching figures are left alone, so the trigger loop stops", async () => {
    await pay("p1", { amount: 50 });
    await recomputeMemberStats(db(), "g1", "alice");
    const before = (await member().get()).updateTime;
    const result = await recomputeMemberStats(db(), "g1", "alice");
    assert.strictEqual(result.changed, false);
    assert.ok((await member().get()).updateTime.isEqual(before));
  });

  test("no member row (left the group) means nothing is written", async () => {
    await pay("p1", { amount: 50, userId: "ghost" });
    assert.strictEqual(await recomputeMemberStats(db(), "g1", "ghost"), null);
    assert.strictEqual((await db().doc("groups/g1/members/ghost").get()).exists, false);
  });

  test("missing ids are ignored", async () => {
    assert.strictEqual(await recomputeMemberStats(db(), undefined, "alice"), null);
    assert.strictEqual(await recomputeMemberStats(db(), "g1", ""), null);
  });
});

test("statsOf rounds to sen and skips junk amounts", () => {
  assert.deepStrictEqual(
    statsOf([{ amount: 0.1 }, { amount: 0.2 }, { amount: "50" }, { amount: NaN }, {}]),
    { totalPaid: 0.3, paymentCount: 2 }
  );
});
