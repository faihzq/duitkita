// Rules for review findings #4 (matches), #5 (member stats), #6 (payment
// deletes) and the rate-limit store behind #10.
const { test, beforeEach, after, describe } = require("node:test");
const { assertFails, assertSucceeds } = require("@firebase/rules-unit-testing");
const { createEnv, seedGroups } = require("../setup");

let env;
const as = (uid) => env.authenticatedContext(uid).firestore();

beforeEach(async () => {
  // Lazily: Node 20 does not await a file-level before() ahead of suites.
  env ??= await createEnv();
  await env.clearFirestore();
  await seedGroups(env);
});
after(async () => {
  await env?.cleanup();
});

const seed = (path, data) =>
  env.withSecurityRulesDisabled((ctx) => ctx.firestore().doc(path).set(data));

// Exactly what MatchService.addManualMatch writes.
const manualMatch = (overrides = {}) => ({
  homeTeam: "Johor Darul Ta'zim",
  awayTeam: "Selangor",
  matchDate: new Date("2026-12-01T12:00:00Z"),
  venue: "Sultan Ibrahim Stadium",
  league: "Malaysia Super League",
  status: "NS",
  homeScore: null,
  awayScore: null,
  homeTeamLogo: null,
  awayTeamLogo: null,
  createdAt: new Date(),
  createdBy: "alice",
  ...overrides,
});

describe("#4 matches: validated, owned by whoever added them", () => {
  test("anyone signed in adds a match under their own name", async () => {
    await assertSucceeds(as("alice").collection("matches").add(manualMatch()));
    await assertSucceeds(
      as("mallory").collection("matches").add(manualMatch({ createdBy: "mallory", venue: null }))
    );
  });

  test("the adder must be the caller", async () => {
    const noOwner = manualMatch();
    delete noOwner.createdBy;
    await assertFails(as("alice").collection("matches").add(noOwner));
    await assertFails(as("alice").collection("matches").add(manualMatch({ createdBy: "bob" })));
  });

  test("scores, logos and finished status cannot be planted", async () => {
    const col = as("alice").collection("matches");
    await assertFails(col.add(manualMatch({ homeScore: 9, awayScore: 0 })));
    await assertFails(col.add(manualMatch({ homeTeamLogo: "https://evil.example/x.png" })));
    await assertFails(col.add(manualMatch({ status: "FT" })));
  });

  test("unknown fields, blank or oversized text are refused", async () => {
    const col = as("alice").collection("matches");
    await assertFails(col.add(manualMatch({ note: "hi" })));
    await assertFails(col.add(manualMatch({ homeTeam: "" })));
    await assertFails(col.add(manualMatch({ awayTeam: "x".repeat(61) })));
    await assertFails(col.add(manualMatch({ venue: "x".repeat(101) })));
    await assertFails(col.add(manualMatch({ matchDate: "tomorrow" })));
  });

  test("nobody can edit a match, not even its adder", async () => {
    await seed("matches/m1", manualMatch());
    await assertFails(as("alice").doc("matches/m1").update({ homeScore: 3 }));
    await assertFails(as("bob").doc("matches/m1").update({ venue: "Elsewhere" }));
  });

  test("only the adder can delete it", async () => {
    await seed("matches/m1", manualMatch());
    await assertFails(as("bob").doc("matches/m1").delete());
    await assertFails(as("mallory").doc("matches/m1").delete());
    await assertSucceeds(as("alice").doc("matches/m1").delete());
  });

  test("a match from before createdBy existed can no longer be deleted by anyone", async () => {
    const legacy = manualMatch();
    delete legacy.createdBy;
    await seed("matches/old", legacy);
    await assertFails(as("alice").doc("matches/old").delete());
  });

  test("anyone signed in can read matches", async () => {
    await seed("matches/m1", manualMatch());
    await assertSucceeds(as("mallory").collection("matches").get());
  });
});

