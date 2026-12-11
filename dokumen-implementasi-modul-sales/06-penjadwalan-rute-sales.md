import 'package:flutter/material.dart';

void main() {
  runApp(const MaterialApp(
    debugShowCheckedModeBanner: false,
    home: PenjadwalanRutePage(),
  ));
}

// ============================================================================
// MODEL DATA (Sesuai Spesifikasi Modul 06)
// ============================================================================
class SalesMember {
  final String id;
  final String name;
  final bool isActive;

  SalesMember({required this.id, required this.name, this.isActive = true});
}

class RouteSchedule {
  final String id;
  String salesId;
  String salesName;
  DateTime visitDate;
  TimeOfDay startTime;
  TimeOfDay endTime;
  String customerName;
  String address;
  double? latitude;
  double? longitude;
  int visitOrder;
  String notes;
  String? visitResultNote;
  String? cancelReason;
  // Status: 'Belum Dikunjungi', 'Dalam Perjalanan', 'Selesai', 'Batal'
  String status;
  String updatedBy;
  DateTime updatedAt;
  bool isModifiedAfterPublish;

  RouteSchedule({
    required this.id,
    required this.salesId,
    required this.salesName,
    required this.visitDate,
    required this.startTime,
    required this.endTime,
    required this.customerName,
    required this.address,
    this.latitude,
    this.longitude,
    required this.visitOrder,
    this.notes = '',
    this.visitResultNote,
    this.cancelReason,
    this.status = 'Belum Dikunjungi',
    this.updatedBy = 'Admin',
    DateTime? updatedAt,
    this.isModifiedAfterPublish = false,
  }) : updatedAt = updatedAt ?? DateTime.now();
}

// ============================================================================
// HALAMAN UTAMA: PENJADWALAN RUTE
// ============================================================================
class PenjadwalanRutePage extends StatefulWidget {
  // Simulasi role login: true = Admin/Koordinator, false = Sales
  final bool isAdmin;
  final String currentUserId;

  const PenjadwalanRutePage({
    super.key,
    this.isAdmin = true,
    this.currentUserId = 'S01',
  });

  @override
  State<PenjadwalanRutePage> createState() => _PenjadwalanRutePageState();
}

class _PenjadwalanRutePageState extends State<PenjadwalanRutePage> {
  // Daftar Sales Aktif
  final List<SalesMember> _salesList = [
    SalesMember(id: 'S01', name: 'Muhammad Ulil Abshor', isActive: true),
    SalesMember(id: 'S02', name: 'Hidayatullah', isActive: true),
  ];

  // State Filter (DEFAULT TANGGAL = HARI INI)
  String _selectedSalesId = 'ALL';
  DateTime? _selectedDate = DateTime.now();
  String _selectedStatus = 'Semua';

  final List<String> _statusOptions = [
    'Semua',
    'Belum Dikunjungi',
    'Dalam Perjalanan',
    'Selesai',
    'Batal',
  ];

  late List<RouteSchedule> _schedules;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    // Data awal (mencakup data hari ini agar langsung tampil saat dibuka + data historis)
    _schedules = [
      RouteSchedule(
        id: 'JDW-001',
        salesId: 'S01',
        salesName: 'Muhammad Ulil Abshor',
        visitDate: today,
        startTime: const TimeOfDay(hour: 9, minute: 0),
        endTime: const TimeOfDay(hour: 10, minute: 0),
        customerName: 'toko sinar jaya',
        address: 'jl.ahmad yani',
        visitOrder: 1,
        notes: 'Cek stok display & penawaran produk baru',
        visitResultNote: 'sudah di kunjungi',
        status: 'Selesai',
      ),
      RouteSchedule(
        id: 'JDW-002',
        salesId: 'S02',
        salesName: 'Hidayatullah',
        visitDate: today,
        startTime: const TimeOfDay(hour: 9, minute: 0),
        endTime: const TimeOfDay(hour: 10, minute: 0),
        customerName: 'toko stk',
        address: 'jl.merdeka',
        visitOrder: 1,
        notes: 'Follow up tagihan bulan lalu',
        status: 'Belum Dikunjungi',
      ),
      RouteSchedule(
        id: 'JDW-003',
        salesId: 'S01',
        salesName: 'Muhammad Ulil Abshor',
        visitDate: today,
        startTime: const TimeOfDay(hour: 10, minute: 0),
        endTime: const TimeOfDay(hour: 11, minute: 0),
        customerName: 'toko psht',
        address: 'jl.merak',
        visitOrder: 2,
        notes: 'Pengiriman sampel katalog',
        visitResultNote: 'order 5 dus',
        status: 'Selesai',
      ),
      RouteSchedule(
        id: 'JDW-004',
        salesId: 'S01',
        salesName: 'Muhammad Ulil Abshor',
        visitDate: DateTime(2026, 11, 26),
        startTime: const TimeOfDay(hour: 9, minute: 0),
        endTime: const TimeOfDay(hour: 10, minute: 0),
        customerName: 'toko sinar jaya',
        address: 'jl.ahmad yani',
        visitOrder: 1,
        visitResultNote: 'sudah di kunjungi',
        status: 'Selesai',
      ),
    ];

