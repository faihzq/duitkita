// One-off: create public_profiles/{uid} for every existing users/{uid}.
//
// mirrorPublicProfile keeps the copy current from now on, but only fires on a
// write, so profiles nobody has touched since it was deployed have no copy.
// Run once, after deploying the functions and before the new rules:
//
//   cd functions
//   gcloud auth application-default login     (or GOOGLE_APPLICATION_CREDENTIALS)
//   node scripts/backfill_public_profiles.js duitkita-8451b
//
// Safe to run again; it only rewrites what the mirror would.

const { initializeApp } = require("firebase-admin/app");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");
const { publicProfileOf } = require("../public_profiles");

async function main() {
  const projectId = process.argv[2];
  if (!projectId) {
    console.error("Usage: node scripts/backfill_public_profiles.js <projectId>");
    process.exit(1);
  }
  initializeApp({ projectId });
  const db = getFirestore();

  const users = await db.collection("users").get();
  let batch = db.batch();
  let pending = 0;
  let written = 0;

  for (const doc of users.docs) {
    batch.set(db.collection("public_profiles").doc(doc.id), {
      ...publicProfileOf(doc.data()),
      updatedAt: FieldValue.serverTimestamp(),
    });
    pending++;
    written++;
    if (pending === 400) {
      await batch.commit();
      batch = db.batch();
      pending = 0;
    }
  }
  if (pending > 0) await batch.commit();
  console.log(`Wrote ${written} public profiles.`);
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
