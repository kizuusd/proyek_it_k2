import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shop_app/constants.dart';
import 'package:shop_app/providers/auth_provider.dart';
import 'package:shop_app/screens/tracking_sales/fr09_pengajuan_izin_screen.dart';
import 'package:shop_app/theme.dart';

void check(Color text, Color background) {
  final ink = Color.alphaBlend(text, background);
  final ratio = (ink.computeLuminance() + .05) /
      (background.computeLuminance() + .05);
  expect(ratio, greaterThanOrEqualTo(4.5), reason: '$text on $background');
}

void main() {
  testWidgets('Sales name and email contrast with the dark leave request card',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final auth = AuthProvider();
    const email = 'sales@majubersama.com';
    await tester.runAsync(() => auth.login(email, 'password123'));
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: auth,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const FR09PengajuanIzinScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final label in [find.textContaining('Pengaju: '), find.text(email)]) {
      final text = tester.widget<RichText>(
        find.descendant(of: label, matching: find.byType(RichText)),
      );
      final card = tester.element(label).findAncestorWidgetOfExactType<DecoratedBox>()!;
      check(text.text.style!.color!, (card.decoration as BoxDecoration).color!);
    }
  });

  testWidgets('Dark mode keeps labels and status text readable', (tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.darkTheme, home: const Scaffold()),
    );
    final context = tester.element(find.byType(Scaffold));
    final input = Theme.of(context).inputDecorationTheme;
    final theme = Theme.of(context);

    final snack = theme.snackBarTheme;
    for (final fill in [
      snack.backgroundColor!,
      context.warningFill,
      context.dangerFill,
      const Color(0xFF047857),
      const Color(0xFF1D4ED8),
      const Color(0xFF15803D),
    ]) {
      check(snack.contentTextStyle!.color!, fill);
    }
    final button = theme.elevatedButtonTheme.style!;
    const disabled = {WidgetState.disabled};
    check(button.foregroundColor!.resolve(disabled)!,
        button.backgroundColor!.resolve(disabled)!);
    check(context.mutedColor, context.tintColor(Colors.teal.shade50));
    check(context.adaptiveColor(const Color(0xFFD97706)),
        context.tintColor(const Color(0xFFFEF3C7)));
    check(theme.chipTheme.secondaryLabelStyle!.color!,
        theme.chipTheme.secondarySelectedColor!);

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
