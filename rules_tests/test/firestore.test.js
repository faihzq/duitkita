const { test, beforeEach, after, describe } = require("node:test");
const { assertFails, assertSucceeds } = require("@firebase/rules-unit-testing");
const { createEnv, seedGroups } = require("../setup");

let env;
const as = (uid) => env.authenticatedContext(uid).firestore();
const anon = () => env.unauthenticatedContext().firestore();

beforeEach(async () => {
  // Lazily: Node 20 does not await a file-level before() ahead of suites.
  env ??= await createEnv();
  await env.clearFirestore();
  await seedGroups(env);
});
after(async () => {
  await env?.cleanup();
});

const payment = (overrides = {}) => ({
  groupId: "g1",
  userId: "alice",
  userName: "Alice",
  amount: 50,
  month: 11,
  year: 2026,
  paymentMethod: "cash",
  paymentStatus: "pending",
  createdAt: new Date(),
  ...overrides,
});

describe("#1 payments: status and amount are enforced", () => {
  test("a member submits their own pending payment", async () => {
    await assertSucceeds(as("alice").collection("payments").add(payment()));
  });

  test("a member cannot self-confirm when the group needs review", async () => {
    await assertFails(
      as("alice").collection("payments").add(payment({ paymentStatus: "confirmed" }))
    );
  });

  test("a member may submit confirmed when the group auto-approves", async () => {
    await assertSucceeds(
      as("alice")
        .collection("payments")
        .add(payment({ groupId: "g2", paymentStatus: "confirmed" }))
    );
  });

  test("any other status is refused", async () => {
    await assertFails(
      as("alice").collection("payments").add(payment({ paymentStatus: "verified" }))
    );
    const noStatus = payment();
    delete noStatus.paymentStatus;
    await assertFails(as("alice").collection("payments").add(noStatus));
  });

  test("zero, negative, huge and non-numeric amounts are refused", async () => {
    for (const amount of [0, -50, 1000001, "50", null]) {
      await assertFails(as("alice").collection("payments").add(payment({ amount })));
    }
  });

  test("fractional ringgit is fine", async () => {
    await assertSucceeds(as("alice").collection("payments").add(payment({ amount: 12.5 })));
  });

  test("a member cannot submit a payment for someone else", async () => {
    await assertFails(as("alice").collection("payments").add(payment({ userId: "bob" })));
  });

  test("an outsider cannot submit into a group", async () => {
    await assertFails(
      as("mallory").collection("payments").add(payment({ userId: "mallory" }))
    );
  });

  test("an admin bulk-imports confirmed payments for members", async () => {
    const db = as("admin");
    const batch = db.batch();
    for (const userId of ["alice", "bob"]) {
      batch.set(
        db.collection("payments").doc(),
        payment({ userId, paymentStatus: "confirmed", bulkImport: true })
      );
    }
    await assertSucceeds(batch.commit());
  });

  test("the app's submit batch (payments + own stats) still goes through", async () => {
    const db = as("alice");
    const batch = db.batch();
    batch.set(db.collection("payments").doc(), payment());
    batch.set(db.collection("payments").doc(), payment({ month: 12 }));
    batch.update(db.doc("groups/g1/members/alice"), { totalPaid: 100, paymentCount: 2 });
    await assertSucceeds(batch.commit());
  });

  test("the legacy group subcollection follows the same rule", async () => {
    const col = as("alice").collection("groups/g1/payments");
    await assertSucceeds(col.add(payment()));
    await assertFails(col.add(payment({ paymentStatus: "confirmed" })));
    await assertFails(col.add(payment({ amount: -1 })));
  });

  test("only an admin can confirm afterwards", async () => {
    const ref = as("alice").collection("payments").doc("p1");
    await assertSucceeds(ref.set(payment()));
    await assertFails(ref.update({ paymentStatus: "confirmed" }));
    await assertSucceeds(as("admin").doc("payments/p1").update({ paymentStatus: "confirmed" }));
  });
});

const expense = (overrides = {}) => ({
  groupId: "g1",
  requestedBy: "alice",
  requestedByName: "Alice",
  title: "Durian",
  amount: 80,
  status: "pending",
  createdAt: new Date(),
  ...overrides,
});

describe("#1 expenses: status and amount are enforced", () => {
  test("a member requests a pending expense", async () => {
    await assertSucceeds(as("alice").collection("expenses").add(expense()));
  });

  test("a member cannot self-approve when the group needs review", async () => {
    await assertFails(
      as("alice").collection("expenses").add(expense({ status: "approved" }))
    );
  });

  test("approved is allowed when the group auto-approves", async () => {
    await assertSucceeds(
      as("alice").collection("expenses").add(expense({ groupId: "g2", status: "approved" }))
    );
  });

  test("an admin may record an expense already approved", async () => {
    await assertSucceeds(
      as("admin")
        .collection("expenses")
        .add(expense({ requestedBy: "admin", status: "approved" }))
    );
  });

  test("bad amounts and statuses are refused", async () => {
    await assertFails(as("alice").collection("expenses").add(expense({ amount: -80 })));
    await assertFails(as("alice").collection("expenses").add(expense({ amount: "80" })));
    await assertFails(as("alice").collection("expenses").add(expense({ status: "paid" })));
  });
});

describe("#3 profiles: private users, public mirror", () => {
  beforeEach(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await db.doc("users/alice").set({
        name: "Alice",
        email: "alice@example.com",
        phoneNumber: "+60123456789",
        fcmTokens: ["token-a"],
      });
      await db.doc("public_profiles/alice").set({ name: "Alice", username: "alice" });
    });
  });

  test("you can read and write your own profile", async () => {
    await assertSucceeds(as("alice").doc("users/alice").get());
    await assertSucceeds(as("alice").doc("users/alice").update({ name: "Alice A" }));
  });

  test("nobody else can read your private profile", async () => {
    await assertFails(as("bob").doc("users/alice").get());
    await assertFails(as("mallory").doc("users/alice").get());
    await assertFails(anon().doc("users/alice").get());
  });

  test("the users collection cannot be listed or searched", async () => {
    await assertFails(as("mallory").collection("users").get());
    await assertFails(
      as("mallory").collection("users").where("email", "==", "alice@example.com").get()
    );
  });

  test("anyone signed in can read a public profile", async () => {
    await assertSucceeds(as("bob").doc("public_profiles/alice").get());
    await assertSucceeds(as("bob").collection("public_profiles").get());
    await assertFails(anon().doc("public_profiles/alice").get());
  });

  test("public profiles are written by the server only", async () => {
    await assertFails(
      as("alice").doc("public_profiles/alice").set({ name: "Alice", email: "alice@example.com" })
    );
    await assertFails(as("mallory").doc("public_profiles/alice").set({ name: "Hacked" }));
    await assertFails(as("alice").doc("public_profiles/alice").delete());
  });
});
