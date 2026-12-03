// Membership by invitation (#9), the creator's ownership (#7) and leaving
// (#8), for groups and trips. Writes mirror GroupService / TripService.
const { test, beforeEach, after, describe } = require("node:test");
const { assertFails, assertSucceeds } = require("@firebase/rules-unit-testing");
const firebase = require("firebase/compat/app");
require("firebase/compat/firestore");
const { createEnv, seedGroups } = require("../setup");

const FV = firebase.firestore.FieldValue;
let env;
const as = (uid) => env.authenticatedContext(uid).firestore();

const invite = (name, by = "admin") => ({
  name,
  invitedBy: by,
  invitedByName: by,
  invitedAt: new Date(),
});

beforeEach(async () => {
  // Lazily: Node 20 does not await a file-level before() ahead of suites.
  env ??= await createEnv();
  await env.clearFirestore();
  await seedGroups(env);
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    // carol is invited to g1; mallory is a stranger.
    await db.doc("groups/g1").update({
      memberCount: 3,
      invitedIds: ["carol"],
      invites: { carol: invite("Carol") },
    });
    await db.doc("trips/t1").set({
      name: "Langkawi",
      createdBy: "alice",
      travellerIds: ["alice", "bob"],
      travellers: [
        { userId: "alice", name: "Alice" },
        { userId: "bob", name: "Bob" },
      ],
      invitedIds: ["carol"],
      invites: { carol: invite("Carol", "alice") },
    });
  });
});
after(async () => {
  await env?.cleanup();
});

// GroupService.acceptInvite
function acceptGroup(db, uid, { row = {}, group = {} } = {}) {
  const batch = db.batch();
  batch.set(db.doc(`groups/g1/members/${uid}`), {
    userId: uid,
    userName: uid,
    isAdmin: false,
    joinedAt: new Date(),
    totalPaid: 0,
    paymentCount: 0,
    ...row,
  });
  batch.update(db.doc("groups/g1"), {
    memberIds: FV.arrayUnion(uid),
    memberCount: FV.increment(1),
    invitedIds: FV.arrayRemove(uid),
    [`invites.${uid}`]: FV.delete(),
    updatedAt: new Date(),
    ...group,
  });
  return batch.commit();
}

describe("#9 groups: nobody joins without accepting", () => {
  test("an admin cannot put someone straight into the group", async () => {
    await assertFails(
      as("admin").doc("groups/g1").update({ memberIds: FV.arrayUnion("mallory") })
    );
    await assertFails(
      as("admin").doc("groups/g1/members/mallory").set({ userId: "mallory", isAdmin: false })
    );
  });

  test("an admin invites, and can withdraw the invite", async () => {
    await assertSucceeds(
      as("admin").doc("groups/g1").update({
        invitedIds: FV.arrayUnion("dave"),
        "invites.dave": invite("Dave"),
      })
    );
    await assertSucceeds(
      as("admin").doc("groups/g1").update({
        invitedIds: FV.arrayRemove("dave"),
        "invites.dave": FV.delete(),
      })
    );
  });

  test("a plain member cannot invite", async () => {
    await assertFails(
      as("alice").doc("groups/g1").update({
        invitedIds: FV.arrayUnion("dave"),
        "invites.dave": invite("Dave", "alice"),
      })
    );
  });

  test("the invitee sees the group, but not its members or payments", async () => {
    await assertSucceeds(as("carol").doc("groups/g1").get());
    await assertSucceeds(
      as("carol").collection("groups").where("invitedIds", "array-contains", "carol").get()
    );
    await assertFails(as("carol").collection("groups/g1/members").get());
    await assertFails(as("mallory").doc("groups/g1").get());
  });

  test("the invitee accepts: own member row and the move, together", async () => {
    await assertSucceeds(acceptGroup(as("carol"), "carol"));
  });

  test("accepting cannot make you an admin or give you a balance", async () => {
    await assertFails(acceptGroup(as("carol"), "carol", { row: { isAdmin: true } }));
    await assertFails(acceptGroup(as("carol"), "carol", { row: { totalPaid: 500 } }));
  });

  test("accepting cannot bring anyone else in", async () => {
    await assertFails(
      acceptGroup(as("carol"), "carol", {
        group: { memberIds: FV.arrayUnion("carol", "mallory") },
      })
    );
  });

  test("accepting cannot touch anything else on the group", async () => {
    await assertFails(acceptGroup(as("carol"), "carol", { group: { name: "Mine now" } }));
    await assertFails(acceptGroup(as("carol"), "carol", { group: { memberCount: 99 } }));
  });

  test("someone who was not invited cannot accept", async () => {
    await assertFails(acceptGroup(as("mallory"), "mallory"));
  });

  test("the invitee can decline, but only their own invite", async () => {
    await env.withSecurityRulesDisabled((ctx) =>
      ctx.firestore().doc("groups/g1").update({
        invitedIds: ["carol", "dave"],
        "invites.dave": invite("Dave"),
      })
    );
    await assertFails(
      as("carol").doc("groups/g1").update({
        invitedIds: FV.arrayRemove("carol", "dave"),
        "invites.carol": FV.delete(),
        "invites.dave": FV.delete(),
      })
    );
    await assertSucceeds(
      as("carol").doc("groups/g1").update({
        invitedIds: FV.arrayRemove("carol"),
        "invites.carol": FV.delete(),
        updatedAt: new Date(),
      })
    );
  });

  test("a new group has only its creator; others are invited", async () => {
    const db = as("alice");
    await assertFails(
      db.doc("groups/g9").set({ name: "x", createdBy: "alice", memberIds: ["alice", "bob"] })
    );
    await assertSucceeds(
      db.doc("groups/g9").set({
        name: "x",
        createdBy: "alice",
        memberIds: ["alice"],
        memberCount: 1,
        invitedIds: ["bob"],
        invites: { bob: invite("Bob", "alice") },
      })
    );
    // The creator's own admin row, written right after.
    await assertSucceeds(
      db.doc("groups/g9/members/alice").set({ userId: "alice", isAdmin: true })
    );
    // But no row for anyone else.
    await assertFails(db.doc("groups/g9/members/bob").set({ userId: "bob", isAdmin: false }));
  });
});

