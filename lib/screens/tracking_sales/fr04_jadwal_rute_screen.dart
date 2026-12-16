import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import '../../services/attendance_service.dart';
import '../../widgets/location_map.dart';
import 'package:provider/provider.dart';
import '../../constants.dart';
import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';
import '../../services/auth_service.dart';
import '../../services/route_service.dart';
import '../../services/wib_date.dart';

class FR04PenjadwalanRuteScreen extends StatefulWidget {
  const FR04PenjadwalanRuteScreen({Key? key}) : super(key: key);

  @override
  State<FR04PenjadwalanRuteScreen> createState() => _FR04PenjadwalanRuteScreenState();
}

class _FR04PenjadwalanRuteScreenState extends State<FR04PenjadwalanRuteScreen> {
  List<RouteScheduleItem> _routes = [];
  List<UserModel> _salesList = [];
  bool _isLoading = true;
  int? _salesFilterId;
<<<<<<< HEAD
  String? _dateFilter;
  bool _showAllDates = false;
=======
  // Diinisialisasi langsung dengan tanggal hari ini.
  // Nilai '' (string kosong) digunakan saat pengguna memilih "Semua Tanggal".
  late String _dateFilter;
>>>>>>> ff0f4245c0711a0a1e1fd3b8544011bebffe2502
  String _statusFilter = 'Semua';

  @override
  void initState() {
    super.initState();
    _dateFilter = RouteService.todayYmd();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final user = context.read<AuthProvider>().currentUser;
    final isManager = user?.isManager ?? false;

    final fetchedRoutes = await RouteService.fetchRoutes(
      salesId: isManager ? null : user?.id,
    );

    List<UserModel> salesUsers = [];
    if (isManager) {
      final allUsers = await AuthService().getAllUsers();
      salesUsers = allUsers.where((u) => u.isSales && u.id != null).toList();
    }

    if (mounted) {
      setState(() {
        _routes = fetchedRoutes;
        _salesList = salesUsers;
        if (!salesUsers.any((sales) => sales.id == _salesFilterId)) {
          _salesFilterId = null;
        }
        _isLoading = false;
      });
    }
  }

  List<RouteScheduleItem> _filteredRoutes() {
    return _routes.where((r) {
      if (_salesFilterId != null && r.salesId != _salesFilterId) return false;
      if (_dateFilter.isNotEmpty && r.tanggal != _dateFilter) return false;
      if (_statusFilter != 'Semua' &&
          r.statusLabel.toLowerCase() != _statusFilter.toLowerCase()) {
        return false;
      }
      return true;
    }).toList();
  }

