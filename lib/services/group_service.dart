import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:duitkita/models/group_model.dart';
import 'package:duitkita/models/group_member.dart';
import 'package:duitkita/models/pending_invite.dart';

class GroupService {
  GroupService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference get _groups => _firestore.collection('groups');

  // Create a new group
  Future<String> createGroup({
    required String name,
    required String description,
    required String createdBy,
    required String creatorName,
    required String? creatorEmail,
    double monthlyAmount = 30.0,
    double initialBalance = 0.0,
    int reminderDay = 28,
    String? iconEmoji,
  }) async {
    // Input validation
    if (name.trim().isEmpty) {
      throw Exception('Group name cannot be empty');
    }
    if (monthlyAmount < 0) {
      throw Exception('Monthly amount cannot be negative');
    }

    try {
      final now = DateTime.now();
      final groupData = {
        'name': name,
        'description': description,
        'createdBy': createdBy,
        'monthlyAmount': monthlyAmount,
        'initialBalance': initialBalance,
        'reminderDay': reminderDay,
        if (iconEmoji != null) 'iconEmoji': iconEmoji,
        'createdAt': now,
        'updatedAt': now,
        'memberIds': [createdBy],
        'memberCount': 1,
      };

      // The members rule reads the group's createdBy with get(), so the group
      // must be committed on the server first: not a batch, and not two
      // writes fired together (both were denied when tried on a device).
      //
      // A write only completes once the server acknowledges it, so on a weak
      // connection an await never returns and the Create button spins
      // forever. The write is already in the local cache and syncs by itself
      // (in order), so after a short wait carry on.
      const ack = Duration(seconds: 10);
      final groupDoc = _groups.doc();
      await groupDoc.set(groupData).timeout(ack, onTimeout: () {});
      await groupDoc
          .collection('members')
          .doc(createdBy)
          .set({
            'userId': createdBy,
            'userName': creatorName,
            'userEmail': creatorEmail,
            'isAdmin': true,
            'joinedAt': now,
            'totalPaid': 0.0,
            'paymentCount': 0,
          })
          .timeout(ack, onTimeout: () {});

      return groupDoc.id;
    } catch (e) {
      throw Exception('Failed to create group: $e');
    }
  }

