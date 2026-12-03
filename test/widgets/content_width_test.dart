import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:duitkita/widgets/content_width.dart';

void main() {
  Future<Size> layoutAt(WidgetTester tester, Size screen) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late Size seen;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => ContentWidth(child: child!),
        home: Builder(
          builder: (context) {
            seen = MediaQuery.sizeOf(context);
            return const Scaffold(body: SizedBox.expand(key: Key('body')));
          },
        ),
      ),
    );
    return seen;
  }

  testWidgets('a phone keeps its full width', (tester) async {
    final seen = await layoutAt(tester, const Size(390, 844));
    expect(seen.width, 390);
    expect(tester.getSize(find.byKey(const Key('body'))).width, 390);
  });

  testWidgets('a tablet gets a centred column, and screens see its width', (
    tester,
  ) async {
    final seen = await layoutAt(tester, const Size(1024, 1366));
    expect(seen.width, ContentWidth.maxWidth);
    final body = tester.getRect(find.byKey(const Key('body')));
    expect(body.width, ContentWidth.maxWidth);
    expect(body.center.dx, 512);
  });
}
