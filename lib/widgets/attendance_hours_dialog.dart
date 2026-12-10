import 'package:flutter/material.dart';

import '../services/attendance_service.dart';

class AttendanceHoursDialog extends StatefulWidget {
  const AttendanceHoursDialog({super.key});

  @override
  State<AttendanceHoursDialog> createState() => _AttendanceHoursDialogState();
}

class _AttendanceHoursDialogState extends State<AttendanceHoursDialog> {
  AttendanceHours? _hours;
  String? _error;
  bool _busy = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final hours = await AttendanceService.fetchHours();
      if (mounted) setState(() => _hours = hours);
    } catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _message(Object error) =>
      error.toString().replaceFirst('Exception: ', '');

  Future<void> _pickTime({required bool checkout}) async {
    final hours = _hours!;
    final current = checkout
        ? hours.checkoutEarliest ?? '17:00'
        : hours.checkinDeadline;
    final parts = current.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.parse(parts[0]),
        minute: int.parse(parts[1]),
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (!mounted || picked == null) return;
    final time =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    setState(() {
      _error = null;
      _hours = AttendanceHours(
        checkinDeadline: checkout ? hours.checkinDeadline : time,
        checkoutEarliest: checkout ? time : hours.checkoutEarliest,
      );
    });
  }

  Future<void> _save(AttendanceHours hours) async {
    final checkout = hours.checkoutEarliest;
    if (checkout != null && checkout.compareTo(hours.checkinDeadline) <= 0) {
      setState(() => _error = 'Jam check-out harus setelah batas check-in.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AttendanceService.saveHours(hours);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _message(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final hours = _hours;
    return AlertDialog(
      scrollable: true,
      title: const Text('Pengaturan Jam Absensi'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_busy) const LinearProgressIndicator(),
            if (hours != null) ...[
              const Text('Jadwal harian dalam WIB berlaku untuk semua Sales.'),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Batas check-in tepat waktu'),
                subtitle: Text('${hours.checkinDeadline} WIB'),
                trailing: const Icon(Icons.schedule),
                onTap: _busy ? null : () => _pickTime(checkout: false),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Check-out paling awal'),
                subtitle: Text(checkoutLabel(hours)),
                trailing: const Icon(Icons.schedule),
                onTap: _busy ? null : () => _pickTime(checkout: true),
              ),
              if (hours.checkoutEarliest != null)
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                          _hours = AttendanceHours(
                            checkinDeadline: hours.checkinDeadline,
                          );
                          _error = null;
                        }),
                  child: const Text('Hapus batas check-out'),
                ),
            ],
            if (_error case final error?)
              Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Tutup'),
        ),
        if (hours == null && !_busy)
          TextButton(
            onPressed: () {
              setState(() {
                _busy = true;
                _error = null;
              });
              _load();
            },
            child: const Text('Coba lagi'),
          ),
        if (hours != null)
          FilledButton(
            onPressed: _busy ? null : () => _save(hours),
            child: const Text('Simpan'),
          ),
      ],
    );
  }

  String checkoutLabel(AttendanceHours hours) => hours.checkoutEarliest == null
      ? 'Tanpa batas minimum'
      : '${hours.checkoutEarliest} WIB';
}