  // Get user's groups stream
  Stream<List<GroupModel>> getUserGroupsStream(String userId) {
    return _groups
        .where('memberIds', arrayContains: userId)
        .orderBy('updatedAt', descending: true)
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs
                  .map(
                    (doc) => GroupModel.fromMap(
                      doc.data() as Map<String, dynamic>,
                      doc.id,
                    ),
                  )
                  .toList(),
        );
  }

  // Get single group stream
  Stream<GroupModel?> getGroupStream(String groupId) {
    return _groups.doc(groupId).snapshots().map((snapshot) {
      if (snapshot.exists && snapshot.data() != null) {
        return GroupModel.fromMap(
          snapshot.data() as Map<String, dynamic>,
          snapshot.id,
        );
      }
      return null;
    });
  }

  // Get group members stream
  Stream<List<GroupMember>> getGroupMembersStream(String groupId) {
    return _groups
        .doc(groupId)
        .collection('members')
        .orderBy('joinedAt')
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs
                  .map((doc) => GroupMember.fromMap(doc.data()))
                  .toList(),
        );
  }

  // ── Invitations ─────────────────────────────────────────────────────────
  //
  // Nobody is added to a group: an admin invites them, and they join by
  // accepting (or decline). firestore.rules enforces this — an admin cannot
  // write anyone into memberIds, only the invitee can move themselves there.

  /// Invites [invite.userId]. Throws when they are already a member.
  Future<void> inviteMember({
    required String groupId,
    required PendingInvite invite,
  }) async {
    final group = await _groups.doc(groupId).get();
    final memberIds = List<String>.from(
      (group.data() as Map<String, dynamic>?)?['memberIds'] ?? const [],
    );
    if (memberIds.contains(invite.userId)) {
      throw Exception('They are already a member of this group');
    }
    await _groups.doc(groupId).update({
      'invitedIds': FieldValue.arrayUnion([invite.userId]),
      'invites.${invite.userId}': invite.toMap(),
      'updatedAt': DateTime.now(),
    });
  }

  /// Withdraws a pending invite (admin), or declines one (the invitee).
  Future<void> removeInvite({
    required String groupId,
    required String userId,
  }) async {
    await _groups.doc(groupId).update({
      'invitedIds': FieldValue.arrayRemove([userId]),
      'invites.$userId': FieldValue.delete(),
      'updatedAt': DateTime.now(),
    });
  }

  /// The invitee joins: their own member row and the move from invitedIds to
  /// memberIds land together, so nobody is ever half-joined.
  Future<void> acceptInvite({
    required String groupId,
    required String userId,
    required String userName,
    String? userEmail,
  }) async {
    final groupDoc = _groups.doc(groupId);
    final batch = _firestore.batch();
    batch.set(groupDoc.collection('members').doc(userId), {
      'userId': userId,
      'userName': userName,
      'userEmail': userEmail,
      'isAdmin': false,
      'joinedAt': DateTime.now(),
      'totalPaid': 0.0,
      'paymentCount': 0,
    });
    batch.update(groupDoc, {
      'memberIds': FieldValue.arrayUnion([userId]),
      'memberCount': FieldValue.increment(1),
      'invitedIds': FieldValue.arrayRemove([userId]),
      'invites.$userId': FieldValue.delete(),
      'updatedAt': DateTime.now(),
    });
    await batch.commit();
  }

  /// Groups [userId] has been invited to and not yet answered.
  Stream<List<GroupModel>> groupInvitesStream(String userId) {
    return _groups
        .where('invitedIds', arrayContains: userId)
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs
                  .map(
                    (doc) => GroupModel.fromMap(
                      doc.data() as Map<String, dynamic>,
                      doc.id,
                    ),
                  )
                  .toList(),
        );
  }

  // Remove member from group
  Future<void> removeMemberFromGroup({
    required String groupId,
    required String userId,
  }) async {
    try {
      final groupDoc = _groups.doc(groupId);

      // Together, for the same reason as adding a member.
      final batch = _firestore.batch();
      batch.delete(groupDoc.collection('members').doc(userId));
      batch.update(groupDoc, {
        'memberIds': FieldValue.arrayRemove([userId]),
        'memberCount': FieldValue.increment(-1),
        'updatedAt': DateTime.now(),
      });
      await batch.commit();
    } catch (e) {
      throw Exception('Failed to remove member: $e');
    }
  }

  // Update group settings
  Future<void> updateGroup({
    required String groupId,
    String? name,
    String? description,
    double? monthlyAmount,
    double? initialBalance,
    int? reminderDay,
    String? bankName,
    String? accountNumber,
    String? accountHolderName,
    bool? autoApprovePayments,
    bool? autoApproveExpenses,
    double? goalAmount,
    bool? isSettled,
  }) async {
    try {
      final updateData = <String, dynamic>{'updatedAt': DateTime.now()};

      if (name != null) updateData['name'] = name;
      if (description != null) updateData['description'] = description;
      if (monthlyAmount != null) updateData['monthlyAmount'] = monthlyAmount;
      if (initialBalance != null) updateData['initialBalance'] = initialBalance;
      if (reminderDay != null) updateData['reminderDay'] = reminderDay;
      if (bankName != null) updateData['bankName'] = bankName;
      if (accountNumber != null) updateData['accountNumber'] = accountNumber;
      if (accountHolderName != null) {
        updateData['accountHolderName'] = accountHolderName;
      }
      if (autoApprovePayments != null) {
        updateData['autoApprovePayments'] = autoApprovePayments;
      }
      if (autoApproveExpenses != null) {
        updateData['autoApproveExpenses'] = autoApproveExpenses;
      }
      if (goalAmount != null) updateData['goalAmount'] = goalAmount;
      if (isSettled != null) updateData['isSettled'] = isSettled;

      await _groups.doc(groupId).update(updateData);
    } catch (e) {
      throw Exception('Failed to update group: $e');
    }
  }

  // Set the group icon. Pass emoji OR iconUrl (not both). Passing neither
  // clears both (reset to default).
  Future<void> setGroupIcon({
    required String groupId,
    String? emoji,
    String? iconUrl,
  }) async {
    try {
      await _groups.doc(groupId).update({
        'updatedAt': DateTime.now(),
        'iconEmoji': emoji ?? FieldValue.delete(),
        'iconUrl': iconUrl ?? FieldValue.delete(),
      });
    } catch (e) {
      throw Exception('Failed to update group icon: $e');
    }
  }

  // Delete group
  Future<void> deleteGroup(String groupId) async {
    try {
      // Delete all members
      final membersSnapshot =
          await _groups.doc(groupId).collection('members').get();
      for (var doc in membersSnapshot.docs) {
        await doc.reference.delete();
      }

      // Delete group
      await _groups.doc(groupId).delete();
    } catch (e) {
      throw Exception('Failed to delete group: $e');
    }
  }

  // Check if user is admin
  Future<bool> isUserAdmin(String groupId, String userId) async {
    try {
      final memberDoc =
          await _groups.doc(groupId).collection('members').doc(userId).get();
      if (memberDoc.exists) {
        final data = memberDoc.data() as Map<String, dynamic>;
        return data['isAdmin'] ?? false;
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  // Update member stats after payment
  Future<void> updateMemberStats({
    required String groupId,
    required String userId,
    required double amount,
    int count = 1,
  }) async {
    try {
      await _groups.doc(groupId).collection('members').doc(userId).update({
        'totalPaid': FieldValue.increment(amount),
        'paymentCount': FieldValue.increment(count),
      });
    } catch (e) {
      throw Exception('Failed to update member stats: $e');
    }
  }

  // Promote a member to admin
  Future<void> promoteToAdmin({
    required String groupId,
    required String requestingUserId,
    required String targetUserId,
  }) async {
    try {
      final groupDoc = _groups.doc(groupId);

      // Verify requesting user is admin
      final requestingDoc =
          await groupDoc.collection('members').doc(requestingUserId).get();
      if (!requestingDoc.exists ||
          !(requestingDoc.data()?['isAdmin'] ?? false)) {
        throw Exception('You are not authorized to manage admin rights');
      }

      // Verify target is a member
      final targetDoc =
          await groupDoc.collection('members').doc(targetUserId).get();
      if (!targetDoc.exists) {
        throw Exception('Selected user is not a member of this group');
      }

      if (targetDoc.data()?['isAdmin'] == true) {
        throw Exception('User is already an admin');
      }

      final batch = _firestore.batch();
      batch.update(groupDoc.collection('members').doc(targetUserId), {
        'isAdmin': true,
      });
      batch.update(groupDoc, {'updatedAt': DateTime.now()});
      await batch.commit();
    } catch (e) {
      throw Exception('Failed to promote member: $e');
    }
  }

  // Demote an admin to regular member
  Future<void> demoteAdmin({
    required String groupId,
    required String requestingUserId,
    required String targetUserId,
  }) async {
    try {
      final groupDoc = _groups.doc(groupId);

      // Verify requesting user is admin
      final requestingDoc =
          await groupDoc.collection('members').doc(requestingUserId).get();
      if (!requestingDoc.exists ||
          !(requestingDoc.data()?['isAdmin'] ?? false)) {
        throw Exception('You are not authorized to manage admin rights');
      }

      // Prevent demoting yourself if you're the last admin
      final membersSnapshot =
          await groupDoc
              .collection('members')
              .where('isAdmin', isEqualTo: true)
              .get();
      final adminCount = membersSnapshot.docs.length;

      if (targetUserId == requestingUserId && adminCount <= 1) {
        throw Exception(
          'Cannot remove the last admin. Promote another member first.',
        );
      }

      if (adminCount <= 1 && membersSnapshot.docs.first.id == targetUserId) {
        throw Exception(
          'Cannot remove the last admin. Promote another member first.',
        );
      }

      final batch = _firestore.batch();
      batch.update(groupDoc.collection('members').doc(targetUserId), {
        'isAdmin': false,
      });
      batch.update(groupDoc, {'updatedAt': DateTime.now()});
      await batch.commit();
    } catch (e) {
      throw Exception('Failed to demote admin: $e');
    }
  }

  // Get group IDs where user is admin (uses collection group query)
  Stream<Set<String>> getAdminGroupIdsStream(String userId) {
    return _firestore
        .collectionGroup('members')
        .where('userId', isEqualTo: userId)
        .where('isAdmin', isEqualTo: true)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((doc) {
            // Path is: groups/{groupId}/members/{userId}
            return doc.reference.parent.parent!.id;
          }).toSet();
        });
  }
}

