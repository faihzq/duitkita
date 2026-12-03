const test = require("node:test");
const assert = require("node:assert");
const { newlyInvited, inviteMessage } = require("./invites");

test("only uids that were not invited before count", () => {
  assert.deepStrictEqual(
    newlyInvited({ invitedIds: ["a"] }, { invitedIds: ["a", "b", "c"] }),
    ["b", "c"]
  );
});

test("a new document invites everyone on it", () => {
  assert.deepStrictEqual(newlyInvited(undefined, { invitedIds: ["a"] }), ["a"]);
});

test("accepting, declining or cancelling notifies nobody", () => {
  assert.deepStrictEqual(newlyInvited({ invitedIds: ["a", "b"] }, { invitedIds: ["b"] }), []);
  assert.deepStrictEqual(newlyInvited({ invitedIds: ["a"] }, undefined), []);
  assert.deepStrictEqual(newlyInvited({}, { name: "x" }), []);
});

test("junk entries are ignored", () => {
  assert.deepStrictEqual(newlyInvited({}, { invitedIds: ["a", "a", 7, null] }), ["a"]);
});

test("the message names who invited and to what", () => {
  assert.deepStrictEqual(inviteMessage("trip", "Langkawi", "Aina"), {
    title: "Trip invitation",
    body: "Aina invited you to Langkawi. Open DuitKita to accept or decline.",
  });
  assert.match(inviteMessage("group", "", "").body, /^Someone invited you to a group/);
});
