import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../../constants.dart';
import '../../providers/auth_provider.dart';
import '../../services/attendance_service.dart';
import '../../widgets/attendance_hours_dialog.dart';
import '../../widgets/attendance_break.dart';
import '../../widgets/location_map.dart';
import '../../widgets/attendance_location_detail.dart';
import '../../widgets/report_date_filter.dart';

class FR08AbsensiScreen extends StatefulWidget {
  const FR08AbsensiScreen({Key? key}) : super(key: key);

  @override
  State<FR08AbsensiScreen> createState() => _FR08AbsensiScreenState();
}

class _FR08AbsensiScreenState extends State<FR08AbsensiScreen> {
  List<AttendanceRecord> _records = [];
  Map<int, String> _salesOptions = {};
  AttendanceRecord? _todayRecord;
  Future<AttendanceHours?>? _attendanceHours;
  bool _isLoading = true;
  bool _isSubmitting = false;
  bool _isPickingPhoto = false;
  Uint8List? _attendancePhoto;

  final TextEditingController _noteCtrl = TextEditingController();
  String _statusFilter = 'Semua'; // Semua, Hadir, Terlambat, Izin, Sakit, Alpa
  int? _selectedSalesFilter;
  DateTimeRange? _selectedPeriod;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final authProvider = context.read<AuthProvider>();
    final user = authProvider.currentUser;
    final isManager = user?.isManager ?? false;
    if (user?.isSales == true) {
      _attendanceHours = AttendanceService.fetchHours()
          .then<AttendanceHours?>((hours) => hours, onError: (Object _) => null);
    }

    final fetched = await AttendanceService.fetchAttendances(
      salesId: isManager ? null : user?.id,
    );
    AttendanceRecord? today;
    if (!isManager && user?.id != null) {
      today = await AttendanceService.fetchTodayAttendance(user!.id!);
    }

    final salesOptions = <int, String>{};
    if (user?.isSuperAdmin == true) {
      for (final record in fetched) {
        salesOptions.putIfAbsent(record.salesId, () => record.salesName);
      }
    } else if (isManager) {
      final allUsers = await authProvider.getAllUsers();
      for (final user in allUsers.where((user) => user.isSales && user.id != null)) {
        salesOptions[user.id!] = user.name;
      }
    }

