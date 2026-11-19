// Shared emulator setup for the rules tests. Run through `npm run emulate`,
// which starts the Firestore and Storage emulators around the suite.
const fs = require("node:fs");
const path = require("node:path");
const { initializeTestEnvironment } = require("@firebase/rules-unit-testing");

const PROJECT_ID = "demo-duitkita";
const root = path.join(__dirname, "..");

async function createEnv() {
  return initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: {
      rules: fs.readFileSync(path.join(root, "firestore.rules"), "utf8"),
      host: "127.0.0.1",
      port: 8080,
    },
    storage: {
      rules: fs.readFileSync(path.join(root, "storage.rules"), "utf8"),
      host: "127.0.0.1",
      port: 9199,
    },
  });
}

// Two groups: g1 needs admin review, g2 auto-approves. admin runs both;
// alice and bob are plain members; mallory is signed in but in neither.
async function seedGroups(env) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [id, auto] of [
      ["g1", false],
      ["g2", true],
    ]) {
      await db.doc(`groups/${id}`).set({
        name: id,
        createdBy: "admin",
        memberIds: ["admin", "alice", "bob"],
        autoApprovePayments: auto,
        autoApproveExpenses: auto,
      });
      await db.doc(`groups/${id}/members/admin`).set({ userId: "admin", isAdmin: true });
      await db.doc(`groups/${id}/members/alice`).set({ userId: "alice", isAdmin: false });
      await db.doc(`groups/${id}/members/bob`).set({ userId: "bob", isAdmin: false });
    }
  });
}

module.exports = { createEnv, seedGroups };