// Provider for group service
final groupServiceProvider = Provider<GroupService>((ref) {
  return GroupService();
});

// Stream provider for user groups
final userGroupsStreamProvider =
    StreamProvider.family<List<GroupModel>, String>((ref, userId) {
      final groupService = ref.watch(groupServiceProvider);
      return groupService.getUserGroupsStream(userId);
    });

/// Groups the user has been invited to and not yet answered.
final groupInvitesStreamProvider =
    StreamProvider.family<List<GroupModel>, String>((ref, userId) {
      return ref.watch(groupServiceProvider).groupInvitesStream(userId);
    });

// Stream provider for single group
final groupStreamProvider = StreamProvider.family<GroupModel?, String>((
  ref,
  groupId,
) {
  final groupService = ref.watch(groupServiceProvider);
  return groupService.getGroupStream(groupId);
});

// Stream provider for group members
final groupMembersStreamProvider =
    StreamProvider.family<List<GroupMember>, String>((ref, groupId) {
      final groupService = ref.watch(groupServiceProvider);
      return groupService.getGroupMembersStream(groupId);
    });

// Stream provider for group IDs where user is admin
final adminGroupIdsStreamProvider = StreamProvider.family<Set<String>, String>((
  ref,
  userId,
) {
  final groupService = ref.watch(groupServiceProvider);
  return groupService.getAdminGroupIdsStream(userId);
});
