// Admin SDK pointed at the Firestore emulator. These tests run only under
// `firebase emulators:exec` (see rules_tests' `npm run emulate`), which sets
// FIRESTORE_EMULATOR_HOST; under plain `npm test` they are skipped.
const { initializeApp, getApps } = require("firebase-admin/app");
const { getFirestore } = require("firebase-admin/firestore");

const PROJECT_ID = "demo-duitkita";
const host = process.env.FIRESTORE_EMULATOR_HOST;
const skip = host ? false : "needs the Firestore emulator (npm run emulate in rules_tests)";

function db() {
  if (!getApps().length) initializeApp({ projectId: PROJECT_ID });
  return getFirestore();
}

async function clearFirestore() {
  const res = await fetch(
    `http://${host}/emulator/v1/projects/${PROJECT_ID}/databases/(default)/documents`,
    { method: "DELETE" }
  );
  if (!res.ok) throw new Error(`clear failed: ${res.status}`);
}

module.exports = { db, clearFirestore, skip };
