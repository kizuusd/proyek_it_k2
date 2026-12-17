import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shop_app/constants.dart';
import 'package:shop_app/theme.dart';

void main() {
  testWidgets('Dark mode keeps labels and status text readable', (tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.darkTheme, home: const Scaffold()),
    );
    final context = tester.element(find.byType(Scaffold));
    final input = Theme.of(context).inputDecorationTheme;

    void check(Color text, Color background) {
      final ink = Color.alphaBlend(text, background);
      final ratio = (ink.computeLuminance() + .05) /
          (background.computeLuminance() + .05);
      expect(ratio, greaterThanOrEqualTo(4.5), reason: '$text on $background');
    }

    for (final text in [
      context.inkColor,
      context.mutedColor,
      context.actionColor,
      input.hintStyle!.color!,
      input.labelStyle!.color!,
    ]) {
      check(text, context.panelColor);
      check(text, context.pageColor);
    }
    for (final (text, tint) in const [
      (0xFF047857, 0xFFECFDF5),
      (0xFF1D4ED8, 0xFFEFF6FF),
      (0xFFDC2626, 0xFFFEE2E2),
      (0xFFD97706, 0xFFFFFBEB),
      (0xFF6B21A8, 0xFFF3E8FF),
    ]) {
      final foreground = context.adaptiveColor(Color(text));
      check(foreground, context.adaptiveColor(Color(tint)));
      check(foreground, Color.alphaBlend(
        Color(text).withValues(alpha: .12),
        context.panelColor,
      ));
    }
  });
}
