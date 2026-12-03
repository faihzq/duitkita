// Screen tests run three times: as written, then on a 360×640 phone at
// Android's "Large" font (1.3×) and at its largest (2.0×).
//
// Flutter reports a RenderFlex overflow as a test failure, so any text that
// runs off the screen at those sizes fails the test, naming the widget and the
// pixel count. Use [testScreen] in place of `testWidgets` for every screen
// test (test/screens/) so new screens are covered too.
//
// A test that sets its own window size keeps it — the variant's setUp runs
// before the test body — but the text scale still applies.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// One device setup a screen test is repeated under.
@immutable
class TextStress {
  final String name;

  /// Null keeps the test's own window and text scale.
  final double? textScale;

  const TextStress(this.name, this.textScale);

  @override
  String toString() => name;
}

const _phone = Size(360, 640);

class TextStressVariant extends TestVariant<TextStress> {
  const TextStressVariant();

  @override
  Iterable<TextStress> get values => const [
    TextStress('as written', null),
    TextStress('large text 1.3x', 1.3),
    TextStress('largest text 2.0x', 2.0),
  ];

  @override
  String describeValue(TextStress value) => value.name;

  @override
  Future<Object?> setUp(TextStress value) async {
    final scale = value.textScale;
    if (scale == null) return null;
    final binding = TestWidgetsFlutterBinding.instance;
    final view = binding.platformDispatcher.implicitView!;
    view.devicePixelRatio = 3.0;
    view.physicalSize = _phone * 3.0;
    binding.platformDispatcher.textScaleFactorTestValue = scale;
    return null;
  }

  @override
  Future<void> tearDown(TextStress value, Object? memento) async {
    if (value.textScale == null) return;
    final binding = TestWidgetsFlutterBinding.instance;
    binding.platformDispatcher.implicitView!.reset();
    binding.platformDispatcher.clearTextScaleFactorTestValue();
  }
}

/// Scrolls [finder] into view the way a user would, before a tap or an
/// expectation. At large text sizes content moves below the fold (or off the
/// side of a horizontal strip), and lazy lists do not build what is off-screen
/// at all, so a test must scroll first, just like a thumb.
Future<void> scrollIntoView(
  WidgetTester tester,
  Finder finder, {
  Axis axis = Axis.vertical,
}) async {
  if (finder.evaluate().isEmpty) {
    // Not built: it is off-screen in a lazy list, above or below. Go back to
    // the start, then scroll forward until it appears.
    final scrollable =
        find
            .byWidgetPredicate(
              (w) =>
                  w is Scrollable &&
                  axisDirectionToAxis(w.axisDirection) == axis,
            )
            .first;
    final position = tester.state<ScrollableState>(scrollable).position;
    position.jumpTo(position.minScrollExtent);
    await tester.pump();
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(finder, 120, scrollable: scrollable);
    }
  }
  // Leave a widget alone when a tap on its centre would reach it, so tests
  // that never needed scrolling (the as-written run) see exactly the same
  // layout as before. On screen is not enough: a fixed bar (a Save button
  // along the bottom) can cover it.
  final view = tester.view;
  final screen = Offset.zero & (view.physicalSize / view.devicePixelRatio);
  final rect = tester.getRect(finder.first);
  if (screen.contains(rect.topLeft) && screen.contains(rect.bottomRight)) {
    final target = tester.renderObject(finder.first);
    final hit = tester.hitTestOnBinding(rect.center);
    if (hit.path.any((entry) => entry.target == target)) return;
  }
  // Centred, so what sits just below it (hints, helper text) shows too.
  await Scrollable.ensureVisible(tester.element(finder.first), alignment: 0.5);
  await tester.pump();
}

/// `testWidgets`, run as written and again at large and largest text.
void testScreen(
  String description,
  WidgetTesterCallback callback, {
  bool? skip,
  Timeout? timeout,
}) {
  testWidgets(
    description,
    callback,
    skip: skip,
    timeout: timeout,
    variant: const TextStressVariant(),
  );
}
