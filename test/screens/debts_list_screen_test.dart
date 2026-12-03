import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/text_stress.dart';
import 'package:duitkita/features/debts/debts_list_screen.dart';
import 'package:duitkita/models/debt_model.dart';
import 'package:duitkita/services/debt_service.dart';

import '../helpers/fake_auth.dart';

final _date = DateTime(2026, 1, 1);

DebtModel entry(String title, int dueDay, {String type = 'debt'}) => DebtModel(
  id: title,
  userId: 'uid-1',
  title: title,
  creditor: 'Bank',
  totalAmount: type == 'bill' ? 0 : 10000,
  monthlyPayment: 100,
  totalPaid: type == 'bill' ? 0 : 2500,
  startDate: _date,
  dueDay: dueDay,
  type: type,
  createdAt: _date,
  updatedAt: _date,
);

void main() {
  Future<void> pump(
    WidgetTester tester, {
    required List<DebtModel> entries,
    Set<String> paid = const {},
  }) async {
    // Phone width, but tall enough that every card is built, so on-screen
    // position is list order. The variant's text scale still applies.
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(360 * 3, 2400 * 3);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      testApp(
        const DebtsListScreen(),
        controller: fakeAuthController(signedInUid: 'uid-1'),
        extraOverrides: [
          allUserDebtsStreamProvider.overrideWith(
            (ref, _) => Stream.value(entries),
          ),
          debtMonthPaidProvider.overrideWith(
            (ref, id) => Stream.value(paid.contains(id)),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
  }

  List<String> topToBottom(WidgetTester tester, List<String> titles) =>
      [...titles]..sort(
        (a, b) => tester
            .getTopLeft(find.text(a))
            .dy
            .compareTo(tester.getTopLeft(find.text(b)).dy),
      );

  testScreen('debts: unpaid by closest due date, paid ones last', (
    tester,
  ) async {
    await pump(
      tester,
      entries: [entry('Car', 28), entry('PTPTN', 5), entry('House', 20)],
      paid: {'PTPTN'},
    );
    // PTPTN is due soonest, but it is paid this month, so it goes last.
    expect(topToBottom(tester, ['Car', 'PTPTN', 'House']), [
      'House',
      'Car',
      'PTPTN',
    ]);
  });

  testScreen('bills: closest due date on top', (tester) async {
    await pump(
      tester,
      entries: [
        entry('Water', 28, type: 'bill'),
        entry('Phone', 5, type: 'bill'),
        entry('TNB', 20, type: 'bill'),
      ],
    );
    await tester.tap(find.text('Bills'));
    await tester.pumpAndSettle();

    expect(topToBottom(tester, ['Water', 'Phone', 'TNB']), [
      'Phone',
      'TNB',
      'Water',
    ]);
  });
}
