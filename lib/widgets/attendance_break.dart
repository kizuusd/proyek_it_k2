import 'dart:async';
import 'package:flutter/material.dart';
import '../services/sales_position_service.dart';

class AttendanceBreak extends StatefulWidget {
  const AttendanceBreak({super.key, required this.checkedIn, required this.checkedOut,
    required this.busy, this.service = const SalesPositionService()});

  final bool checkedIn;
  final bool checkedOut;
  final bool busy;
  final SalesPositionService service;

  @override
  State<AttendanceBreak> createState() => _AttendanceBreakState();
}

class _AttendanceBreakState extends State<AttendanceBreak> with WidgetsBindingObserver {
  BreakStatus? _status;
  Timer? _timer;
  bool _loading = false;
  String? _error;
  bool get _available => widget.checkedIn && !widget.checkedOut;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_available) _sync();
  }

  @override
  void didUpdateWidget(AttendanceBreak oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.checkedIn != widget.checkedIn || oldWidget.checkedOut != widget.checkedOut) {
      _timer?.cancel();
      _status = null;
      if (_available) _sync();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _available) _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _sync({bool? active}) async {
    if (_loading || !_available) return;
    setState(() { _loading = true; _error = null; });
    _timer?.cancel();
    try {
      final status = await widget.service.dailyBreak(active: active);
      if (!mounted || !_available) return;
      _status = status;
      if (status.running && status.seconds > 0) {
        _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
          if (status.remainingAt(DateTime.now()) == 0) timer.cancel();
          setState(() {});
        });
      }
    } catch (e) {
      _error = e is SalesPositionException ? e.message : 'Gagal memuat waktu istirahat.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final running = _status?.running ?? false;
    final left = _status?.remainingAt(DateTime.now()) ?? 3600;
    final time = '${(left ~/ 60).toString().padLeft(2, '0')}:${(left % 60).toString().padLeft(2, '0')}';
    final label = widget.checkedOut ? 'Jam kerja selesai' : !widget.checkedIn
        ? 'Tersedia setelah check-in' : _error ?? (_loading ? 'Memuat...' :
        left == 0 ? 'Jatah istirahat hari ini habis' : 'Sisa waktu $time');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const Icon(Icons.coffee_outlined, size: 21),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Istirahat · 60 menit per hari', style: Theme.of(context).textTheme.titleSmall),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ])),
      ]),
      if (_available) ...[
        const SizedBox(height: 10),
        LinearProgressIndicator(value: _loading ? null : left / 3600),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: widget.busy || _loading ? null : _error != null ? () => _sync()
              : left == 0 && !running ? null : () => _sync(active: !running),
          icon: Icon(_error != null ? Icons.refresh : running ? Icons.play_arrow : Icons.coffee_outlined),
          label: Text(_error != null ? 'Coba lagi' : running ? 'Akhiri istirahat' : 'Mulai istirahat'),
        ),
      ],
    ]);
  }
}
