const test = require("node:test");
const assert = require("node:assert");
const { publicProfileOf, samePublicProfile, emailQueryOf } = require("./public_profiles");

test("only name, handle and photo are published", () => {
  const copy = publicProfileOf({
    name: "Alice",
    username: "alice",
    profileImageUrl: "https://example.com/a.jpg",
    email: "alice@example.com",
    phoneNumber: "+60123456789",
    fcmTokens: ["t"],
    fcmToken: "t",
    showJdtMatches: true,
  });
  assert.deepStrictEqual(copy, {
    name: "Alice",
    username: "alice",
    profileImageUrl: "https://example.com/a.jpg",
  });
});

test("empty and non-string values are left out", () => {
  assert.deepStrictEqual(publicProfileOf({ name: "", username: 42 }), {});
});

test("a deleted profile has no public copy", () => {
  assert.strictEqual(publicProfileOf(undefined), null);
});

test("token-only writes do not count as a change", () => {
  const before = publicProfileOf({ name: "Alice", fcmTokens: ["a"] });
  const after = publicProfileOf({ name: "Alice", fcmTokens: ["a", "b"] });
  assert.ok(samePublicProfile(before, after));
  assert.ok(!samePublicProfile(before, publicProfileOf({ name: "Alicia" })));
  assert.ok(!samePublicProfile(null, after));
});

test("email lookups accept addresses only", () => {
  assert.strictEqual(emailQueryOf("  a@b.co "), "a@b.co");
  for (const bad of ["", "alice", "@alice", "a@b", 7, null, `${"a".repeat(320)}@b.co`]) {
    assert.strictEqual(emailQueryOf(bad), null);
  }
});
