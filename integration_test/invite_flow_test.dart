// End-to-end on a device or emulator, against the Firebase Local Emulator
// Suite — never the real project. Run with:
//
//   firebase emulators:start --only auth,firestore,functions,storage --project duitkita-8451b
//   flutter drive --driver=test_driver/integration_test.dart \
//     --target=integration_test/invite_flow_test.dart \
//     --dart-define=USE_EMULATORS=true -d emulator-5554
//
// Screenshots land in build/screenshots/.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart' show BottomAppBar;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:duitkita/core/firebase_emulators.dart';
import 'package:duitkita/firebase_options.dart';
import 'package:duitkita/main.dart';
import 'package:duitkita/models/pending_invite.dart';
import 'package:duitkita/models/trip_model.dart';
import 'package:duitkita/services/debt_service.dart';
import 'package:duitkita/services/group_service.dart';
import 'package:duitkita/services/trip_service.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    expect(
      useFirebaseEmulators,
      isTrue,
      reason:
          'Run with --dart-define=USE_EMULATORS=true: never the real project',
    );
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    await connectFirebaseEmulators();
  });

  // Getters, not fields: Firebase is only initialised in setUpAll, and
  // touching an instance while tests are being declared throws — which
  // silently drops every test below.
  FirebaseAuth auth() => FirebaseAuth.instance;
  FirebaseFirestore dbi() => FirebaseFirestore.instance;

  /// A fresh account on the Auth emulator, with its profile document.
  Future<String> signUp(String email, String name) async {
    final cred = await auth().createUserWithEmailAndPassword(
      email: email,
      password: 'emulator-pass-1',
    );
    final uid = cred.user!.uid;
    await dbi().doc('users/$uid').set({
      'name': name,
      'email': email,
      'showJdtMatches': false,
      'createdAt': DateTime.now(),
      'updatedAt': DateTime.now(),
    });
    return uid;
  }

  /// Pumps frames until [finder] shows up (streams from the emulator take a
  /// moment), without pumpAndSettle, which never settles on a spinner.
  Future<void> waitFor(
    WidgetTester tester,
    Finder finder, {
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final end = DateTime.now().add(timeout);
    while (finder.evaluate().isEmpty) {
      if (DateTime.now().isAfter(end)) {
        fail('Timed out waiting for $finder');
      }
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> shot(String name) async {
    await binding.takeScreenshot(name);
  }

  testWidgets('invited to a group and a trip, accepted on Home', (
    tester,
  ) async {
    await binding.convertFlutterSurfaceToImage();
    final run = DateTime.now().millisecondsSinceEpoch;

    // Mei will be invited; Aina invites.
    final mei = await signUp('mei$run@test.dev', 'Mei');
    await auth().signOut();
    final aina = await signUp('aina$run@test.dev', 'Aina');

    // ── As Aina: a group and a trip, Mei invited to both ─────────────────
    final groups = GroupService();
    final groupId = await groups.createGroup(
      name: 'Family fund $run',
      description: '',
      createdBy: aina,
      creatorName: 'Aina',
      creatorEmail: 'aina$run@test.dev',
      monthlyAmount: 50,
    );
    await groups.inviteMember(
      groupId: groupId,
      invite: PendingInvite(
        userId: mei,
        name: 'Mei',
        invitedBy: aina,
        invitedByName: 'Aina',
        invitedAt: DateTime.now(),
      ),
    );
    final tripId = await TripService().createTrip(
      name: 'Langkawi $run',
      createdBy: aina,
      startDate: DateTime(2026, 12, 20),
      endDate: DateTime(2026, 12, 23),
      travellers: [
        TripTraveller(userId: aina, name: 'Aina'),
        TripTraveller(userId: mei, name: 'Mei'),
      ],
    );

    // Not a member yet: the rules keep Mei out until she accepts.
    var group = (await dbi().doc('groups/$groupId').get()).data()!;
    expect(group['memberIds'], [aina]);
    expect(group['invitedIds'], [mei]);

    // ── As Mei: some bills, then the real app ────────────────────────────
    await auth().signOut();
    await auth().signInWithEmailAndPassword(
      email: 'mei$run@test.dev',
      password: 'emulator-pass-1',
    );
    final debts = DebtService();
    for (final (title, day) in [('Water', 28), ('Phone', 5), ('TNB', 20)]) {
      await debts.createDebt(
        userId: mei,
        title: title,
        creditor: '',
        totalAmount: 0,
        monthlyPayment: 60,
        startDate: DateTime(2026),
        dueDay: day,
        type: 'bill',
      );
    }

    // As main() does: the app runs inside a ProviderScope.
    await tester.pumpWidget(
      const ProviderScope(child: MyApp(showOnboarding: false)),
    );
    await waitFor(tester, find.text('You have 2 invitations'));
    await tester.pump(const Duration(seconds: 1));
    await shot('01_home_invites');

    // Accept the group (listed before the trip).
    expect(
      tester.getTopLeft(find.text('Family fund $run')).dy,
      lessThan(tester.getTopLeft(find.text('Langkawi $run')).dy),
    );
    await tester.tap(find.text('Accept').first);
    await waitFor(tester, find.text('You have an invitation'));
    group = (await dbi().doc('groups/$groupId').get()).data()!;
    expect(group['memberIds'], containsAll([aina, mei]));
    expect(group['invitedIds'], isEmpty);
    final row = (await dbi().doc('groups/$groupId/members/$mei').get()).data()!;
    expect(row['isAdmin'], isFalse);

    // Accept the trip.
    await tester.tap(find.text('Accept'));
    await tester.pump(const Duration(seconds: 2));
    final trip = (await dbi().doc('trips/$tripId').get()).data()!;
    expect(trip['travellerIds'], containsAll([aina, mei]));
    expect(trip['invitedIds'], isEmpty);
    expect(find.textContaining('invitation'), findsNothing);
    await shot('02_home_after_accepting');

    // The "You joined" toasts sit over the bottom bar for a few seconds;
    // wait them out, as a user would.
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    // A tab in the bottom bar (the same words appear elsewhere on screen).
    Future<void> openTab(String label) async {
      await tester.tap(
        find.descendant(
          of: find.byType(BottomAppBar),
          matching: find.text(label),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
    }

    // ── The group, with the bigger month stepper ─────────────────────────
    await openTab('Groups');
    await waitFor(tester, find.text('Family fund $run'));
    await tester.tap(find.text('Family fund $run').last);
    await waitFor(tester, find.byTooltip('Next month'));
    // Let the page transition finish before measuring and capturing.
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(
      tester.getSize(find.byTooltip('Next month')).height,
      greaterThanOrEqualTo(44),
    );
    await shot('03_group_detail');
    // The Android back button, as a user would press it.
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));

    // ── Bills, closest due date on top ───────────────────────────────────
    await openTab('Debts');
    await tester.tap(find.text('Bills').last);
    await waitFor(tester, find.text('Water'));
    await tester.pump(const Duration(seconds: 1));
    final y = {
      for (final t in ['Phone', 'TNB', 'Water'])
        t: tester.getTopLeft(find.text(t)).dy,
    };
    expect(y['Phone']!, lessThan(y['TNB']!));
    expect(y['TNB']!, lessThan(y['Water']!));
    await shot('04_bills_sorted');

    // ── Largest system font: nothing overflows ───────────────────────────
    binding.platformDispatcher.textScaleFactorTestValue = 2.0;
    await tester.pump(const Duration(seconds: 1));
    await shot('05_bills_largest_font');
    await openTab('Home');
    await shot('06_home_largest_font');
    expect(tester.takeException(), isNull);
    binding.platformDispatcher.clearTextScaleFactorTestValue();
  });
}