describe("#7 groups: ownership stays with the creator", () => {
  test("an admin who is not the creator cannot take the group", async () => {
    await env.withSecurityRulesDisabled((ctx) =>
      ctx.firestore().doc("groups/g1/members/bob").update({ isAdmin: true })
    );
    await assertFails(as("bob").doc("groups/g1").update({ createdBy: "bob" }));
    // Everything else an admin does still works.
    await assertSucceeds(as("bob").doc("groups/g1").update({ name: "Renamed" }));
  });

  test("the creator can hand over, but only to a member", async () => {
    await assertFails(as("admin").doc("groups/g1").update({ createdBy: "mallory" }));
    await assertSucceeds(as("admin").doc("groups/g1").update({ createdBy: "alice" }));
  });

  test("account deletion: the creator leaves and hands over in one write", async () => {
    await assertSucceeds(
      as("admin").doc("groups/g1").update({
        memberIds: FV.arrayRemove("admin"),
        memberCount: 2,
        createdBy: "alice",
        updatedAt: new Date(),
      })
    );
  });
});

describe("#8 groups: leaving removes only yourself", () => {
  test("a member can leave", async () => {
    await assertSucceeds(
      as("alice").doc("groups/g1").update({
        memberIds: FV.arrayRemove("alice"),
        memberCount: FV.increment(-1),
        updatedAt: new Date(),
      })
    );
  });

  test("leaving cannot remove or add anyone else", async () => {
    await assertFails(
      as("alice").doc("groups/g1").update({ memberIds: ["admin"] })
    );
    await assertFails(
      as("alice").doc("groups/g1").update({ memberIds: ["admin", "bob", "mallory"] })
    );
  });
});

// TripService.acceptInvite
function acceptTrip(db, uid, extra = {}) {
  return db.doc("trips/t1").update({
    travellerIds: FV.arrayUnion(uid),
    travellers: FV.arrayUnion({ userId: uid, name: uid }),
    invitedIds: FV.arrayRemove(uid),
    [`invites.${uid}`]: FV.delete(),
    updatedAt: new Date(),
    ...extra,
  });
}

describe("#9 trips: nobody joins without accepting", () => {
  test("a new trip has only its organiser; others are invited", async () => {
    const db = as("alice");
    await assertFails(
      db.doc("trips/t9").set({ name: "x", createdBy: "alice", travellerIds: ["alice", "bob"] })
    );
    await assertSucceeds(
      db.doc("trips/t9").set({
        name: "x",
        createdBy: "alice",
        travellerIds: ["alice"],
        travellers: [{ userId: "alice", name: "Alice" }],
        invitedIds: ["bob"],
        invites: { bob: invite("Bob", "alice") },
      })
    );
  });

  test("the organiser cannot add a traveller, only invite one", async () => {
    await assertFails(
      as("alice").doc("trips/t1").update({ travellerIds: FV.arrayUnion("mallory") })
    );
    await assertSucceeds(
      as("alice").doc("trips/t1").update({
        invitedIds: FV.arrayUnion("dave"),
        "invites.dave": invite("Dave", "alice"),
      })
    );
  });

  test("a traveller who is not the organiser cannot invite", async () => {
    await assertFails(
      as("bob").doc("trips/t1").update({
        invitedIds: FV.arrayUnion("dave"),
        "invites.dave": invite("Dave", "bob"),
      })
    );
  });

  test("the invitee sees the trip, then accepts", async () => {
    await assertSucceeds(as("carol").doc("trips/t1").get());
    await assertFails(as("carol").collection("trips/t1/stops").get());
    await assertSucceeds(acceptTrip(as("carol"), "carol"));
  });

  test("accepting must add exactly your own traveller entry", async () => {
    await assertFails(
      as("carol").doc("trips/t1").update({
        travellerIds: FV.arrayUnion("carol"),
        invitedIds: FV.arrayRemove("carol"),
        "invites.carol": FV.delete(),
      })
    );
    await assertFails(acceptTrip(as("carol"), "carol", { name: "Hijacked" }));
    await assertFails(acceptTrip(as("mallory"), "mallory"));
  });

  test("the invitee can decline", async () => {
    await assertSucceeds(
      as("carol").doc("trips/t1").update({
        invitedIds: FV.arrayRemove("carol"),
        "invites.carol": FV.delete(),
      })
    );
  });

  test("a traveller leaves, removing only themselves", async () => {
    await assertFails(
      as("bob").doc("trips/t1").update({ travellerIds: [], travellers: [] })
    );
    await assertSucceeds(
      as("bob").doc("trips/t1").update({
        travellerIds: ["alice"],
        travellers: [{ userId: "alice", name: "Alice" }],
      })
    );
  });

  test("the organiser hands over only to someone already travelling", async () => {
    await assertFails(as("alice").doc("trips/t1").update({ createdBy: "mallory" }));
    await assertSucceeds(as("alice").doc("trips/t1").update({ createdBy: "bob" }));
  });
});
