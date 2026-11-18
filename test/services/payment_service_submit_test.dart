import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:duitkita/services/payment_service.dart';

void main() {
  late FakeFirebaseFirestore db;
  late PaymentService service;

  setUp(() async {
    db = FakeFirebaseFirestore();
    service = PaymentService(firestore: db);
    await db.collection('groups').doc('g1').collection('members').doc('u1').set(
      {'userId': 'u1', 'totalPaid': 100.0, 'paymentCount': 2},
    );
  });

  test('every month becomes a payment and the stats move once', () async {
    final synced = await service.submitPayments(
      groupId: 'g1',
      userId: 'u1',
      userName: 'Ali',
      receiptUrl: 'https://example.com/r.jpg',
      entries: [
        (amount: 30.0, date: DateTime(2026, 11, 5), notes: 'November 2026'),
        (amount: 30.0, date: DateTime(2026, 12, 5), notes: 'December 2026'),
      ],
    );
    expect(synced, isTrue);

    final payments = (await db.collection('payments').get()).docs;
    expect(payments, hasLength(2));
    expect(payments.map((p) => p['month']), unorderedEquals([11, 12]));
    expect(payments.every((p) => p['paymentStatus'] == 'pending'), isTrue);
    expect(payments.every((p) => p['receiptUrl'] != null), isTrue);

    final member =
        await db
            .collection('groups')
            .doc('g1')
            .collection('members')
            .doc('u1')
            .get();
    expect(member['totalPaid'], 160.0);
    expect(member['paymentCount'], 4);
  });

  test('auto-approve submits as confirmed', () async {
    await service.submitPayments(
      groupId: 'g1',
      userId: 'u1',
      userName: 'Ali',
      autoApprove: true,
      entries: [(amount: 30.0, date: DateTime(2026, 11, 5), notes: null)],
    );
    final payment = (await db.collection('payments').get()).docs.single;
    expect(payment['paymentStatus'], 'confirmed');
  });

  test('a failed stats update fails the whole submission', () async {
    // No member doc for u2, so the stats update fails. Real Firestore then
    // writes none of the batch; fake_cloud_firestore does not roll batches
    // back, so only the error is checked here.
    await expectLater(
      service.submitPayments(
        groupId: 'g1',
        userId: 'u2',
        userName: 'Abu',
        entries: [(amount: 30.0, date: DateTime(2026, 11, 5), notes: null)],
      ),
      throwsA(anything),
    );
  });
}
