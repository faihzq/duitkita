import 'package:cloud_firestore/cloud_firestore.dart';

/// Someone invited to a group or trip who has not answered yet.
///
/// Stored on the group / trip as `invites.{userId}`, alongside the user id in
/// `invitedIds` (which is what queries and the security rules use). The
/// invitee joins by accepting — moving themselves into the members — or
/// declines; nobody is ever added to a group or trip without saying yes.
class PendingInvite {
  final String userId;

  /// How the invitee is shown while pending (from their public profile).
  final String name;
  final String? photoUrl;

  /// Only when they were found by email, for the members list.
  final String? email;

  final String invitedBy;
  final String invitedByName;
  final DateTime invitedAt;

  const PendingInvite({
    required this.userId,
    required this.name,
    this.photoUrl,
    this.email,
    required this.invitedBy,
    required this.invitedByName,
    required this.invitedAt,
  });

  factory PendingInvite.fromMap(String userId, Map<String, dynamic> data) {
    final at = data['invitedAt'];
    return PendingInvite(
      userId: userId,
      name: (data['name'] as String?) ?? 'Someone',
      photoUrl: data['photoUrl'] as String?,
      email: data['email'] as String?,
      invitedBy: (data['invitedBy'] as String?) ?? '',
      invitedByName: (data['invitedByName'] as String?) ?? 'Someone',
      invitedAt: at is Timestamp ? at.toDate() : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
    'name': name,
    if (photoUrl != null) 'photoUrl': photoUrl,
    if (email != null) 'email': email,
    'invitedBy': invitedBy,
    'invitedByName': invitedByName,
    'invitedAt': invitedAt,
  };

  /// Reads the `invites` map of a group or trip document.
  static Map<String, PendingInvite> mapFrom(Object? raw) {
    if (raw is! Map) return const {};
    return {
      for (final entry in raw.entries)
        if (entry.key is String && entry.value is Map)
          entry.key as String: PendingInvite.fromMap(
            entry.key as String,
            Map<String, dynamic>.from(entry.value as Map),
          ),
    };
  }
}