    if (mounted) {
      setState(() {
        _records = fetched;
        _todayRecord = today;
        _salesOptions = salesOptions;
        if (!_salesOptions.containsKey(_selectedSalesFilter)) {
          _selectedSalesFilter = null;
        }
        _isLoading = false;
      });
    }
  }

  List<AttendanceRecord> _filteredRecords({required bool isManager}) {
    return _records.where((r) {
      if (_statusFilter != 'Semua' &&
          r.statusLabel.toLowerCase() != _statusFilter.toLowerCase()) {
        return false;
      }
      if (_selectedSalesFilter != null && r.salesId != _selectedSalesFilter) {
        return false;
      }
      return !isManager || ReportDateFilter.includes(r.tanggal, _selectedPeriod);
    }).toList();
  }

  Future<void> _pickAttendancePhoto() async {
    setState(() => _isPickingPhoto = true);
    try {
      final source = await showModalBottomSheet<ImageSource>(
        context: context,
        builder: (sheetContext) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Ambil Foto'),
                onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Pilih dari Galeri'),
                onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
              ),
            ],
          ),
        ),
      );
      if (source == null || !mounted) return;
      attendanceDebug.event('Membuka sumber foto: ${source.name}');
      final image = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 80,
      );
      if (image == null || !mounted) return;
      if (await image.length() > AttendanceEvidence.maxPhotoBytes) {
        throw Exception('Ukuran foto maksimal 900 KB. Pilih foto lain.');
      }
      final bytes = await image.readAsBytes();
      attendanceDebug.event('Foto bukti siap');
      if (mounted) setState(() => _attendancePhoto = bytes);
    } catch (error) {
      attendanceDebug.failure('Memilih foto bukti', error);
      if (!mounted) return;
      final message = error is Exception && error.toString().startsWith('Exception: ')
          ? error.toString().substring(11)
          : 'Foto tidak bisa dibuka. Periksa izin kamera atau pilih foto lain.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _isPickingPhoto = false);
    }
  }

  Future<AttendanceEvidence> _collectAttendanceEvidence() async {
    final photo = _attendancePhoto;
    if (photo == null) throw Exception('Pilih foto bukti absensi terlebih dahulu.');
    if (!await Geolocator.isLocationServiceEnabled()) {
      attendanceDebug.event('Layanan lokasi perangkat nonaktif');
      throw Exception('Aktifkan layanan lokasi (GPS), lalu coba lagi.');
    }
    var permission = await Geolocator.checkPermission();
    attendanceDebug.event('Izin lokasi: ${permission.name}');
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      attendanceDebug.event('Hasil permintaan izin lokasi: ${permission.name}');
    }
    if (permission == LocationPermission.deniedForever) {
      throw Exception('Izinkan akses lokasi di pengaturan aplikasi, lalu coba lagi.');
    }
    if (permission == LocationPermission.denied) {
      throw Exception('Izin lokasi diperlukan untuk absensi.');
    }
    final gpsTimer = Stopwatch()..start();
    attendanceDebug.event('Mengambil lokasi GPS (batas 20 detik)');
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      attendanceDebug.event('Lokasi GPS diperoleh (${gpsTimer.elapsedMilliseconds} ms)');
      return AttendanceEvidence(
        photo: photo,
        latitude: position.latitude,
        longitude: position.longitude,
      );
    } on TimeoutException catch (error) {
      attendanceDebug.failure('Mengambil GPS setelah ${gpsTimer.elapsedMilliseconds} ms', error);
      throw Exception('Lokasi belum ditemukan. Coba lagi di area dengan sinyal GPS yang lebih baik.');
    }
  }

  Future<void> _handleCheckIn() async {
    final user = context.read<AuthProvider>().currentUser;
    if (user == null || user.id == null) return;

    attendanceDebug.event('Check-in dimulai');
    setState(() => _isSubmitting = true);
    try {
      final evidence = await _collectAttendanceEvidence();
      if (!mounted) return;
      final record = await AttendanceService.checkIn(
        salesId: user.id!,
        salesName: user.name,
        salesEmail: user.email,
        isActiveAccount: user.isActive && !user.isSuspended,
        catatan: _noteCtrl.text.trim(),
        evidence: evidence,
      );
      attendanceDebug.event('Check-in berhasil disimpan');
      if (!mounted) return;
      _noteCtrl.clear();
      _attendancePhoto = null;
      await _loadData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Check-in berhasil pada ${record.checkinTime ?? '-'} WIB (${record.statusLabel}).',
          ),
          backgroundColor: const Color(0xFF047857),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      attendanceDebug.failure('Check-in', e);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: context.dangerFill,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _handleCheckOut() async {
    final user = context.read<AuthProvider>().currentUser;
    if (user == null || user.id == null) return;

    attendanceDebug.event('Check-out dimulai');
    setState(() => _isSubmitting = true);
    try {
      final evidence = await _collectAttendanceEvidence();
      if (!mounted) return;
      final record = await AttendanceService.checkOut(
        salesId: user.id!,
        salesEmail: user.email,
        evidence: evidence,
      );
      attendanceDebug.event('Check-out berhasil disimpan');
      if (!mounted) return;
      _attendancePhoto = null;
      await _loadData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Check-out berhasil pada ${record.checkoutTime ?? '-'} WIB (Durasi: ${record.formattedDurasi}).',
          ),
          backgroundColor: const Color(0xFF1D4ED8),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      attendanceDebug.failure('Check-out', e);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: context.dangerFill,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showCorrectionDialog(AttendanceRecord record) {
    final user = context.read<AuthProvider>().currentUser;
    if (user == null || !user.isManager) return;

    final formKey = GlobalKey<FormState>();
    String selectedStatus = ['hadir', 'terlambat', 'izin', 'sakit', 'alfa'].contains(record.status)
        ? record.status
        : 'hadir';
    final inCtrl = TextEditingController(text: record.checkinTime ?? '');
    final outCtrl = TextEditingController(text: record.checkoutTime ?? '');
    final reasonCtrl = TextEditingController();
    bool saving = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          backgroundColor: context.panelColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              Icon(Icons.edit_calendar_rounded, color: context.actionColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Koreksi Absensi: ${record.salesName}',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: context.inkColor),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tanggal: ${record.tanggal}',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: context.mutedColor),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: selectedStatus,
                    decoration: InputDecoration(
                      labelText: 'Status Kehadiran',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'hadir', child: Text('Hadir')),
                      DropdownMenuItem(value: 'terlambat', child: Text('Terlambat')),
                      DropdownMenuItem(value: 'izin', child: Text('Izin')),
                      DropdownMenuItem(value: 'sakit', child: Text('Sakit')),
                      DropdownMenuItem(value: 'alfa', child: Text('Alpa')),
                    ],
                    onChanged: (v) {
                      if (v != null) setDialogState(() => selectedStatus = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: inCtrl,
                          decoration: InputDecoration(
                            labelText: 'Jam Check-In',
                            hintText: '08:00',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          controller: outCtrl,
                          decoration: InputDecoration(
                            labelText: 'Jam Check-Out',
                            hintText: '17:00',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: reasonCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'Alasan Koreksi *',
                      hintText: 'Misal: Sales lupa menekan check-out saat pulang',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Alasan koreksi wajib diisi' : null,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: kPrimaryColor,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: saving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() => saving = true);
                      try {
                        final nav = Navigator.of(ctx);
                        await AttendanceService.correctAttendance(
                          attendanceId: record.id,
                          actorId: user.id ?? 2,
                          actorEmail: user.email,
                          actorName: user.name,
                          status: selectedStatus,
                          checkinTime: inCtrl.text.trim(),
                          checkoutTime: outCtrl.text.trim(),
                          reason: reasonCtrl.text.trim(),
                        );
                        if (!mounted) return;
                        nav.pop();
                        await _loadData();
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Koreksi absensi disimpan ke audit trail.'),
                            backgroundColor: Color(0xFF047857),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      } catch (e) {
                        setDialogState(() => saving = false);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(e.toString().replaceFirst('Exception: ', '')),
                            backgroundColor: context.dangerFill,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    },
              child: saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : const Text('Simpan Koreksi', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showCorrectionHistoryDialog(AttendanceRecord record) async {
    final logs = await AttendanceService.fetchCorrections(record.id);
    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: context.panelColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Icon(Icons.history_rounded, color: context.actionColor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Jejak Koreksi (${record.tanggal})',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: context.inkColor),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 420,
          child: logs.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'Belum ada riwayat koreksi untuk catatan absensi ini.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.mutedColor, fontSize: 13),
                  ),
                )
              : ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 340),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: logs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final c = logs[i];
                      return Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: context.adaptiveColor(const Color(0xFFF8FAFC)),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: context.adaptiveColor(const Color(0xFFE2E8F0))),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Status: ${c.oldStatus} → ${c.newStatus}',
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                            ),
                            Text(
                              'Masuk: ${c.oldCheckinTime ?? '-'} → ${c.newCheckinTime ?? '-'} | Pulang: ${c.oldCheckoutTime ?? '-'} → ${c.newCheckoutTime ?? '-'}',
                              style: TextStyle(fontSize: 11.5, color: context.mutedColor),
                            ),
                            const SizedBox(height: 4),
                            Text('Alasan: ${c.reason}', style: const TextStyle(fontSize: 12)),
                            const SizedBox(height: 2),
                            Text(
                              'Korektor: ${c.correctedByName}',
                              style: TextStyle(fontSize: 10.5, color: context.mutedColor),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tutup')),
        ],
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'hadir':
        return const Color(0xFF047857);
      case 'terlambat':
        return const Color(0xFFD97706);
      case 'izin':
      case 'sakit':
        return const Color(0xFF1D4ED8);
      case 'alfa':
      default:
        return const Color(0xFFDC2626);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final user = authProvider.currentUser;
    final isManager = user?.isManager ?? false;
    final filtered = _filteredRecords(isManager: isManager);
    final summaryRecords = isManager ? filtered : _records;

    final hadirCount = summaryRecords.where((r) => r.status == 'hadir').length;
    final lateCount = summaryRecords.where((r) => r.status == 'terlambat').length;
    final izinCount = summaryRecords.where((r) => r.status == 'izin' || r.status == 'sakit').length;

    return Scaffold(
      backgroundColor: context.pageColor,
      appBar: AppBar(
        title: Text(
          isManager ? 'Rekap Absensi Sales' : 'Absensi Sales',
          style: TextStyle(color: context.inkColor, fontWeight: FontWeight.bold),
        ),
        backgroundColor: context.panelColor,
        elevation: 0,
        iconTheme: IconThemeData(color: context.inkColor),
        actions: [
          if (isManager)
            IconButton(
              icon: Icon(Icons.schedule_outlined, color: context.actionColor),
              tooltip: 'Pengaturan Jam Absensi',
              onPressed: () async {
                final saved = await showDialog<bool>(
                  context: context,
                  builder: (_) => const AttendanceHoursDialog(),
                );
                if (saved == true && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Jam absensi berhasil disimpan.')),
                  );
                }
              },
            ),
          IconButton(
            icon: Icon(Icons.refresh_rounded, color: context.actionColor),
            tooltip: 'Segarkan',
            onPressed: _loadData,
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: context.actionColor))
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (!isManager) ...[
                    FutureBuilder<AttendanceHours?>(
                      future: _attendanceHours,
                      builder: (context, snapshot) {
                        final hours = snapshot.data;
                        if (hours == null) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            'Batas check-in ${hours.checkinDeadline} WIB'
                            '${hours.checkoutEarliest == null ? '' : '\nCheck-out mulai ${hours.checkoutEarliest} WIB'}',
                          ),
                        );
                      },
                    ),
                    _buildSalesCheckInOutCard(),
                    const SizedBox(height: 16),
                  ] else ...[
                    _buildAdminSummaryAndFilters(
                      hadirCount, lateCount, izinCount, isAdmin: user?.isAdmin == true,
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Filter Status Chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: ['Semua', 'Hadir', 'Terlambat', 'Izin', 'Sakit', 'Alpa'].map((st) {
                        final selected = _statusFilter == st;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(st, style: const TextStyle(fontSize: 11.5)),
                            selected: selected,
                            onSelected: (_) => setState(() => _statusFilter = st),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 12),

                  Text(
                    isManager
                        ? 'Daftar Kehadiran Sales (${filtered.length})'
                        : 'Riwayat Absensi Saya (${filtered.length})',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: context.inkColor,
                    ),
                  ),
                  const SizedBox(height: 10),

                  if (filtered.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 36),
                      decoration: BoxDecoration(
                        color: context.panelColor,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        children: [
                          Icon(Icons.event_busy_outlined, size: 42, color: context.mutedColor),
                          const SizedBox(height: 8),
                          Text(
                            'Belum ada data absensi pada filter ini.',
                            style: TextStyle(fontSize: 13, color: context.mutedColor),
                          ),
                        ],
                      ),
                    )
                  else
                    ...filtered.map((rec) => _buildAttendanceCard(rec, isManager)),
                ],
              ),
            ),
    );
  }

  Widget _buildSalesCheckInOutCard() {
    final hasCheckedIn = _todayRecord?.checkinAt != null;
    final hasCheckedOut = _todayRecord?.checkoutAt != null;
    final todayStr = AttendanceService.todayYmd();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: context.panelColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.adaptiveColor(const Color(0xFFE2E8F0))),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: context.adaptiveColor(const Color(0xFFECFDF5)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.fingerprint_rounded, color: context.adaptiveColor(const Color(0xFF047857)), size: 26),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Status Absensi Hari Ini',
                      style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, color: context.inkColor),
                    ),
                    Text(
                      'Tanggal: $todayStr • Waktu Server (WIB)',
                      style: TextStyle(fontSize: 11.5, color: context.mutedColor),
                    ),
                  ],
                ),
              ),
              if (_todayRecord != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _statusColor(_todayRecord!.status).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _todayRecord!.statusLabel,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: context.adaptiveColor(_statusColor(_todayRecord!.status)),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.adaptiveColor(const Color(0xFFF8FAFC)),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.adaptiveColor(const Color(0xFFE2E8F0))),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Check-In', style: TextStyle(fontSize: 11, color: context.mutedColor)),
                      const SizedBox(height: 2),
                      Text(
                        hasCheckedIn ? '${_todayRecord!.checkinTime ?? '-'} WIB' : 'Belum Check-In',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: context.inkColor),
                      ),
                    ],
                  ),
                ),
                Container(width: 1, height: 28, color: context.adaptiveColor(const Color(0xFFE2E8F0))),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Check-Out', style: TextStyle(fontSize: 11, color: context.mutedColor)),
                      const SizedBox(height: 2),
                      Text(
                        hasCheckedOut ? '${_todayRecord!.checkoutTime ?? '-'} WIB' : 'Belum Check-Out',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: context.inkColor),
                      ),
                    ],
                  ),
                ),
                if (hasCheckedOut) ...[
                  Container(width: 1, height: 28, color: context.adaptiveColor(const Color(0xFFE2E8F0))),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Durasi', style: TextStyle(fontSize: 11, color: context.mutedColor)),
                      const SizedBox(height: 2),
                      Text(
                        _todayRecord!.formattedDurasi,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: context.adaptiveColor(const Color(0xFF047857)),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (!hasCheckedIn) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _noteCtrl,
              decoration: InputDecoration(
                labelText: 'Catatan Kehadiran (Opsional)',
                hintText: 'Misal: Mulai kanvas area Surabaya Barat',
                filled: true,
                fillColor: context.adaptiveColor(const Color(0xFFF8FAFC)),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
            ),
          ],
          if (!hasCheckedOut) ...[
            const SizedBox(height: 12),
            if (_attendancePhoto != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.memory(
                  _attendancePhoto!,
                  height: 120,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, error, stackTrace) => const Text('Foto ini tidak dapat ditampilkan.'),
                ),
              ),
            OutlinedButton.icon(
              onPressed: _isSubmitting || _isPickingPhoto ? null : _pickAttendancePhoto,
              icon: const Icon(Icons.add_a_photo_outlined),
              label: Text(_attendancePhoto == null ? 'Tambah Foto Absensi' : 'Ganti Foto Absensi'),
            ),
            Text(
              _isSubmitting ? 'Mengambil lokasi dan mengirim bukti…' : 'Lokasi diambil saat Anda mengirim absensi.',
              style: TextStyle(fontSize: 12, color: context.mutedColor),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF047857),
                    disabledBackgroundColor: context.isDark ? null : Colors.grey.shade300,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _isSubmitting || _isPickingPhoto || hasCheckedIn || _attendancePhoto == null
                      ? null
                      : _handleCheckIn,
                  icon: const Icon(Icons.login_rounded, color: Colors.white, size: 18),
                  label: Text(
                    hasCheckedIn ? 'Sudah Check-In' : 'Check-In',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFDC2626),
                    disabledBackgroundColor: context.isDark ? null : Colors.grey.shade300,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _isSubmitting || _isPickingPhoto || !hasCheckedIn || hasCheckedOut || _attendancePhoto == null
                      ? null
                      : _handleCheckOut,
                  icon: const Icon(Icons.logout_rounded, color: Colors.white, size: 18),
                  label: Text(
                    hasCheckedOut ? 'Sudah Check-Out' : 'Check-Out',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 28),
          AttendanceBreak(checkedIn: hasCheckedIn, checkedOut: hasCheckedOut, busy: _isSubmitting),
        ],
      ),
    );
  }

  Widget _buildAdminSummaryAndFilters(
    int hadir,
    int terlambat,
    int izin, {
    required bool isAdmin,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.panelColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.adaptiveColor(const Color(0xFFE2E8F0))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _statChip('Hadir', '$hadir', const Color(0xFF047857), context.adaptiveColor(const Color(0xFFECFDF5))),
              const SizedBox(width: 8),
              _statChip('Terlambat', '$terlambat', const Color(0xFFD97706), context.adaptiveColor(const Color(0xFFFFFBEB))),
              const SizedBox(width: 8),
              _statChip('Izin/Sakit', '$izin', const Color(0xFF1D4ED8), context.adaptiveColor(const Color(0xFFEFF6FF))),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Filter Data', style: TextStyle(fontWeight: FontWeight.bold)),
              TextButton(
                onPressed: _selectedSalesFilter == null &&
                        _selectedPeriod == null &&
                        _statusFilter == 'Semua'
                    ? null
                    : () => setState(() {
                          _selectedSalesFilter = null;
                          _selectedPeriod = null;
                          _statusFilter = 'Semua';
                        }),
                child: const Text('Reset Filter'),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<int?>(
                  key: ValueKey(_selectedSalesFilter),
                  initialValue: _selectedSalesFilter,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Filter Sales',
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('Semua Sales')),
                    ..._salesOptions.entries.map(
                      (sales) => DropdownMenuItem<int?>(
                        value: sales.key,
                        child: Text(sales.value, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ],
                  onChanged: (v) => setState(() => _selectedSalesFilter = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ReportDateFilter(
            range: _selectedPeriod,
            lastDate: isAdmin ? DateTime(2030) : null,
            onChanged: (range) => setState(() => _selectedPeriod = range),
          ),
        ],
      ),
    );
  }

  Widget _statChip(String label, String val, Color fg, Color bg) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(val, style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: context.adaptiveColor(fg))),
            Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: context.adaptiveColor(fg))),
          ],
        ),
      ),
    );
  }

  void _showAttendanceEvidence(AttendanceRecord record, {required bool checkout}) {
    final evidence = AttendanceService.fetchEvidence(record.id, checkout: checkout);
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(checkout ? 'Bukti Check-Out' : 'Bukti Check-In'),
        content: SizedBox(
          width: 360,
          child: FutureBuilder<AttendanceEvidence>(
            future: evidence,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text(snapshot.error.toString().replaceFirst('Exception: ', ''));
              }
              final data = snapshot.data;
              if (data == null) {
                return const SizedBox(height: 100, child: Center(child: CircularProgressIndicator()));
              }
              final point = LatLng(data.latitude, data.longitude);
              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(checkout ? 'Lokasi Check-Out' : 'Lokasi Check-In'),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        height: 220,
                        child: FlutterMap(
                          options: MapOptions(
                            backgroundColor: context.adaptiveColor(const Color(0xFFF4F3EE)),
                            initialCenter: point,
                            initialZoom: 17,
                            minZoom: 2,
                            maxZoom: 19,
                            interactionOptions: const InteractionOptions(
                              flags: InteractiveFlag.drag |
                                  InteractiveFlag.pinchZoom |
                                  InteractiveFlag.doubleTapZoom |
                                  InteractiveFlag.scrollWheelZoom,
                            ),
                          ),
                          children: [
                            const StreetMapLayer(),
                            MarkerLayer(
                              markers: [
                                Marker(
                                  point: point,
                                  width: 36,
                                  height: 36,
                                  alignment: const Alignment(0, -0.8),
                                  child: IconButton(
                                    padding: EdgeInsets.zero,
                                    tooltip: 'Detail lokasi absensi',
                                    icon: Icon(Icons.location_on, color: context.actionColor, size: 36),
                                    onPressed: () => showAttendanceLocationDetail(context,
                                      name: record.salesName,
                                      description: checkout ? 'Lokasi Check-Out' : 'Lokasi Check-In',
                                      point: point, record: record,
                                      loadedEvidence: data, loadedCheckout: checkout),
                                  ),
                                ),
                              ],
                            ),
                            const OpenStreetMapAttribution(),
                          ],
                        ),
                      ),
                    ),
                    GoogleMapsButton(point: point),
                    const SizedBox(height: 8),
                    Text(checkout ? 'Foto Check-Out' : 'Foto Check-In'),
                    const SizedBox(height: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 144, maxHeight: 108),
                      child: Image.memory(
                        data.photo,
                        fit: BoxFit.contain,
                        errorBuilder: (_, error, stackTrace) => const Text('Foto tidak dapat ditampilkan.'),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Tutup')),
        ],
      ),
    );
  }

  Widget _buildAttendanceCard(AttendanceRecord rec, bool isManager) {
    final c = _statusColor(rec.status);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isManager ? rec.salesName : rec.tanggal,
                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: context.inkColor),
                      ),
                      if (isManager)
                        Text(
                          rec.tanggal,
                          style: TextStyle(fontSize: 12, color: context.mutedColor),
                        ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: c.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    rec.statusLabel,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: context.adaptiveColor(c)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 14,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.login_rounded, size: 15, color: context.adaptiveColor(const Color(0xFF047857))),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'Masuk: ${rec.checkinTime ?? '-'}',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.logout_rounded, size: 15, color: context.adaptiveColor(const Color(0xFFDC2626))),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'Pulang: ${rec.checkoutTime ?? '-'}',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                  ],
                ),
                Text(
                  rec.formattedDurasi,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.actionColor),
                ),
              ],
            ),
            if (rec.catatanAdmin != null && rec.catatanAdmin!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Catatan: ${rec.catatanAdmin}',
                style: TextStyle(fontSize: 11.5, color: context.mutedColor),
              ),
            ],
            if (rec.hasCheckinEvidence || rec.hasCheckoutEvidence)
              Wrap(
                spacing: 8,
                children: [
                  if (rec.hasCheckinEvidence)
                    TextButton(
                      onPressed: () => _showAttendanceEvidence(rec, checkout: false),
                      child: const Text('Bukti Check-In'),
                    ),
                  if (rec.hasCheckoutEvidence)
                    TextButton(
                      onPressed: () => _showAttendanceEvidence(rec, checkout: true),
                      child: const Text('Bukti Check-Out'),
                    ),
                ],
              ),
            if (isManager || rec.correctionsCount > 0) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (rec.correctionsCount > 0)
                    TextButton.icon(
                      onPressed: () => _showCorrectionHistoryDialog(rec),
                      icon: const Icon(Icons.history_rounded, size: 16),
                      label: Text('Riwayat (${rec.correctionsCount})', style: const TextStyle(fontSize: 12)),
                    ),
                  if (isManager)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => _showCorrectionDialog(rec),
                      icon: const Icon(Icons.edit_outlined, size: 15),
                      label: const Text('Koreksi', style: TextStyle(fontSize: 12)),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