  void _showRouteFormDialog({RouteScheduleItem? editing}) {
    final user = context.read<AuthProvider>().currentUser;
    if (user == null || !user.isManager) return;

    final activeSales = _salesList.where((s) => s.isActive && !s.isSuspended).toList();
    if (activeSales.isEmpty && editing == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tidak ada Sales aktif yang tersedia untuk dijadwalkan.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final formKey = GlobalKey<FormState>();
    int selectedSalesId = editing?.salesId ?? activeSales.first.id ?? 3;
    final tanggalCtrl = TextEditingController(
      text: editing?.tanggal ?? (_dateFilter.isNotEmpty ? _dateFilter : RouteService.todayYmd()),
    );
    final startCtrl = TextEditingController(text: editing?.waktuMulai ?? '09:00');
    final endCtrl = TextEditingController(text: editing?.waktuSelesai ?? '10:00');
    final tujuanCtrl = TextEditingController(text: editing?.namaTujuan ?? '');
    final jalurCtrl = TextEditingController(text: editing?.jalur ?? '');
    final alamatCtrl = TextEditingController(text: editing?.alamatTujuan ?? '');
    final urutanCtrl = TextEditingController(text: (editing?.urutan ?? 1).toString());
    final catatanCtrl = TextEditingController(text: editing?.catatan ?? '');
    final alasanUbahCtrl = TextEditingController();
    bool saving = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          backgroundColor: context.panelColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              Icon(Icons.alt_route_rounded, color: context.actionColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  editing == null ? 'Buat Jadwal Kunjungan' : 'Edit Jadwal Kunjungan',
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: context.inkColor),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 440,
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<int>(
                      initialValue: activeSales.any((s) => s.id == selectedSalesId)
                          ? selectedSalesId
                          : (activeSales.isNotEmpty ? activeSales.first.id : null),
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: 'Sales Bertugas (Aktif) *',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      items: activeSales
                          .map(
                            (s) => DropdownMenuItem<int>(
                              value: s.id,
                              child: Text('${s.name} (${s.displayKodeSales})', overflow: TextOverflow.ellipsis),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setDialogState(() => selectedSalesId = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextFormField(
                            controller: tanggalCtrl,
                            readOnly: true,
                            decoration: InputDecoration(
                              labelText: 'Tanggal *',
                              prefixIcon: const Icon(Icons.calendar_today_outlined, size: 17),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onTap: () async {
                              final picked = await showDatePicker(
                                context: dialogCtx,
                                initialDate: DateTime.tryParse(tanggalCtrl.text) ?? DateTime.now(),
                                firstDate: DateTime(2024),
                                lastDate: DateTime(2030),
                              );
                              if (picked != null) {
                                setDialogState(() {
                                  tanggalCtrl.text =
                                      '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
                                });
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            controller: urutanCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'Urutan *',
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            validator: (v) {
                              final n = int.tryParse(v ?? '');
                              if (n == null || n < 1) return 'Min 1';
                              return null;
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: startCtrl,
                            decoration: InputDecoration(
                              labelText: 'Jam Mulai *',
                              hintText: '09:00',
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            validator: (v) => (v == null || !RegExp(r'^\d{2}:\d{2}$').hasMatch(v.trim()))
                                ? 'HH:mm'
                                : null,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            controller: endCtrl,
                            decoration: InputDecoration(
                              labelText: 'Jam Selesai *',
                              hintText: '10:00',
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            validator: (v) => (v == null || !RegExp(r'^\d{2}:\d{2}$').hasMatch(v.trim()))
                                ? 'HH:mm'
                                : null,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: tujuanCtrl,
                      decoration: InputDecoration(
                        labelText: 'Nama Pelanggan / Tujuan *',
                        hintText: 'Toko Sinar Makmur',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Nama tujuan wajib diisi' : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: alamatCtrl,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: 'Alamat Tujuan *',
                        hintText: 'Jl. Merdeka No. 45',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Alamat tujuan wajib diisi' : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: jalurCtrl,
                      minLines: 2,
                      maxLines: 5,
                      decoration: const InputDecoration(
                        labelText: 'Jalur GPS (opsional)',
                        hintText: '-7.250, 112.750\n-7.260, 112.755',
                        helperText: 'Isi titik awal hingga tujuan, satu lintang, bujur per baris. Peringatan aktif di luar 500 m dari jalur.',
                        helperMaxLines: 3,
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) return null;
                        final lines = value.trim().split('\n');
                        if (lines.length < 2 || lines.length > 100) return 'Masukkan 2 sampai 100 titik';
                        for (final line in lines) {
                          final pair = line.split(',').map(double.tryParse).toList();
                          if (pair.length != 2 || !((pair.first?.abs() ?? 91) <= 90 && (pair.last?.abs() ?? 181) <= 180)) {
                            return 'Gunakan format lintang, bujur pada setiap baris';
                          }
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: catatanCtrl,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: 'Catatan Kunjungan (Opsional)',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    if (editing != null) ...[
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: alasanUbahCtrl,
                        decoration: InputDecoration(
                          labelText: 'Alasan Perubahan Jadwal (Opsional)',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ],
                  ],
                ),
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
                      final salesObj = _salesList.firstWhere(
                        (s) => s.id == selectedSalesId,
                        orElse: () => activeSales.first,
                      );
                      try {
                        final nav = Navigator.of(ctx);
                        if (editing == null) {
                          await RouteService.createRoute(
                            actorId: user.id ?? 2,
                            actorEmail: user.email,
                            salesId: selectedSalesId,
                            salesName: salesObj.name,
                            isSalesActive: salesObj.isActive && !salesObj.isSuspended,
                            tanggal: tanggalCtrl.text.trim(),
                            waktuMulai: startCtrl.text.trim(),
                            waktuSelesai: endCtrl.text.trim(),
                            namaTujuan: tujuanCtrl.text.trim(),
                            alamatTujuan: alamatCtrl.text.trim(),
                            jalur: jalurCtrl.text.trim(),
                            urutan: int.tryParse(urutanCtrl.text.trim()) ?? 1,
                            catatan: catatanCtrl.text.trim(),
                          );
                        } else {
                          await RouteService.updateRoute(
                            routeId: editing.id,
                            actorId: user.id ?? 2,
                            actorEmail: user.email,
                            salesId: selectedSalesId,
                            salesName: salesObj.name,
                            tanggal: tanggalCtrl.text.trim(),
                            waktuMulai: startCtrl.text.trim(),
                            waktuSelesai: endCtrl.text.trim(),
                            namaTujuan: tujuanCtrl.text.trim(),
                            alamatTujuan: alamatCtrl.text.trim(),
                            jalur: jalurCtrl.text.trim(),
                            urutan: int.tryParse(urutanCtrl.text.trim()) ?? 1,
                            catatan: catatanCtrl.text.trim(),
                            status: editing.status,
                            alasanPerubahan: alasanUbahCtrl.text.trim(),
                          );
                        }
                        if (!mounted) return;
                        nav.pop();
                        await _loadData();
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              editing == null
                                  ? 'Jadwal kunjungan berhasil dibuat.'
                                  : 'Jadwal kunjungan berhasil diperbarui.',
                            ),
                            backgroundColor: const Color(0xFF047857),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      } catch (e) {
                        setDialogState(() => saving = false);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(e.toString().replaceFirst('Exception: ', '')),
                            backgroundColor: Colors.redAccent,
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
                  : const Text('Simpan Jadwal', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  void _showCancelRouteDialog(RouteScheduleItem item) {
    final user = context.read<AuthProvider>().currentUser;
    if (user == null || !user.isManager) return;
    final reasonCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool saving = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          backgroundColor: context.panelColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Text('Batalkan Jadwal Kunjungan', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          content: Form(
            key: formKey,
            child: TextFormField(
              controller: reasonCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: 'Alasan Pembatalan *',
                hintText: 'Contoh: Toko sedang tutup / jadwal dialihkan',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Alasan pembatalan wajib diisi' : null,
            ),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(ctx), child: const Text('Tutup')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
              onPressed: saving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() => saving = true);
                      try {
                        final nav = Navigator.of(ctx);
                        await RouteService.updateRoute(
                          routeId: item.id,
                          actorId: user.id ?? 2,
                          actorEmail: user.email,
                          salesId: item.salesId,
                          salesName: item.salesName,
                          tanggal: item.tanggal,
                          waktuMulai: item.waktuMulai,
                          waktuSelesai: item.waktuSelesai,
                          namaTujuan: item.namaTujuan,
                          alamatTujuan: item.alamatTujuan,
                          urutan: item.urutan,
                          catatan: item.catatan,
                          status: StatusKunjungan.dibatalkan,
                          alasanPerubahan: reasonCtrl.text.trim(),
                        );
                        if (!mounted) return;
                        nav.pop();
                        await _loadData();
                      } catch (e) {
                        setDialogState(() => saving = false);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(e.toString().replaceFirst('Exception: ', '')),
                            backgroundColor: Colors.redAccent,
                          ),
                        );
                      }
                    },
              child: const Text('Batalkan Jadwal', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  Future<AttendanceEvidence?> _captureVisit() async {
    final image = await ImagePicker().pickImage(source: ImageSource.camera,
        maxWidth: 1280, maxHeight: 1280, imageQuality: 75);
    if (image == null) return null;
    if (await image.length() > AttendanceEvidence.maxPhotoBytes) {
      throw Exception('Foto melebihi 900 KB. Ambil ulang foto kunjungan.');
    }
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw Exception('Aktifkan GPS lalu ambil ulang foto dan lokasi.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      throw Exception('Izinkan akses lokasi untuk merekam bukti kunjungan.');
    }
    try {
      final position = await Geolocator.getCurrentPosition(locationSettings:
          const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)));
      return AttendanceEvidence(photo: await image.readAsBytes(),
          latitude: position.latitude, longitude: position.longitude);
    } on TimeoutException {
      throw Exception('Lokasi belum ditemukan. Coba lagi di area dengan sinyal GPS.');
    }
  }

  Widget _visitPreview(AttendanceEvidence evidence) {
    final point = LatLng(evidence.latitude, evidence.longitude);
    return SizedBox(width: 320, child: Column(children: [
      SizedBox(height: 155, child: FlutterMap(
        key: ValueKey(point),
        options: MapOptions(initialCenter: point, initialZoom: 16),
        children: [
          const StreetMapLayer(),
          MarkerLayer(markers: [Marker(point: point,
            child: Icon(Icons.location_on, color: context.actionColor))]),
          const OpenStreetMapAttribution(),
        ],
      )),
      GoogleMapsButton(point: point),
      Image.memory(evidence.photo, width: 144, height: 108, fit: BoxFit.contain,
        errorBuilder: (_, error, stack) => const Text('Foto tidak dapat ditampilkan.')),
    ]));
  }

  void _showVisitEvidence(RouteScheduleItem item) {
    final evidence = RouteService.fetchVisitEvidence(item.id);
    showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: Text(item.namaTujuan),
      scrollable: true,
      content: FutureBuilder<AttendanceEvidence>(future: evidence, builder: (_, snapshot) {
        if (snapshot.hasError) return Text(snapshot.error.toString().replaceFirst('Exception: ', ''));
        if (!snapshot.hasData) return const LinearProgressIndicator();
        return _visitPreview(snapshot.data!);
      }),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tutup'))],
    ));
  }

  void _showUpdateVisitStatusDialog(RouteScheduleItem item) {
    final user = context.read<AuthProvider>().currentUser;
    if (user == null || !user.isSales || user.id != item.salesId) return;

    StatusKunjungan selectedStatus = item.status;
    final hasilCtrl = TextEditingController(text: item.catatanHasil);
    bool saving = false;
    bool capturing = false;
    String? captureError;
    AttendanceEvidence? evidence;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          backgroundColor: context.panelColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text(
            'Update Kunjungan: ${item.namaTujuan}',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: context.inkColor),
          ),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<StatusKunjungan>(
                initialValue: selectedStatus,
                decoration: InputDecoration(
                  labelText: 'Status Kunjungan',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                items: const [
                  DropdownMenuItem(value: StatusKunjungan.belumDikunjungi, child: Text('Belum Dikunjungi')),
                  DropdownMenuItem(value: StatusKunjungan.dalamPerjalanan, child: Text('Dalam Perjalanan')),
                  DropdownMenuItem(value: StatusKunjungan.selesai, child: Text('Selesai')),
                  DropdownMenuItem(value: StatusKunjungan.dibatalkan, child: Text('Batal')),
                ],
                onChanged: (v) {
                  if (v != null) setDialogState(() => selectedStatus = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: hasilCtrl,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: 'Catatan Hasil Kunjungan',
                  hintText: 'Contoh: Pemilik toko memesan 5 pack plastik',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 12),
              if (evidence != null) _visitPreview(evidence!),
              OutlinedButton.icon(
                icon: const Icon(Icons.add_a_photo_outlined),
                label: Text(capturing ? 'Mengambil bukti...' : 'Ambil foto dan lokasi'),
                onPressed: saving || capturing ? null : () async {
                  setDialogState(() { capturing = true; captureError = null; });
                  try {
                    final captured = await _captureVisit();
                    if (dialogCtx.mounted && captured != null) {
                      setDialogState(() => evidence = captured);
                    }
                  } catch (error) {
                    if (dialogCtx.mounted) {
                      setDialogState(() => captureError = error.toString().replaceFirst('Exception: ', ''));
                    }
                  } finally {
                    if (dialogCtx.mounted) setDialogState(() => capturing = false);
                  }
                },
              ),
              if (captureError != null) Text(captureError!),
            ],
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(ctx), child: const Text('Tutup')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF047857)),
              onPressed: saving || capturing
                  ? null
                  : () async {
                      setDialogState(() => saving = true);
                      try {
                        final nav = Navigator.of(ctx);
                        await RouteService.updateVisitStatus(
                          routeId: item.id,
                          actorId: user.id ?? item.salesId,
                          actorEmail: user.email,
                          status: selectedStatus,
                          evidence: evidence,
                          catatanHasil: hasilCtrl.text.trim(),
                        );
                        if (!mounted) return;
                        if (ctx.mounted) nav.pop();
                        await _loadData();
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Status & catatan kunjungan berhasil disimpan.'),
                            backgroundColor: Color(0xFF047857),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      } catch (e) {
                        if (!dialogCtx.mounted) return;
                        setDialogState(() => saving = false);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(e.toString().replaceFirst('Exception: ', '')),
                            backgroundColor: Colors.redAccent,
                          ),
                        );
                      }
                    },
              child: const Text('Simpan', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  Color _statusColor(StatusKunjungan s) {
    switch (s) {
      case StatusKunjungan.selesai:
        return const Color(0xFF047857);
      case StatusKunjungan.dalamPerjalanan:
        return const Color(0xFF1D4ED8);
      case StatusKunjungan.dibatalkan:
        return const Color(0xFFDC2626);
      case StatusKunjungan.belumDikunjungi:
        return const Color(0xFFD97706);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;
    final isManager = user?.isManager ?? false;
<<<<<<< HEAD
    final today = wibToday();
    final todayYmd = today.toIso8601String().split('T').first;
    final date = isManager && !_showAllDates ? _dateFilter ?? todayYmd : null;
    final filtered = _filteredRoutes(date);
    final noRoutesToday = date == todayYmd && !_routes.any((r) => r.tanggal == date);
=======
    final today = RouteService.todayYmd();
    final filtered = _filteredRoutes();

    final String dateButtonLabel;
    if (_dateFilter.isEmpty) {
      dateButtonLabel = 'Semua Tanggal';
    } else if (_dateFilter == today) {
      dateButtonLabel = 'Hari Ini ($_dateFilter)';
    } else {
      dateButtonLabel = _dateFilter;
    }
>>>>>>> ff0f4245c0711a0a1e1fd3b8544011bebffe2502

    return Scaffold(
      backgroundColor: context.pageColor,
      appBar: AppBar(
        title: Text('Penjadwalan Rute', style: TextStyle(color: context.inkColor, fontWeight: FontWeight.bold)),
        backgroundColor: context.panelColor,
        elevation: 0,
        iconTheme: IconThemeData(color: context.inkColor),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh_rounded, color: context.actionColor),
            tooltip: 'Muat Ulang',
            onPressed: _isLoading ? null : _loadData,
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
                  Row(
                    children: [
                      if (isManager) ...[
                        Expanded(
                          child: DropdownButtonFormField<int?>(
                            initialValue: _salesFilterId,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: 'Filter Sales',
                              filled: true,
                              fillColor: context.panelColor,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            items: [
                              const DropdownMenuItem<int?>(value: null, child: Text('Semua Sales')),
                              ..._salesList.map(
                                (s) => DropdownMenuItem<int?>(
                                  value: s.id,
                                  child: Text(s.name, overflow: TextOverflow.ellipsis),
                                ),
                              ),
                            ],
                            onChanged: (v) => setState(() => _salesFilterId = v),
                          ),
                        ),
                        const SizedBox(width: 8),
<<<<<<< HEAD
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: context.panelColor,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          icon: const Icon(Icons.calendar_today_outlined, size: 16),
                          label: Text(
                            _showAllDates ? 'Semua Tanggal' : _dateFilter ?? 'Hari Ini',
                            style: const TextStyle(fontSize: 12),
                          ),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: DateTime.tryParse(date ?? '') ?? today,
                              currentDate: today,
                              firstDate: DateTime(2024),
                              lastDate: DateTime(2030),
                            );
                            if (picked != null && mounted) {
                              setState(() {
                                _showAllDates = false;
                                _dateFilter = picked.toIso8601String().split('T').first;
                              });
                            }
                          },
                        ),
                        IconButton(
                          tooltip: _showAllDates || _dateFilter != null
                              ? 'Kembali ke hari ini'
                              : 'Semua Tanggal',
                          icon: Icon(
                            _showAllDates || _dateFilter != null ? Icons.close : Icons.date_range_outlined,
                            size: 18,
                          ),
                          onPressed: () => setState(() {
                            _showAllDates = !_showAllDates && _dateFilter == null;
                            _dateFilter = null;
                          }),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                  ],
=======
                      ] else
                        const Spacer(),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: const Icon(Icons.calendar_today_outlined, size: 16),
                        label: Text(
                          dateButtonLabel,
                          style: const TextStyle(fontSize: 12),
                        ),
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: DateTime.tryParse(_dateFilter) ?? DateTime.now(),
                            firstDate: DateTime(2024),
                            lastDate: DateTime(2030),
                          );
                          if (picked != null && mounted) {
                            setState(() {
                              _dateFilter =
                                  '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
                            });
                          }
                        },
                      ),
                      if (_dateFilter.isNotEmpty)
                        IconButton(
                          tooltip: 'Tampilkan Semua Tanggal',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => setState(() => _dateFilter = ''),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
>>>>>>> ff0f4245c0711a0a1e1fd3b8544011bebffe2502

                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: ['Semua', 'Belum Dikunjungi', 'Dalam Perjalanan', 'Selesai', 'Batal'].map((st) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(st, style: const TextStyle(fontSize: 11.5)),
                            selected: _statusFilter == st,
                            onSelected: (_) => setState(() => _statusFilter = st),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 14),

                  if (filtered.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      decoration: BoxDecoration(
                        color: context.panelColor,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        children: [
<<<<<<< HEAD
                          Icon(Icons.route_outlined, size: 42, color: context.mutedColor),
                          const SizedBox(height: 8),
                          Text(
                            noRoutesToday
                                ? 'Belum ada jadwal rute hari ini.'
                                : 'Belum ada jadwal kunjungan pada filter ini.',
                            style: TextStyle(fontSize: 13, color: context.mutedColor),
=======
                          const Icon(Icons.route_outlined, size: 42, color: kSecondaryColor),
                          const SizedBox(height: 8),
                          Text(
                            _dateFilter == today
                                ? 'Belum ada jadwal kunjungan untuk hari ini.'
                                : 'Belum ada jadwal kunjungan pada filter ini.',
                            style: const TextStyle(fontSize: 13, color: kSecondaryColor),
>>>>>>> ff0f4245c0711a0a1e1fd3b8544011bebffe2502
                          ),
                          if (_dateFilter.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            TextButton(
                              onPressed: () => setState(() => _dateFilter = ''),
                              child: const Text('Tampilkan Semua Tanggal'),
                            ),
                          ],
                        ],
                      ),
                    )
                  else
                    ...filtered.map((item) => _buildRouteCard(item, isManager)),
                ],
              ),
            ),
      floatingActionButton: isManager
          ? FloatingActionButton.extended(
              backgroundColor: kPrimaryColor,
              onPressed: () => _showRouteFormDialog(),
              icon: const Icon(Icons.add, color: Colors.white),
              label: const Text('Tambah Rute', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            )
          : null,
    );
  }

  Widget _buildRouteCard(RouteScheduleItem item, bool isManager) {
    final c = _statusColor(item.status);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      elevation: 1.5,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: kPrimaryColor.withValues(alpha: 0.12),
                  child: Text(
                    '#${item.urutan}',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: context.actionColor),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.namaTujuan,
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: context.inkColor),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${item.tanggal} • ${item.waktuMulai} - ${item.waktuSelesai} WIB',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.actionColor),
                      ),
                      if (isManager)
                        Text(
                          'Sales: ${item.salesName}',
                          style: TextStyle(fontSize: 12, color: context.mutedColor),
                        ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: c.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    item.statusLabel,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: c),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.location_on_outlined, size: 16, color: context.mutedColor),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(item.alamatTujuan, style: TextStyle(fontSize: 12.5, color: context.inkColor)),
                ),
              ],
            ),
            if (item.catatan.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('Instruksi: ${item.catatan}', style: TextStyle(fontSize: 12, color: context.mutedColor)),
            ],
            if (item.catatanHasil.isNotEmpty) ...[
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: context.adaptiveColor(const Color(0xFFF0FDF4)),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Hasil Kunjungan: ${item.catatanHasil}',
                  style: TextStyle(fontSize: 12, color: context.adaptiveColor(const Color(0xFF166534))),
                ),
              ),
            ],
            if (item.hasVisitEvidence)
              TextButton.icon(onPressed: () => _showVisitEvidence(item),
                icon: const Icon(Icons.location_on_outlined), label: const Text('Lihat bukti kunjungan')),
            if (item.alasanPerubahan.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Alasan Perubahan/Batal: ${item.alasanPerubahan}',
                style: const TextStyle(fontSize: 11.5, color: Colors.redAccent),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (isManager) ...[
                  TextButton.icon(
                    onPressed: () => _showRouteFormDialog(editing: item),
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Ubah', style: TextStyle(fontSize: 12)),
                  ),
                  if (item.status != StatusKunjungan.dibatalkan)
                    TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
                      onPressed: () => _showCancelRouteDialog(item),
                      icon: const Icon(Icons.cancel_outlined, size: 16),
                      label: const Text('Batalkan', style: TextStyle(fontSize: 12)),
                    ),
                ] else ...[
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF047857),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () => _showUpdateVisitStatusDialog(item),
                    icon: const Icon(Icons.update_rounded, size: 16, color: Colors.white),
                    label: const Text('Update Status Kunjungan', style: TextStyle(fontSize: 12, color: Colors.white)),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}