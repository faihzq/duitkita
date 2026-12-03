import 'package:flutter/material.dart';
import 'package:duitkita/config/design_tokens.dart';

/// Caps the whole app at a phone-sized column on wide screens (tablets,
/// Chromebooks, landscape), centred on the app background, so cards and forms
/// do not stretch edge to edge.
///
/// MediaQuery's size is narrowed to match, so screens that size themselves
/// from the screen width lay out for the column, not the whole display.
/// Phones are untouched: below [maxWidth] this returns [child] as it is.
class ContentWidth extends StatelessWidget {
  static const double maxWidth = 600;

  final Widget child;

  const ContentWidth({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    if (media.size.width <= maxWidth) return child;
    return ColoredBox(
      color: DT.bg,
      child: Center(
        child: SizedBox(
          width: maxWidth,
          child: MediaQuery(
            data: media.copyWith(size: Size(maxWidth, media.size.height)),
            child: child,
          ),
        ),
      ),
    );
  }
}
