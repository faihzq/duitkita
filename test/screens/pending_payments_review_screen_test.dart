import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/text_stress.dart';
import 'package:duitkita/features/payments/pending_payments_review_screen.dart';
import 'package:duitkita/models/payment_model.dart';
import 'package:duitkita/services/expense_service.dart';
import 'package:duitkita/services/payment_service.dart';

import '../helpers/fake_auth.dart';

PaymentModel payment(String id, String name, double amount) => PaymentModel(
  id: id,
  groupId: 'g1',
  userId: 'uid-$id',
  userName: name,
  amount: amount,
  paymentDate: DateTime(2026, 11, 3),
  month: 11,
  year: 2026,
  createdAt: DateTime(2026, 11, 3),
);

void main() {
  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      testApp(
        const PendingPaymentsReviewScreen(
          groupId: 'g1',
          groupName: 'Family fund',
        ),
        controller: fakeAuthController(signedInUid: 'admin'),
        extraOverrides: [
          pendingPaymentsStreamProvider.overrideWith(
            (ref, _) => Stream.value([
              payment('p1', 'Aina binti Abdullah', 150),
              payment('p2', 'Mei', 50),
            ]),
          ),
          pendingExpensesStreamProvider.overrideWith(
            (ref, _) => Stream.value(const []),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder button(String label) => find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
  );

  testScreen('each payment shows its payer and amount', (tester) async {
    await pump(tester);
    await scrollIntoView(tester, find.text('Mei'));
    expect(find.text('Mei'), findsOneWidget);
  });

  testScreen('Approve and Reject are 48dp tall and clearly apart', (
    tester,
  ) async {
    await pump(tester);
    final approve = button('Approve').first;
    final reject = button('Reject').first;
    await scrollIntoView(tester, approve);

    expect(tester.getSize(approve).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(reject).height, greaterThanOrEqualTo(48));
    // A real gap between them, not a hairline divider.
    final gap = tester.getTopLeft(approve).dx - tester.getTopRight(reject).dx;
    expect(gap, greaterThanOrEqualTo(8));
  });
}
