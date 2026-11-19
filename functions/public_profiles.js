// Pure helpers behind mirrorPublicProfile and findUserByEmail (index.js).
//
// users/{uid} is private to its owner: it holds email, phone number and device
// tokens. Other people only need a name, a handle and a photo, so those — and
// nothing else — are copied into public_profiles/{uid}.

/** The fields anyone signed in may read. Adding one here publishes it. */
const PUBLIC_FIELDS = ["name", "username", "profileImageUrl"];

/** The public copy of a profile, or null when the profile is gone. */
function publicProfileOf(userData) {
  if (!userData) return null;
  const out = {};
  for (const field of PUBLIC_FIELDS) {
    const value = userData[field];
    if (typeof value === "string" && value.length > 0) out[field] = value;
  }
  return out;
}

/** True when two public copies match, so the mirror can skip the write. */
function samePublicProfile(a, b) {
  if (a === null || b === null) return a === b;
  return PUBLIC_FIELDS.every((field) => a[field] === b[field]);
}

/**
 * The address to look up, or null when [input] is not plausibly an email.
 * Bounded so the callable cannot be fed arbitrary payloads.
 */
function emailQueryOf(input) {
  if (typeof input !== "string") return null;
  const email = input.trim();
  if (email.length < 3 || email.length > 320) return null;
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return null;
  return email;
}

module.exports = { PUBLIC_FIELDS, publicProfileOf, samePublicProfile, emailQueryOf };
