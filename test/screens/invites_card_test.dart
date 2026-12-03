import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/text_stress.dart';
import 'package:duitkita/features/home/invites_card.dart';
import 'package:duitkita/services/group_service.dart';
import 'package:duitkita/services/profile_service.dart';
import 'package:duitkita/services/trip_service.dart';

import '../helpers/fake_auth.dart';

void main() {
  late FakeFirebaseFirestore db;

  Map<String, dynamic> invite(String name, String by) => {
    'name': name,
    'invitedBy': 'uid-$by',
    'invitedByName': by,
    'invitedAt': DateTime(2026, 11, 1),
  };

  setUp(() async {
    db = FakeFirebaseFirestore();
    await db.doc('users/me').set({'name': 'Mei', 'email': 'mei@example.com'});
    await db.doc('groups/g1').set({
      'name': 'Family fund',
      'createdBy': 'uid-Aina',
      'memberIds': ['uid-Aina'],
      'memberCount': 1,
      'invitedIds': ['me'],
      'invites': {'me': invite('Mei', 'Aina')},
      'createdAt': DateTime(2026),
      'updatedAt': DateTime(2026),
    });
  });

  Future<void> pump(WidgetTester tester) async {
    final groups = GroupService(firestore: db);
    await tester.pumpWidget(
      testApp(
        const Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: PendingInvitesCard(userId: 'me'),
            ),
          ),
        ),
        controller: fakeAuthController(signedInUid: 'me'),
        extraOverrides: [
          groupServiceProvider.overrideWithValue(groups),
          groupInvitesStreamProvider.overrideWith(
            (ref, uid) => groups.groupInvitesStream(uid),
          ),
          // No trip invites in these tests.
          tripInvitesStreamProvider.overrideWith(
            (ref, uid) => Stream.value(const []),
          ),
          profileServiceProvider.overrideWithValue(
            ProfileService(firestore: db, currentUid: () => 'me'),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
  }

  testScreen('shows the group and who invited you', (tester) async {
    await pump(tester);
    expect(find.text('You have an invitation'), findsOneWidget);
    expect(find.text('Family fund'), findsOneWidget);
    expect(find.text('Aina invited you to this group'), findsOneWidget);
  });

  testScreen('Accept and Decline are full-size buttons', (tester) async {
    await pump(tester);
    for (final label in ['Accept', 'Decline']) {
      final button = find.ancestor(
        of: find.text(label),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      );
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
    }
  });

  testScreen('accepting joins the group with your own plain member row', (
    tester,
  ) async {
    await pump(tester);
    await scrollIntoView(tester, find.text('Accept'));
    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();

    final group = (await db.doc('groups/g1').get()).data()!;
    expect(group['memberIds'], ['uid-Aina', 'me']);
    expect(group['invitedIds'], isEmpty);
    expect((group['invites'] as Map).containsKey('me'), isFalse);
    final row = (await db.doc('groups/g1/members/me').get()).data()!;
    expect(row['isAdmin'], isFalse);
    expect(row['userName'], 'Mei');
    expect(find.text('Family fund'), findsNothing);
  });

  testScreen('declining leaves the group untouched otherwise', (tester) async {
    await pump(tester);
    await scrollIntoView(tester, find.text('Decline'));
    await tester.tap(find.text('Decline'));
    await tester.pumpAndSettle();

    final group = (await db.doc('groups/g1').get()).data()!;
    expect(group['memberIds'], ['uid-Aina']);
    expect(group['invitedIds'], isEmpty);
    expect((await db.doc('groups/g1/members/me').get()).exists, isFalse);
  });

  testScreen('no invites, no card', (tester) async {
    await db.doc('groups/g1').update({'invitedIds': [], 'invites': {}});
    await pump(tester);
    expect(find.byType(Card), findsNothing);
    expect(find.textContaining('invitation'), findsNothing);
  });
}
