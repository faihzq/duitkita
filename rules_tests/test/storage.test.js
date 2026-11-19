const { test, beforeEach, after, describe } = require("node:test");
const { assertFails, assertSucceeds } = require("@firebase/rules-unit-testing");
const { createEnv, seedGroups } = require("../setup");

let env;
const storageAs = (uid) => env.authenticatedContext(uid).storage();
const bytes = new Uint8Array([0xff, 0xd8, 0xff, 0xe0]);
const jpeg = { contentType: "image/jpeg" };

const ALICE_RECEIPT = "receipts/g1/receipt_alice_1700000000000.jpg";

beforeEach(async () => {
  // Lazily: Node 20 does not await a file-level before() ahead of suites.
  env ??= await createEnv();
  await env.clearFirestore();
  await env.clearStorage();
  await seedGroups(env);
  await env.withSecurityRulesDisabled(async (ctx) => {
    await ctx.storage().ref(ALICE_RECEIPT).put(bytes, jpeg);
  });
});
after(async () => {
  await env?.cleanup();
});

describe("#2 receipts: members only", () => {
  test("group members can read a receipt", async () => {
    await assertSucceeds(storageAs("alice").ref(ALICE_RECEIPT).getMetadata());
    await assertSucceeds(storageAs("bob").ref(ALICE_RECEIPT).getMetadata());
    await assertSucceeds(storageAs("admin").ref(ALICE_RECEIPT).getMetadata());
  });

  test("an outsider cannot read or list a group's receipts", async () => {
    await assertFails(storageAs("mallory").ref(ALICE_RECEIPT).getMetadata());
    await assertFails(storageAs("mallory").ref(ALICE_RECEIPT).getDownloadURL());
    await assertFails(storageAs("mallory").ref("receipts/g1").listAll());
  });

  test("signed-out users cannot read", async () => {
    await assertFails(
      env.unauthenticatedContext().storage().ref(ALICE_RECEIPT).getMetadata()
    );
  });

  test("a member uploads a receipt under their own name", async () => {
    await assertSucceeds(
      storageAs("bob").ref("receipts/g1/receipt_bob_1700000000001.jpg").put(bytes, jpeg)
    );
    await assertSucceeds(
      storageAs("bob")
        .ref("receipts/g1/receipt_bob_1700000000002.pdf")
        .put(bytes, { contentType: "application/pdf" })
    );
  });

  test("a member cannot upload under someone else's name", async () => {
    await assertFails(
      storageAs("bob").ref("receipts/g1/receipt_alice_1700000000003.jpg").put(bytes, jpeg)
    );
    // A uid that merely starts the same must not match either.
    await assertFails(
      storageAs("bob").ref("receipts/g1/receipt_bobby_1700000000003.jpg").put(bytes, jpeg)
    );
  });

  test("an existing receipt cannot be overwritten", async () => {
    await assertFails(storageAs("alice").ref(ALICE_RECEIPT).put(bytes, jpeg));
  });

  test("an outsider cannot upload into a group", async () => {
    await assertFails(
      storageAs("mallory")
        .ref("receipts/g1/receipt_mallory_1700000000004.jpg")
        .put(bytes, jpeg)
    );
  });

  test("only images and PDFs are accepted", async () => {
    await assertFails(
      storageAs("bob")
        .ref("receipts/g1/receipt_bob_1700000000005.html")
        .put(bytes, { contentType: "text/html" })
    );
  });

  test("another member or an outsider cannot delete a receipt", async () => {
    await assertFails(storageAs("bob").ref(ALICE_RECEIPT).delete());
    await assertFails(storageAs("mallory").ref(ALICE_RECEIPT).delete());
  });

  test("the uploader can delete their receipt", async () => {
    await assertSucceeds(storageAs("alice").ref(ALICE_RECEIPT).delete());
  });

  test("a group admin can delete any receipt in the group", async () => {
    await assertSucceeds(storageAs("admin").ref(ALICE_RECEIPT).delete());
  });
});
