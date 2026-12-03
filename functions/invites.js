// Pure helpers for invitation pushes (index.js: notifyGroupInvites,
// notifyTripInvites). Groups and trips store pending invites as
// invitedIds (array) + invites.{uid} (display details).

/** Uids invited by this write: in [after]'s invitedIds, not in [before]'s. */
function newlyInvited(before, after) {
  const had = new Set(Array.isArray(before?.invitedIds) ? before.invitedIds : []);
  const now = Array.isArray(after?.invitedIds) ? after.invitedIds : [];
  return [...new Set(now)].filter((uid) => typeof uid === "string" && !had.has(uid));
}

/** The push for one new invite. [kind] is "group" or "trip". */
function inviteMessage(kind, targetName, inviterName) {
  const what = targetName || (kind === "trip" ? "a trip" : "a group");
  const who = inviterName || "Someone";
  return {
    title: kind === "trip" ? "Trip invitation" : "Group invitation",
    body: `${who} invited you to ${what}. Open DuitKita to accept or decline.`,
  };
}

module.exports = { newlyInvited, inviteMessage };