describe("#5 member stats: members can only raise their own", () => {
  const alice = () => as("alice").doc("groups/g1/members/alice");

  beforeEach(async () => {
    await seed("groups/g1/members/alice", {
      userId: "alice",
      isAdmin: false,
      totalPaid: 100,
      paymentCount: 2,
    });
  });

  test("the app's increment after submitting payments goes through", async () => {
    await assertSucceeds(alice().update({ totalPaid: 150, paymentCount: 3 }));
  });

  test("a multi-month submission (up to 24 at once) goes through", async () => {
    await assertSucceeds(alice().update({ totalPaid: 700, paymentCount: 14 }));
  });

  test("stats cannot be lowered, reset or inflated without a payment count", async () => {
    await assertFails(alice().update({ totalPaid: 0, paymentCount: 0 }));
    await assertFails(alice().update({ totalPaid: 50, paymentCount: 3 }));
    await assertFails(alice().update({ totalPaid: 999999, paymentCount: 2 }));
    await assertFails(alice().update({ totalPaid: 999999 }));
  });

  test("the count cannot jump by more than one submission", async () => {
    await assertFails(alice().update({ totalPaid: 5000, paymentCount: 27 }));
  });

  test("the count must stay a whole number", async () => {
    await assertFails(alice().update({ totalPaid: 150, paymentCount: 2.5 }));
  });

  test("a member cannot touch any other field of their own row", async () => {
    await assertFails(alice().update({ isAdmin: true }));
    await assertFails(alice().update({ totalPaid: 150, paymentCount: 3, isAdmin: true }));
  });

  test("a member cannot change someone else's stats", async () => {
    await assertFails(
      as("bob").doc("groups/g1/members/alice").update({ totalPaid: 150, paymentCount: 3 })
    );
  });

  test("a row that predates the stats fields can still be incremented", async () => {
    await seed("groups/g1/members/bob", { userId: "bob", isAdmin: false });
    await assertSucceeds(
      as("bob").doc("groups/g1/members/bob").update({ totalPaid: 50, paymentCount: 1 })
    );
  });

  test("an admin can still correct stats either way", async () => {
    await assertSucceeds(
      as("admin").doc("groups/g1/members/alice").update({ totalPaid: 50, paymentCount: 1 })
    );
  });
});

describe("#6 payment deletes: confirmed payments stay on record", () => {
  const payment = (status, extra = {}) => ({
    groupId: "g1",
    userId: "alice",
    amount: 50,
    paymentStatus: status,
    ...extra,
  });

  test("the payer can withdraw a payment while it is pending", async () => {
    await seed("payments/p1", payment("pending"));
    await assertSucceeds(as("alice").doc("payments/p1").delete());
  });

  test("the payer cannot delete a confirmed or rejected payment", async () => {
    await seed("payments/p1", payment("confirmed"));
    await seed("payments/p2", payment("rejected"));
    await assertFails(as("alice").doc("payments/p1").delete());
    await assertFails(as("alice").doc("payments/p2").delete());
  });

  test("another member cannot delete it at all", async () => {
    await seed("payments/p1", payment("pending"));
    await assertFails(as("bob").doc("payments/p1").delete());
  });

  test("an admin can delete any payment (the app's delete-with-stats)", async () => {
    await seed("payments/p1", payment("confirmed"));
    await assertSucceeds(as("admin").doc("payments/p1").delete());
  });

  test("the legacy group subcollection follows the same rule", async () => {
    await seed("groups/g1/payments/p1", payment("confirmed"));
    await seed("groups/g1/payments/p2", payment("pending"));
    await assertFails(as("alice").doc("groups/g1/payments/p1").delete());
    await assertSucceeds(as("alice").doc("groups/g1/payments/p2").delete());
    await assertSucceeds(as("admin").doc("groups/g1/payments/p1").delete());
  });
});

describe("#10 rate-limit store: server only", () => {
  test("a client cannot read or reset its quota", async () => {
    await seed("rate_limits/computeLeg_alice", { hour: { start: 0, count: 30 } });
    await assertFails(as("alice").doc("rate_limits/computeLeg_alice").get());
    await assertFails(as("alice").doc("rate_limits/computeLeg_alice").set({}));
    await assertFails(as("alice").doc("rate_limits/computeLeg_alice").delete());
  });
});
