import 'package:flutter/material.dart';

import '../constants.dart';
import '../services/transaction_service.dart';

class SalesIncomeSummary extends StatelessWidget {
  const SalesIncomeSummary({
    super.key,
    required this.income,
    required this.pendingCount,
    required this.isManager,
  });

  final SalesIncome income;
  final int pendingCount;
  final bool isManager;

  static const _earnings = Color(0xFF0D9488);

  void _showMissing(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Harga pokok belum tercatat'),
        content: SingleChildScrollView(
          child: Text(
            'Barang berikut belum masuk hitungan pendapatan.\n\n'
            '${income.missing.map((name) => "• $name").join("\n")}\n\n'
            '${isManager ? "Isi harga beli di Master Harga, lalu muat ulang Pendapatan Sales." : "Minta admin melengkapi harga beli di Master Harga."}',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  Widget _chart(BuildContext context, double size) {
    final profit = income.profit;
    final loss = profit != null && profit < 0;
    final complete = income.missing.isEmpty;
    final margin = complete && income.omzet > 0 && profit != null
        ? profit / income.omzet
        : null;
    final percent = margin == null
        ? '—'
        : '${(margin * 100).toStringAsFixed(1).replaceAll(".", ",")}%';
    // A loss is the part of the cost that sales did not cover.
    final ratio = !complete
        ? null
        : loss
        ? -profit / income.cost
        : margin;
    return Semantics(
      label: margin == null ? 'Margin belum tersedia' : 'Margin $percent',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: Padding(
                padding: EdgeInsets.all(size * .06),
                child: CircularProgressIndicator(
                  value: ratio ?? 0,
                  strokeWidth: size * .105,
                  strokeCap: StrokeCap.butt,
                  backgroundColor: ratio == null
                      ? context.mutedColor.withValues(alpha: .16)
                      : kAccentColor,
                  color: loss ? kDangerColor : _earnings,
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: size * .17),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      percent,
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: loss
                            ? Theme.of(context).colorScheme.error
                            : context.inkColor,
                      ),
                    ),
                    Text(
                      'Margin',
                      style: TextStyle(fontSize: 12, color: context.mutedColor),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _composition(BuildContext context, double size) {
    final profit = income.profit;
    final loss = profit != null && profit < 0;
    final partial = income.missing.isNotEmpty && profit != null;
    Widget metric(String label, int? value, Color color, double fontSize) {
      return Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(color: context.mutedColor, fontSize: 13),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value == null
                        ? 'Belum tersedia'
                        : TransactionService.formatRp(value),
                    style: TextStyle(
                      fontSize: value == null ? 15 : fontSize,
                      color: color == kDangerColor
                          ? Theme.of(context).colorScheme.error
                          : context.inkColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return Row(
      children: [
        _chart(context, size),
        SizedBox(width: size * .18),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              metric(
                '${loss ? "Rugi" : "Pendapatan"}${partial ? " sebagian" : " Sales"}',
                profit?.abs(),
                loss ? kDangerColor : _earnings,
                24,
              ),
              const SizedBox(height: 10),
              metric(
                loss
                    ? 'Omzet setelah diskon'
                    : 'Harga pokok${partial ? " sebagian" : ""}',
                loss
                    ? (income.accountedSales ?? income.omzet)
                    : profit == null
                    ? null
                    : income.cost,
                kAccentColor,
                18,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _sales(BuildContext context) {
    Widget line(String label, String amount, {bool strong = false}) {
      final style = TextStyle(
        fontSize: strong ? 15 : 13,
        fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
        color: strong ? context.actionColor : context.inkColor,
      );
      return Row(
        children: [
          Expanded(child: Text(label, style: style)),
          const SizedBox(width: 12),
          Expanded(
            child: FittedBox(
              alignment: Alignment.centerRight,
              fit: BoxFit.scaleDown,
              child: Text(
                amount,
                key: strong ? const ValueKey('approved-omzet') : null,
                style: style,
              ),
            ),
          ),
        ],
      );
    }

    final discount = income.gross - income.omzet;
    return Column(
      children: [
        line('Harga jual', TransactionService.formatRp(income.gross)),
        const SizedBox(height: 6),
        line(
          'Diskon',
          '${discount > 0 ? "− " : ""}${TransactionService.formatRp(discount)}',
        ),
        if ((income.profit ?? 0) < 0)
          line('Harga pokok', TransactionService.formatRp(income.cost)),
        const Divider(height: 20),
        line(
          'Omzet disetujui',
          income.omzet == 0 ? 'Rp0' : TransactionService.formatRp(income.omzet),
          strong: true,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final border = context.mutedColor.withValues(alpha: .18);
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
      decoration: BoxDecoration(
        color: context.panelColor,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, bounds) {
              if (bounds.maxWidth < 620) {
                return Column(
                  children: [
                    _composition(
                      context,
                      (bounds.maxWidth * .35).clamp(78, 116),
                    ),
                    const SizedBox(height: 18),
                    _sales(context),
                  ],
                );
              }
              final size = bounds.maxWidth >= 900 ? 136.0 : 106.0;
              return Row(
                children: [
                  Expanded(child: _composition(context, size)),
                  Container(
                    width: 1,
                    height: size,
                    color: border,
                    margin: const EdgeInsets.symmetric(horizontal: 24),
                  ),
                  Expanded(child: _sales(context)),
                ],
              );
            },
          ),
          Divider(height: 20, color: border),
          DefaultTextStyle.merge(
            style: TextStyle(color: context.mutedColor, fontSize: 12),
            child: Wrap(
              spacing: 20,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Menunggu verifikasi: $pendingCount catatan.'),
                if (income.estimated)
                  const Text(
                    'Estimasi memakai HPP saat ini jika riwayat harga kosong.',
                  ),
                if (income.missing.isNotEmpty)
                  TextButton.icon(
                    onPressed: () => _showMissing(context),
                    icon: const Icon(Icons.info_outline, size: 17),
                    label: Text('Cek ${income.missing.length} HPP kosong'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
