import 'package:shop_app/constants.dart';
import 'package:flutter/material.dart';

import '../models/user_model.dart';
import '../services/transaction_service.dart';

const _ink = Color(0xFF232039);
const _purple = Color(0xFF6441A5);
const _muted = Color(0xFF625D70);

class SalesDashboard extends StatefulWidget {
  const SalesDashboard({required this.user, super.key});

  final UserModel user;

  @override
  State<SalesDashboard> createState() => _SalesDashboardState();
}

class _SalesDashboardState extends State<SalesDashboard> {
  int days = 7;
  int selected = 6;
  late DateTime start;
  late DateTime end;
  late Future<List<SalesTransaction>> report;

  String _ymd(DateTime value) => value.toIso8601String().split('T').first;
  String _date(DateTime value) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    return '${value.day} ${months[value.month - 1]}';
  }

  void _load(int period) {
    days = period;
    selected = period == 7 ? 6 : 3;
    final now = DateTime.now().toUtc().add(const Duration(hours: 7));
    end = DateTime.utc(now.year, now.month, now.day);
    start = end.subtract(Duration(days: days - 1));
    final user = widget.user;
    report = user.isSales && user.id == null
        ? Future.error(StateError('Sesi Sales tidak memiliki ID akun.'))
        : TransactionService.fetchSalesReport(
            _ymd(start),
            _ymd(end),
            salesId: user.isSales ? user.id : null,
          );
  }

  @override
  void initState() {
    super.initState();
    _load(7);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 940),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Penjualan',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: context.adaptiveColor(_ink),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Perbarui laporan',
                    icon: const Icon(Icons.refresh),
                    onPressed: () => setState(() => _load(days)),
                  ),
                ],
              ),
              Text(
                '${_date(start)} ${start.year} – ${_date(end)} ${end.year} · WIB',
                style: TextStyle(color: context.adaptiveColor(_muted)),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  for (final period in [7, 28])
                    ChoiceChip(
                      label: Text(period == 7 ? '7 hari' : '4 minggu'),
                      selected: days == period,
                      onSelected: (_) {
                        if (days != period) setState(() => _load(period));
                      },
                    ),
                ],
              ),
              const SizedBox(height: 14),
              FutureBuilder<List<SalesTransaction>>(
                future: report,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const LinearProgressIndicator();
                  }
                  if (snapshot.hasError) {
                    return _panel(
                      child: Column(
                        children: [
                          const Text('Data penjualan belum dapat dimuat.'),
                          TextButton(
                            onPressed: () => setState(() => _load(days)),
                            child: const Text('Coba lagi'),
                          ),
                        ],
                      ),
                    );
                  }
                  return _charts(snapshot.data!);
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _charts(List<SalesTransaction> transactions) {
    final step = days == 7 ? 1 : 7;
    final buckets = List<int>.filled(days ~/ step, 0);
    final products = <int, int>{};
    final names = <int, String>{};
    var count = 0;
    var omzet = 0;
    for (final tx in transactions) {
      if (tx.statusVerifikasi != StatusVerifikasiTransaksi.disetujui) continue;
      final date = DateTime.tryParse('${tx.tanggal}T00:00:00Z');
      if (date == null || date.isBefore(start) || date.isAfter(end)) continue;
      count++;
      omzet += tx.total;
      buckets[date.difference(start).inDays ~/ step] += tx.total;
      for (final item in tx.items) {
        products.update(
          item.productId,
          (v) => v + item.subtotal,
          ifAbsent: () => item.subtotal,
        );
        names.putIfAbsent(item.productId, () => item.namaBarang);
      }
    }
    final ranking = products.entries.toList()
      ..sort((a, b) {
        final byRevenue = b.value.compareTo(a.value);
        return byRevenue != 0 ? byRevenue : a.key.compareTo(b.key);
      });
    final peak = buckets.reduce((a, b) => a > b ? a : b);
    const rp = TransactionService.formatRp;
    final firstDay = start.add(Duration(days: selected * step));
    final periodLabel = step == 1
        ? _date(firstDay)
        : '${_date(firstDay)} – ${_date(firstDay.add(const Duration(days: 6)))}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _panel(
          color: const Color(0xFF352551),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Omzet disetujui',
                style: TextStyle(color: Colors.white70),
              ),
              Text(
                rp(omzet),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Divider(color: Colors.white24, height: 26),
              Wrap(
                spacing: 28,
                runSpacing: 8,
                children: [
                  Text(
                    '$count transaksi disetujui',
                    style: const TextStyle(color: Colors.white),
                  ),
                  Text(
                    'Rata-rata  ${count == 0 ? '—' : rp((omzet / count).round())}',
                    style: const TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (count == 0)
          _panel(
            child: const Text(
              'Belum ada transaksi disetujui pada periode ini.',
            ),
          )
        else ...[
          _panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _title(step == 1 ? 'Omzet harian' : 'Omzet mingguan'),
                Text(
                  '$periodLabel · ${rp(buckets[selected])}',
                  style: TextStyle(color: context.adaptiveColor(_purple)),
                ),
                const SizedBox(height: 18),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < buckets.length; i++)
                      Expanded(
                        child: Builder(
                          builder: (context) {
                            final day = start.add(Duration(days: i * step));
                            final label = '${_date(day)} · ${rp(buckets[i])}';
                            return Semantics(
                              button: true,
                              selected: selected == i,
                              label: label,
                              child: Tooltip(
                                message: label,
                                child: InkWell(
                                  onTap: () => setState(() => selected = i),
                                  child: Column(
                                    children: [
                                      SizedBox(
                                        height: 112,
                                        child: Align(
                                          alignment: Alignment.bottomCenter,
                                          child: FractionallySizedBox(
                                            widthFactor: .52,
                                            child: Container(
                                              height: peak == 0
                                                  ? 0
                                                  : 112 * buckets[i] / peak,
                                              decoration: BoxDecoration(
                                                color: selected == i
                                                    ? context.adaptiveColor(_purple)
                                                    : context.isDark
                                                        ? const Color(0xFF806AA3)
                                                        : const Color(0xFFB6A0D6),
                                                borderRadius:
                                                    const BorderRadius.vertical(
                                                      top: Radius.circular(4),
                                                    ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const Divider(height: 1),
                                      Padding(
                                        padding: const EdgeInsets.only(top: 6),
                                        child: Text(
                                          _date(day),
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _title('Produk dengan omzet tertinggi'),
                if (ranking.isEmpty)
                  const Text('Detail produk belum tersedia.'),
                for (final entry in ranking.take(5))
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(names[entry.key]!)),
                            const SizedBox(width: 8),
                            Text(rp(entry.value)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                          value: ranking.first.value == 0
                              ? 0
                              : entry.value / ranking.first.value,
                          color: context.adaptiveColor(_purple),
                          backgroundColor: context.adaptiveColor(const Color(0xFFEFEAF5)),
                          minHeight: 6,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _title(String text) => Text(
    text,
    style: TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.bold,
      color: context.adaptiveColor(_ink),
    ),
  );
  Widget _panel({required Widget child, Color? color}) =>
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: color ?? context.panelColor,
          borderRadius: BorderRadius.circular(16),
        ),
        child: child,
      );
}
