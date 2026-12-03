// Fixed-window call quotas, one Firestore document per (function, user) in
// rate_limits/. Clients cannot read or write that collection (firestore.rules).

/** computeLeg: a planning session is a few dozen legs at most. */
const COMPUTE_LEG_LIMITS = [
  { name: "hour", windowMs: 60 * 60 * 1000, max: 30 },
  { name: "day", windowMs: 24 * 60 * 60 * 1000, max: 100 },
];

/**
 * Counts one call against [key] if every window still has room.
 * Returns { allowed: true } or { allowed: false, retryAfterMs }.
 * A refused call is not counted, so hammering does not extend the lockout.
 */
async function consumeQuota(db, key, limits, now = Date.now()) {
  const ref = db.collection("rate_limits").doc(key);
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const data = snap.exists ? snap.data() : {};
    const next = {};

    for (const limit of limits) {
      const window = data[limit.name] || {};
      const expired =
        typeof window.start !== "number" || now - window.start >= limit.windowMs;
      const start = expired ? now : window.start;
      const count = expired ? 0 : window.count || 0;
      if (count >= limit.max) {
        return { allowed: false, retryAfterMs: start + limit.windowMs - now };
      }
      next[limit.name] = { start, count: count + 1 };
    }

    tx.set(ref, next);
    return { allowed: true };
  });
}

module.exports = { COMPUTE_LEG_LIMITS, consumeQuota };
