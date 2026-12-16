import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shop_app/services/transaction_service.dart';
import 'package:shop_app/widgets/sales_income_summary.dart';

void main() {
  testWidgets('Grafik margin responsif, rugi, omzet kosong dan HPP sebagian', (
    tester,
  ) async {
    await (FontLoader('Muli')
          ..addFont(rootBundle.load('assets/fonts/muli/Muli.ttf'))
          ..addFont(rootBundle.load('assets/fonts/muli/Muli-Bold.ttf')))
        .load();
    final income = SalesIncome()
      ..gross = 1358000
      ..omzet = 1358000
      ..cost = 1115000
      ..estimated = true;
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Future<void> render(double width) async {
      await tester.binding.setSurfaceSize(Size(width, 900));
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Muli'),
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SalesIncomeSummary(
                  income: income,
                  pendingCount: 0,
                  isManager: true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    for (final width in [320.0, 390.0, 768.0, 1280.0]) {
      await render(width);
      expect(find.text('17,9%'), findsOneWidget);
      expect(find.text('Rp 243.000'), findsOneWidget);
      expect(find.textContaining('Estimasi'), findsOneWidget);
      expect(
        tester
            .widget<CircularProgressIndicator>(
              find.byType(CircularProgressIndicator),
            )
            .value,
        closeTo(243 / 1358, 0.00001),
      );
    }
    income
      ..estimated = false
      ..cost = 2037000;
    await render(320);
    expect(find.text('-50,0%'), findsOneWidget);
    income
      ..gross = 0
      ..omzet = 0
      ..cost = 0;
    await render(320);
    expect(find.text('—'), findsOneWidget);
    income.missing.add('Produk contoh');
    await render(320);
    await tester.tap(find.text('Cek 1 HPP kosong'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Produk contoh'), findsOneWidget);
  });
}
