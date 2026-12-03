import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/text_stress.dart';
import 'package:duitkita/features/groups/manage_members_screen.dart';
import 'package:duitkita/services/group_service.dart';
import 'package:duitkita/services/profile_service.dart';

import '../helpers/fake_auth.dart';

void main() {
  late FakeFirebaseFirestore db;

  setUp(() async {
    db = FakeFirebaseFirestore();
    await db.doc('groups/g1').set({
      'name': 'Family fund',
      'createdBy': 'admin',
      'memberIds': ['admin', 'alice'],
      'memberCount': 2,
      'invitedIds': ['carol'],
      'invites': {
        'carol': {
          'name': 'Carol',
          'invitedBy': 'admin',
          'invitedByName': 'Admin',
          'invitedAt': DateTime(2026, 11, 1),
        },
      },
      'createdAt': DateTime(2026),
      'updatedAt': DateTime(2026),
    });
    for (final (uid, name, admin) in [
      ('admin', 'Admin', true),
      ('alice', 'Alice', false),
    ]) {
      await db.doc('groups/g1/members/$uid').set({
        'userId': uid,
        'userName': name,
        'isAdmin': admin,
        'joinedAt': DateTime(2026),
        'totalPaid': 0.0,
        'paymentCount': 0,
      });
    }
    // Someone to invite by handle.
    await db.doc('usernames/dave').set({'uid': 'dave'});
    await db.doc('public_profiles/dave').set({'name': 'Dave'});
  });

  Future<void> pump(WidgetTester tester, String uid) async {
    await tester.pumpWidget(
      testApp(
        const ManageMembersScreen(groupId: 'g1', groupName: 'Family fund'),
        controller: fakeAuthController(signedInUid: uid),
        extraOverrides: [
          groupServiceProvider.overrideWithValue(GroupService(firestore: db)),
          profileServiceProvider.overrideWithValue(
            ProfileService(firestore: db, currentUid: () => uid),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
  }

  testScreen('an admin sees who is invited and can cancel', (tester) async {
    await pump(tester, 'admin');
    await scrollIntoView(tester, find.text('Carol'));
    expect(find.text('Invited · waiting for them to accept'), findsOneWidget);

    await scrollIntoView(tester, find.text('Cancel'));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    final group = (await db.doc('groups/g1').get()).data()!;
    expect(group['invitedIds'], isEmpty);
    expect(find.text('Carol'), findsNothing);
  });

  testScreen('inviting by username sends an invite, not a membership', (
    tester,
  ) async {
    await pump(tester, 'admin');
    await tester.enterText(find.byType(TextField), '@dave');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    final group = (await db.doc('groups/g1').get()).data()!;
    expect(group['invitedIds'], containsAll(['carol', 'dave']));
    expect(group['memberIds'], ['admin', 'alice']);
    expect((group['invites'] as Map)['dave']['name'], 'Dave');
    expect((await db.doc('groups/g1/members/dave').get()).exists, isFalse);
  });

  testScreen('a plain member sees neither the invite box nor the invites', (
    tester,
  ) async {
    await pump(tester, 'alice');
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Carol'), findsNothing);
    expect(find.text('Alice'), findsWidgets);
  });
}