    // Jika login sebagai Sales, otomatis kunci filter ke miliknya sendiri
    if (!widget.isAdmin) {
      _selectedSalesId = widget.currentUserId;
    }
  }

  // Helper Format Tanggal YYYY-MM-DD
  String _formatDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  // Helper Format Jam HH:mm
  String _formatTime(TimeOfDay time) {
    final h = time.hour.toString().padLeft(2, '0');
    final m = time.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  int _toMinutes(TimeOfDay t) => t.hour * 60 + t.minute;

  // Filter Data Sesuai Pilihan Sales, Tanggal (Default Hari Ini), dan Status
  List<RouteSchedule> get _filteredSchedules {
    return _schedules.where((item) {
      // Aturan Bisnis: Sales hanya melihat jadwal miliknya
      if (!widget.isAdmin && item.salesId != widget.currentUserId) {
        return false;
      }
      if (_selectedSalesId != 'ALL' && item.salesId != _selectedSalesId) {
        return false;
      }
      if (_selectedDate != null &&
          !DateUtils.isSameDay(item.visitDate, _selectedDate)) {
        return false;
      }
      if (_selectedStatus != 'Semua' && item.status != _selectedStatus) {
        return false;
      }
      return true;
    }).toList()
      ..sort((a, b) {
        final dateCmp = a.visitDate.compareTo(b.visitDate);
        if (dateCmp != 0) return dateCmp;
        return a.visitOrder.compareTo(b.visitOrder);
      });
  }

  // Validasi Bentrok Jadwal Sales pada Tanggal & Rentang Waktu yang Sama
  bool _hasScheduleConflict({
    String? ignoreId,
    required String salesId,
    required DateTime date,
    required TimeOfDay start,
    required TimeOfDay end,
  }) {
    final newStart = _toMinutes(start);
    final newEnd = _toMinutes(end);

    for (final s in _schedules) {
      if (ignoreId != null && s.id == ignoreId) continue;
      if (s.salesId != salesId) continue;
      if (s.status == 'Batal') continue;
      if (!DateUtils.isSameDay(s.visitDate, date)) continue;

      final existingStart = _toMinutes(s.startTime);
      final existingEnd = _toMinutes(s.endTime);

      // Bentrok jika rentang waktu saling beririsan
      if (newStart < existingEnd && newEnd > existingStart) {
        return true;
      }
    }
    return false;
  }

  // Dialog Pilih Tanggal atau Reset ke Semua Tanggal
  Future<void> _pickFilterDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now(),
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
      helpText: 'Pilih Tanggal Kunjungan',
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  // ==========================================================================
  // FORM TAMBAH / UBAH JADWAL (ADMIN / KOORDINATOR)
  // ==========================================================================
  Future<void> _openScheduleForm({RouteSchedule? existing}) async {
    final activeSales = _salesList.where((s) => s.isActive).toList();
    String selectedSales = existing?.salesId ?? activeSales.first.id;
    DateTime visitDate = existing?.visitDate ?? (_selectedDate ?? DateTime.now());
    TimeOfDay startTime =
        existing?.startTime ?? const TimeOfDay(hour: 9, minute: 0);
    TimeOfDay endTime =
        existing?.endTime ?? const TimeOfDay(hour: 10, minute: 0);

    final customerCtrl =
        TextEditingController(text: existing?.customerName ?? '');
    final addressCtrl = TextEditingController(text: existing?.address ?? '');
    final orderCtrl = TextEditingController(
        text: (existing?.visitOrder ?? 1).toString());
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    final reasonCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: Text(existing == null ? 'Tambah Rute' : 'Ubah Jadwal Rute'),
              content: SingleChildScrollView(
                child: SizedBox(
                  width: 420,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DropdownButtonFormField<String>(
                        value: selectedSales,
                        decoration: const InputDecoration(
                          labelText: 'Sales Bertugas',
                          border: OutlineInputBorder(),
                        ),
                        items: activeSales
                            .map((s) => DropdownMenuItem(
                                  value: s.id,
                                  child: Text(s.name),
                                ))
                            .toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setDialogState(() => selectedSales = val);
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.calendar_today, size: 16),
                              label: Text(_formatDate(visitDate)),
                              onPressed: () async {
                                final d = await showDatePicker(
                                  context: ctx,
                                  initialDate: visitDate,
                                  firstDate: DateTime(2024),
                                  lastDate: DateTime(2030),
                                );
                                if (d != null) {
                                  setDialogState(() => visitDate = d);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 110,
                            child: TextField(
                              controller: orderCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Urutan #',
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () async {
                                final t = await showTimePicker(
                                    context: ctx, initialTime: startTime);
                                if (t != null) {
                                  setDialogState(() => startTime = t);
                                }
                              },
                              child: Text('Mulai: ${_formatTime(startTime)}'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () async {
                                final t = await showTimePicker(
                                    context: ctx, initialTime: endTime);
                                if (t != null) {
                                  setDialogState(() => endTime = t);
                                }
                              },
                              child: Text('Selesai: ${_formatTime(endTime)}'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: customerCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Nama Pelanggan / Tujuan',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: addressCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Alamat Tujuan',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: notesCtrl,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Catatan Kunjungan',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      if (existing != null) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: reasonCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Alasan Perubahan Jadwal *',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  onPressed: () {
                    // Validasi input wajib
                    if (customerCtrl.text.trim().isEmpty ||
                        addressCtrl.text.trim().isEmpty) {
                      _showSnack('Nama tujuan dan alamat wajib diisi.');
                      return;
                    }
                    // Aturan Bisnis: Waktu selesai harus setelah waktu mulai
                    if (_toMinutes(endTime) <= _toMinutes(startTime)) {
                      _showSnack('Waktu selesai harus setelah waktu mulai.');
                      return;
                    }
                    // Aturan Bisnis: Cegah bentrok jadwal Sales
                    if (_hasScheduleConflict(
                      ignoreId: existing?.id,
                      salesId: selectedSales,
                      date: visitDate,
                      start: startTime,
                      end: endTime,
                    )) {
                      _showSnack(
                          'Jadwal bentrok! Sales sudah memiliki rute di jam tersebut.');
                      return;
                    }
                    if (existing != null && reasonCtrl.text.trim().isEmpty) {
                      _showSnack('Masukkan alasan perubahan jadwal.');
                      return;
                    }

                    final salesObj =
                        _salesList.firstWhere((s) => s.id == selectedSales);
                    final parsedOrder = int.tryParse(orderCtrl.text) ?? 1;

                    setState(() {
                      if (existing == null) {
                        _schedules.add(
                          RouteSchedule(
                            id: 'JDW-${DateTime.now().millisecondsSinceEpoch}',
                            salesId: salesObj.id,
                            salesName: salesObj.name,
                            visitDate: visitDate,
                            startTime: startTime,
                            endTime: endTime,
                            customerName: customerCtrl.text.trim(),
                            address: addressCtrl.text.trim(),
                            visitOrder: parsedOrder,
                            notes: notesCtrl.text.trim(),
                          ),
                        );
                      } else {
                        existing.salesId = salesObj.id;
                        existing.salesName = salesObj.name;
                        existing.visitDate = visitDate;
                        existing.startTime = startTime;
                        existing.endTime = endTime;
                        existing.customerName = customerCtrl.text.trim();
                        existing.address = addressCtrl.text.trim();
                        existing.visitOrder = parsedOrder;
                        existing.notes =
                            '${notesCtrl.text.trim()} (Diubah: ${reasonCtrl.text.trim()})';
                        existing.isModifiedAfterPublish = true;
                        existing.updatedAt = DateTime.now();
                      }
                    });
                    Navigator.pop(ctx);
                  },
                  child: const Text('Simpan'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ==========================================================================
  // DIALOG BATALKAN JADWAL DENGAN ALASAN
  // ==========================================================================
  Future<void> _cancelScheduleDialog(RouteSchedule item) async {
    final reasonCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Batalkan Jadwal'),
        content: TextField(
          controller: reasonCtrl,
          decoration: const InputDecoration(
            labelText: 'Alasan Pembatalan *',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tutup'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              if (reasonCtrl.text.trim().isEmpty) {
                _showSnack('Alasan pembatalan wajib diisi.');
                return;
              }
              setState(() {
                item.status = 'Batal';
                item.cancelReason = reasonCtrl.text.trim();
                item.isModifiedAfterPublish = true;
                item.updatedAt = DateTime.now();
              });
              Navigator.pop(ctx);
            },
            child: const Text('Batalkan Jadwal'),
          ),
        ],
      ),
    );
  }

  // ==========================================================================
  // DIALOG UPDATE STATUS & CATATAN HASIL KUNJUNGAN (UNTUK SALES)
  // ==========================================================================
  Future<void> _updateVisitResultDialog(RouteSchedule item) async {
    String status = item.status;
    final resultCtrl = TextEditingController(text: item.visitResultNote ?? '');

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Update Kunjungan - ${item.customerName}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: status,
                decoration: const InputDecoration(
                  labelText: 'Status Kunjungan',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                      value: 'Belum Dikunjungi',
                      child: Text('Belum Dikunjungi')),
                  DropdownMenuItem(
                      value: 'Dalam Perjalanan',
                      child: Text('Dalam Perjalanan')),
                  DropdownMenuItem(value: 'Selesai', child: Text('Selesai')),
                  DropdownMenuItem(value: 'Batal', child: Text('Batal')),
                ],
                onChanged: (v) {
                  if (v != null) setDialogState(() => status = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: resultCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Catatan Hasil Kunjungan',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Tutup'),
            ),
            FilledButton(
              onPressed: () {
                setState(() {
                  item.status = status;
                  item.visitResultNote = resultCtrl.text.trim().isEmpty
                      ? null
                      : resultCtrl.text.trim();
                  item.updatedAt = DateTime.now();
                });
                Navigator.pop(ctx);
              },
              child: const Text('Simpan Hasil'),
            ),
          ],
        ),
      ),
    );
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  // ==========================================================================
  // UI BUILDER (MEMPERTAHANKAN MODEL TAMPILAN ASLI)
  // ==========================================================================
  @override
  Widget build(BuildContext context) {
    final isToday = _selectedDate != null &&
        DateUtils.isSameDay(_selectedDate, DateTime.now());

    final dateButtonLabel = _selectedDate == null
        ? 'Semua Tanggal'
        : (isToday
            ? 'Hari Ini (${_formatDate(_selectedDate!)})'
            : _formatDate(_selectedDate!));

    final items = _filteredSchedules;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F6FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF1E2235)),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: const Text(
          'Penjadwalan Rute',
          style: TextStyle(
            color: Color(0xFF1E2235),
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Color(0xFF1E2235)),
            tooltip: 'Reset ke Hari Ini',
            onPressed: () {
              setState(() {
                _selectedDate = DateTime.now();
                _selectedStatus = 'Semua';
                if (widget.isAdmin) _selectedSalesId = 'ALL';
              });
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          // BARIS FILTER SALES & TANGGAL
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    // Dropdown Filter Sales
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _selectedSalesId,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: 'Filter Sales',
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                        ),
                        items: [
                          if (widget.isAdmin)
                            const DropdownMenuItem(
                              value: 'ALL',
                              child: Text('Semua Sales'),
                            ),
                          ..._salesList.map(
                            (s) => DropdownMenuItem(
                              value: s.id,
                              child: Text(s.name),
                            ),
                          ),
                        ],
                        onChanged: widget.isAdmin
                            ? (val) {
                                if (val != null) {
                                  setState(() => _selectedSalesId = val);
                                }
                              }
                            : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Tombol Filter Tanggal (Default: Hari Ini)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        side: BorderSide(
                          color: _selectedDate != null
                              ? const Color(0xFF5B5580)
                              : Colors.grey.shade400,
                        ),
                      ),
                      icon: const Icon(Icons.calendar_today_outlined,
                          size: 16, color: Color(0xFF5B5580)),
                      label: Text(
                        dateButtonLabel,
                        style: const TextStyle(
                          color: Color(0xFF5B5580),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      onPressed: _pickFilterDate,
                    ),
                    // Tombol cepat untuk melihat Semua Tanggal jika sedang terfilter
                    if (_selectedDate != null) ...[
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: 'Tampilkan Semua Tanggal',
                        icon: const Icon(Icons.close,
                            size: 18, color: Color(0xFF5B5580)),
                        onPressed: () {
                          setState(() => _selectedDate = null);
                        },
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                // FILTER CHIP STATUS
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _statusOptions.map((status) {
                      final selected = _selectedStatus == status;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          selected: selected,
                          showCheckmark: selected,
                          label: Text(status),
                          selectedColor: const Color(0xFFE6DFF2),
                          backgroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: BorderSide(
                              color: selected
                                  ? Colors.transparent
                                  : Colors.grey.shade400,
                            ),
                          ),
                          onSelected: (_) {
                            setState(() => _selectedStatus = status);
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),

          // DAFTAR KARTU RUTE KUNJUNGAN
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.event_busy,
                            size: 48, color: Colors.grey.shade400),
                        const SizedBox(height: 8),
                        Text(
                          isToday
                              ? 'Tidak ada jadwal rute untuk hari ini.'
                              : 'Tidak ada jadwal rute ditemukan.',
                          style: TextStyle(color: Colors.grey.shade600),
                        ),
                        if (_selectedDate != null)
                          TextButton(
                            onPressed: () =>
                                setState(() => _selectedDate = null),
                            child: const Text('Lihat Semua Tanggal'),
                          ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 90),
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 14),
                    itemBuilder: (context, index) {
                      return _buildScheduleCard(items[index]);
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: widget.isAdmin
          ? FloatingActionButton.extended(
              backgroundColor: const Color(0xFF1D3557),
              foregroundColor: Colors.white,
              onPressed: () => _openScheduleForm(),
              icon: const Icon(Icons.add),
              label: const Text('Tambah Rute'),
            )
          : null,
    );
  }

  // KARTU RUTE (Sesuai Desain Gambar)
  Widget _buildScheduleCard(RouteSchedule item) {
    Color badgeBg;
    Color badgeText;

    switch (item.status) {
      case 'Selesai':
        badgeBg = const Color(0xFFDFF3EA);
        badgeText = const Color(0xFF1F7A54);
        break;
      case 'Dalam Perjalanan':
        badgeBg = const Color(0xFFDFECFA);
        badgeText = const Color(0xFF1D5FA7);
        break;
      case 'Batal':
        badgeBg = const Color(0xFFFCE4E4);
        badgeText = const Color(0xFFC62828);
        break;
      default: // Belum Dikunjungi
        badgeBg = const Color(0xFFFCEAD8);
        badgeText = const Color(0xFFC86D1F);
    }

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _updateVisitResultDialog(item),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFF3EFF7),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE3DCEB)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Baris Atas: Nomor Urut + Nama Toko/Waktu/Sales + Badge Status
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: const Color(0xFFDCE4F2),
                  child: Text(
                    '#${item.visitOrder}',
                    style: const TextStyle(
                      color: Color(0xFF1D3557),
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              item.customerName,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF1E2235),
                              ),
                            ),
                          ),
                          if (item.isModifiedAfterPublish) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.amber.shade100,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'Diperbarui',
                                style: TextStyle(
                                    fontSize: 10,
                                    color: Colors.brown,
                                    fontWeight: FontWeight.w600),
                              ),
                            ),
                          ]
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${_formatDate(item.visitDate)} • ${_formatTime(item.startTime)} - ${_formatTime(item.endTime)} WIB',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF33415C),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Sales: ${item.salesName}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
                // Badge Status
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    item.status,
                    style: TextStyle(
                      color: badgeText,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Alamat
            Row(
              children: [
                Icon(Icons.location_on_outlined,
                    size: 16, color: Colors.grey.shade700),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    item.address,
                    style: TextStyle(fontSize: 13, color: Colors.grey.shade800),
                  ),
                ),
              ],
            ),

            // Kotak Hijau Hasil Kunjungan (Jika ada)
            if (item.visitResultNote != null &&
                item.visitResultNote!.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFDFF3E6),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Hasil Kunjungan: ${item.visitResultNote}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF1F7A54),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],

            // Keterangan Alasan Batal (Jika status Batal)
            if (item.status == 'Batal' && item.cancelReason != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFCE4E4),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Alasan Batal: ${item.cancelReason}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFFC62828),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],

            const SizedBox(height: 8),
            // Tombol Aksi di Bawah Kanan (Ubah & Batalkan)
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: () => _updateVisitResultDialog(item),
                  icon: const Icon(Icons.fact_check_outlined,
                      size: 16, color: Color(0xFF1F7A54)),
                  label: const Text(
                    'Status',
                    style: TextStyle(color: Color(0xFF1F7A54), fontSize: 12),
                  ),
                ),
                if (widget.isAdmin) ...[
                  TextButton.icon(
                    onPressed: () => _openScheduleForm(existing: item),
                    icon: const Icon(Icons.edit_outlined,
                        size: 16, color: Color(0xFF5B5580)),
                    label: const Text(
                      'Ubah',
                      style: TextStyle(color: Color(0xFF5B5580), fontSize: 12),
                    ),
                  ),
                  if (item.status != 'Batal')
                    TextButton.icon(
                      onPressed: () => _cancelScheduleDialog(item),
                      icon: const Icon(Icons.cancel_outlined,
                          size: 16, color: Colors.red),
                      label: const Text(
                        'Batalkan',
                        style: TextStyle(color: Colors.red, fontSize: 12),
                      ),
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