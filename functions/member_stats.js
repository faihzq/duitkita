// Member stats (totalPaid / paymentCount on groups/{g}/members/{uid}) derived
// from the payments themselves, so a client cannot make them say anything else.
//
// The app still increments them in the same batch as the payments, so they
// show up instantly; reconcileMemberStats (index.js) then overwrites them with
// these figures. Every payment counts from the moment it is submitted, whatever
// its status — the same rule the app has always used.

/** Totals for one member, rounded to sen to shed floating-point noise. */
function statsOf(payments) {
  let total = 0;
  let count = 0;
  for (const payment of payments) {
    const amount = payment?.amount;
    if (typeof amount !== "number" || !Number.isFinite(amount)) continue;
    total += amount;
    count++;
  }
  return { totalPaid: Math.round(total * 100) / 100, paymentCount: count };
}

/**
 * Recomputes [userId]'s stats in [groupId] from top-level payments and writes
 * them only when they differ. Returns the stats, or null with no member doc.
 */
async function recomputeMemberStats(db, groupId, userId) {
  if (typeof groupId !== "string" || !groupId) return null;
  if (typeof userId !== "string" || !userId) return null;

  const memberRef = db.collection("groups").doc(groupId).collection("members").doc(userId);
  const paymentsQuery = db
    .collection("payments")
    .where("groupId", "==", groupId)
    .where("userId", "==", userId);

  return db.runTransaction(async (tx) => {
    const member = await tx.get(memberRef);
    if (!member.exists) return null; // Left the group, or never joined.

    const payments = await tx.get(paymentsQuery);
    const stats = statsOf(payments.docs.map((doc) => doc.data()));
    const current = member.data();
    if (
      current.totalPaid === stats.totalPaid &&
      current.paymentCount === stats.paymentCount
    ) {
      return { ...stats, changed: false };
    }
    tx.update(memberRef, stats);
    return { ...stats, changed: true };
  });
}

module.exports = { statsOf, recomputeMemberStats };
