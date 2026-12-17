import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import '../../constants.dart';
import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';
import '../../services/auth_service.dart';
import '../../services/session_service.dart';
import '../../services/inventory_service.dart';
import '../../widgets/report_date_filter.dart';
import '../../widgets/user_avatar.dart';
import 'fr11_profil_screen.dart';
import 'home_dashboard_screen.dart';

class FR10PengajuanBarangScreen extends StatefulWidget {
  const FR10PengajuanBarangScreen({Key? key}) : super(key: key);

  @override
  State<FR10PengajuanBarangScreen> createState() =>
      _FR10PengajuanBarangScreenState();
}

class _FR10PengajuanBarangScreenState extends State<FR10PengajuanBarangScreen> {
  List<ProductItem> _products = InventoryService.defaultProducts();
  List<StockRequestItem> _requests = InventoryService.defaultStockRequests();
  bool _isLoading = false;
  bool _isSubmitting = false;

  String _selectedStatusFilter = 'Semua';
  DateTimeRange? _requestPeriod;

  // Filter Bulan: 0 = Semua Bulan, 1..12 = Januari..Desember
  int _selectedMonthFilter = DateTime.now().month;
  // Filter Tahun: 0 = Semua Tahun
  int _selectedYearFilter = DateTime.now().year;

  static const List<String> _monthNames = [
    'Semua Bulan',
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  static const Map<String, int> _shortMonthMap = {
    'jan': 1,
    'feb': 2,
    'mar': 3,
    'apr': 4,
    'mei': 5,
    'may': 5,
    'jun': 6,
    'jul': 7,
    'agu': 8,
    'aug': 8,
    'sep': 9,
    'okt': 10,
    'oct': 10,
    'nov': 11,
    'des': 12,
    'dec': 12,
  };

  final _formKey = GlobalKey<FormState>();
  final _dialogFormKey = GlobalKey<FormState>();
  int? _selectedProductId;
  JenisPengajuanStok _selectedJenis = JenisPengajuanStok.tambah;
  final TextEditingController _qtyCtrl = TextEditingController();
  final TextEditingController _alasanCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadAllData();
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _alasanCtrl.dispose();
    super.dispose();
  }

  /// Parsing tanggal pengajuan dari format "11 Des 2026" maupun "2026-12-11"
  DateTime? _parseTanggalPengajuan(String raw) {
    final cleaned = raw.trim();
    if (cleaned.isEmpty) return null;

    // Coba format ISO (YYYY-MM-DD...)
    final isoParsed = DateTime.tryParse(cleaned.split(' ').first);
    if (isoParsed != null) return isoParsed;

    // Format "11 Des 2026"
    final parts = cleaned.split(RegExp(r'\s+'));
    if (parts.length >= 3) {
      final day = int.tryParse(parts[0]);
      final monthKey = parts[1].toLowerCase().substring(
          0, parts[1].length >= 3 ? 3 : parts[1].length);
      final month = _shortMonthMap[monthKey];
      final year = int.tryParse(parts[2]);
      if (day != null && month != null && year != null) {
        return DateTime(year, month, day);
      }
    }
    return null;
  }

  bool _matchesMonthYearFilter(String tanggalPengajuan) {
    if (_selectedMonthFilter == 0 && _selectedYearFilter == 0) return true;
    final parsed = _parseTanggalPengajuan(tanggalPengajuan);
    if (parsed == null) return true;
    if (_selectedMonthFilter != 0 && parsed.month != _selectedMonthFilter) {
      return false;
    }
    if (_selectedYearFilter != 0 && parsed.year != _selectedYearFilter) {
      return false;
    }
    return true;
  }

  List<int> get _availableYears {
    final years = <int>{DateTime.now().year};
    for (final r in _requests) {
      final dt = _parseTanggalPengajuan(r.tanggalPengajuan);
      if (dt != null) years.add(dt.year);
    }
    final list = years.toList()..sort((a, b) => b.compareTo(a));
    return list;
  }

  ProductItem get _currentSelectedProduct {
    if (_products.isEmpty) {
      return ProductItem(
        id: 0,
        kodeBarang: '-',
        namaBarang: 'Belum ada barang dipilih',
        kategori: 'Plastik',
        satuan: 'Pack',
        stokGudang: 0,
        stokSales: 0,
        fotoUrl: 'preset:plastik',
      );
    }

    final found = _products.where((p) => p.id == _selectedProductId).toList();
    if (found.isNotEmpty) return found.first;
    return _products.first;
  }

  Future<void> _loadAllData() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final user = authProvider.currentUser;
    final isManager = (user?.isSuperAdmin == true || user?.isAdmin == true);
    final salesId = isManager ? null : user?.id;

    final cachedProds = await InventoryService.loadCachedProducts();
    final cachedReqs = await InventoryService.loadCachedRequests();
    final initialFilteredReqs = isManager
        ? cachedReqs
        : (salesId != null
            ? cachedReqs.where((r) => r.salesId == salesId).toList()
            : cachedReqs);

    if (mounted) {
      setState(() {
        _products = cachedProds;
        _requests = initialFilteredReqs;
        if (_products.isNotEmpty &&
            !_products.any((p) => p.id == _selectedProductId)) {
          _selectedProductId = _products.first.id;
        }
      });
    }

    if (InventoryService.isTestEnv) return;

    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final fetchedProds =
          await InventoryService.fetchProducts(salesId: user?.id);
      final fetchedReqs =
          await InventoryService.fetchStockRequests(salesId: salesId);
      if (mounted) {
        setState(() {
          _products = fetchedProds;
          _requests = fetchedReqs;
          if (!_products.any((p) => p.id == _selectedProductId) &&
              _products.isNotEmpty) {
            final plastik = _products
                .where((p) => p.kategori.toLowerCase() == 'plastik')
                .toList();
            _selectedProductId =
                plastik.isNotEmpty ? plastik.first.id : _products.first.id;
          }
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _submitStockRequest({bool closeDialogOnSuccess = false}) async {
    final activeFormState = closeDialogOnSuccess
        ? _dialogFormKey.currentState
        : _formKey.currentState;
    if (activeFormState != null && !activeFormState.validate()) return;

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final user = authProvider.currentUser;
    final salesId = user?.id ?? 0;
    final salesName = (user?.name.isNotEmpty == true) ? user!.name : 'Sales';
    final salesEmail = (user?.email.isNotEmpty == true) ? user!.email : '';

    final selectedProd = _currentSelectedProduct;
    if (_products.isEmpty || selectedProd.id == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Silakan pilih barang yang ditambahkan oleh Owner/Admin.'),
          backgroundColor: context.isDark ? context.dangerFill : kDangerColor,
        ),
      );
      return;
    }

    final qty = int.tryParse(_qtyCtrl.text.trim()) ?? 0;
    if (qty <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Jumlah barang yang diajukan harus lebih dari 0.'),
          backgroundColor: context.isDark ? context.dangerFill : kDangerColor,
        ),
      );
      return;
    }

    final String alasanText = _selectedJenis == JenisPengajuanStok.retur
        ? _alasanCtrl.text.trim()
        : (_alasanCtrl.text.trim().isNotEmpty
            ? _alasanCtrl.text.trim()
            : 'Pengajuan Tambah Stok');

    if (_selectedJenis == JenisPengajuanStok.retur && alasanText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Alasan pengajuan retur barang wajib diisi.'),
          backgroundColor: context.isDark ? context.dangerFill : kDangerColor,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    final editing = _editing;
    if (editing != null) {
      final dialog = ModalRoute.of(_dialogFormKey.currentContext!);
      try {
        final token = await SessionService().getToken();
        final url = await AuthService.resolveBaseUrl();
        final response = await http.patch(Uri.parse('$url/stock-requests/${editing.id}'),
          headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
          body: jsonEncode({'product_id': selectedProd.id, 'jenis': StockRequestItem.jenisToApi(_selectedJenis),
            'qty_diajukan': qty, 'alasan': alasanText})).timeout(const Duration(seconds: 8));
        final body = jsonDecode(response.body);
        if (response.statusCode != 200) {
          _editError = body['message'] ?? 'Koreksi gagal disimpan.';
          return;
        }
        final revised = StockRequestItem.fromJson(body['data']);
        final cached = await InventoryService.loadCachedRequests();
        cached.removeWhere((r) => r.id == editing.id);
        await InventoryService.saveCachedRequests([revised, ...cached]);
        if (!mounted) return;
        _requests = [revised, ..._requests.where((r) => r.id != editing.id)];
        if (dialog?.isCurrent == true) Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Koreksi terkirim. Menunggu persetujuan.')));
      } catch (_) {
        _editError = 'Gagal menyimpan koreksi. Periksa koneksi dan coba lagi.';
      } finally {
        if (mounted) setState(() => _isSubmitting = false);
      }
      return;
    }

    final now = DateTime.now();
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
      'Des'
    ];
    final formattedDate = '${now.day} ${months[now.month - 1]} ${now.year}';
    final allReqs = await InventoryService.loadCachedRequests();
    final nextId = (allReqs.isEmpty
        ? 1
        : allReqs.map((e) => e.id).reduce((a, b) => a > b ? a : b) + 1);

    StockRequestItem newReq = StockRequestItem(
      id: nextId,
      kodePengajuan: 'REQ-${now.year}-${nextId.toString().padLeft(3, '0')}',
      salesId: salesId,
      salesName: salesName,
      salesEmail: salesEmail,
      productId: selectedProd.id,
      kodeBarang: selectedProd.kodeBarang,
      namaBarang: selectedProd.namaBarang,
      kategori: selectedProd.kategori,
      satuan: selectedProd.satuan,
      fotoUrl: selectedProd.fotoUrl ?? 'preset:plastik',
      stokGudang: selectedProd.stokGudang,
      stokSales: selectedProd.stokSales,
      jenis: _selectedJenis,
      qtyDiajukan: qty,
      alasan: alasanText,
      tanggalPengajuan: formattedDate,
      status: StatusPengajuanStok.menunggu,
    );

    allReqs.removeWhere((r) => r.id == newReq.id);
    allReqs.insert(0, newReq);
    await InventoryService.saveCachedRequests(allReqs);

    if (mounted) {
      setState(() {
        _requests.removeWhere((r) => r.id == newReq.id);
        _requests.insert(0, newReq);
        _isSubmitting = false;
        _qtyCtrl.clear();
        _alasanCtrl.clear();
      });
    }

    if (closeDialogOnSuccess && mounted && Navigator.canPop(context)) {
      Navigator.pop(context);
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: Colors.white),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Pengajuan ${newReq.jenisFullLabel} "${newReq.namaBarang}" (${newReq.qtyDiajukan} ${newReq.satuan}) berhasil dikirim dan menunggu persetujuan Admin/Owner!',
                ),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF1D4ED8),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }

    if (!InventoryService.isTestEnv) {
      try {
        await AuthService.resolveBaseUrl();
        final response = await http
            .post(
              Uri.parse('${AuthService.activeBaseUrl}/stock-requests'),
              headers: {
                'Content-Type': 'application/json',
                'Accept': 'application/json',
              },
              body: jsonEncode({
                'sales_id': salesId,
                'sales_email': salesEmail,
                'product_id': selectedProd.id,
                'kode_barang_custom': selectedProd.kodeBarang,
                'nama_barang_custom': selectedProd.namaBarang,
                'kategori_custom': selectedProd.kategori,
                'satuan_custom': selectedProd.satuan,
                'foto_url_custom': selectedProd.fotoUrl ?? 'preset:plastik',
                'jenis': StockRequestItem.jenisToApi(_selectedJenis),
                'qty_diajukan': qty,
                'alasan': alasanText,
              }),
            )
            .timeout(const Duration(seconds: 4));

        if (response.statusCode == 201 || response.statusCode == 200) {
          final body = jsonDecode(response.body);
          if (body['data'] != null) {
            final serverReq = StockRequestItem.fromJson(
                Map<String, dynamic>.from(body['data']));
            final currentReqs = await InventoryService.loadCachedRequests();
            final sIdx = currentReqs.indexWhere((r) =>
                r.id == newReq.id ||
                r.kodePengajuan == newReq.kodePengajuan);
            if (sIdx != -1) {
              currentReqs[sIdx] = serverReq;
            } else {
              currentReqs.insert(0, serverReq);
            }
            await InventoryService.saveCachedRequests(currentReqs);
            if (mounted) {
              setState(() {
                final localIdx = _requests.indexWhere((r) =>
                    r.id == newReq.id ||
                    r.kodePengajuan == newReq.kodePengajuan);
                if (localIdx != -1) {
                  _requests[localIdx] = serverReq;
                }
              });
            }
          }
        }
      } catch (_) {}
    }
  }

  Future<void> _approveRequestByManager(
    StockRequestItem item, {
    int? customApprovedQty,
    int extraWarehouseStock = 0,
    String? adminNote,
  }) async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = authProvider.currentUser;
    final reviewerRole = (currentUser?.isSuperAdmin == true) ? 'Owner' : 'Admin';
    final reviewerDisplay = currentUser != null && currentUser.name.isNotEmpty
        ? '${currentUser.name} ($reviewerRole)'
        : reviewerRole;

    final finalApprovedQty = customApprovedQty ?? item.qtyDiajukan;
    final finalNote = (adminNote != null && adminNote.trim().isNotEmpty)
        ? adminNote.trim()
        : 'Disetujui oleh $reviewerDisplay. Stok telah diperbarui pada sistem.';

    setState(() {
      item.status = StatusPengajuanStok.disetujui;
      item.qtyDisetujui = finalApprovedQty;
      item.catatanAdmin = finalNote;
      item.diprosesOleh = reviewerDisplay;

      int prodIdx = _products.indexWhere(
        (p) =>
            (item.productId != null && p.id == item.productId) ||
            p.namaBarang.toLowerCase() == item.namaBarang.toLowerCase(),
      );

      if (prodIdx == -1) {
        final newProdId = _products.isEmpty
            ? 1
            : (_products.map((e) => e.id).reduce((a, b) => a > b ? a : b) + 1);
        final createdProd = ProductItem(
          id: newProdId,
          kodeBarang: item.kodeBarang.isNotEmpty
              ? item.kodeBarang
              : 'BRG-${newProdId.toString().padLeft(3, '0')}',
          namaBarang: item.namaBarang,
          kategori: item.kategori,
          deskripsi:
              'Produk ditambahkan dari pengajuan stok sales (${item.alasan})',
          satuan: item.satuan,
          stokGudang: extraWarehouseStock > 0 ? extraWarehouseStock : 50,
          stokSales: finalApprovedQty,
          fotoUrl: item.fotoUrl ?? 'preset:plastik',
          isActive: true,
        );
        _products.add(createdProd);
        item.productId = createdProd.id;
        item.stokGudang = createdProd.stokGudang;
        item.stokSales = createdProd.stokSales;
      } else {
        final prod = _products[prodIdx];
        if (extraWarehouseStock > 0) {
          prod.stokGudang += extraWarehouseStock;
        }
        if (item.jenis == JenisPengajuanStok.tambah) {
          prod.stokSales += finalApprovedQty;
          if (prod.stokGudang >= finalApprovedQty) {
            prod.stokGudang -= finalApprovedQty;
          }
          prod.isActive = true;
        } else if (item.jenis == JenisPengajuanStok.kurang) {
          prod.stokSales = (prod.stokSales - finalApprovedQty).clamp(0, 999999);
        } else if (item.jenis == JenisPengajuanStok.retur) {
          prod.stokSales = (prod.stokSales - finalApprovedQty).clamp(0, 999999);
          prod.stokGudang += finalApprovedQty;
        }
        item.stokGudang = prod.stokGudang;
        item.stokSales = prod.stokSales;
      }
    });

    await InventoryService.saveCachedProducts(_products);
    final allReqs = await InventoryService.loadCachedRequests();
    final idx = allReqs.indexWhere((r) => r.id == item.id);
    if (idx != -1) {
      allReqs[idx] = item;
    } else {
      allReqs.insert(0, item);
    }
    await InventoryService.saveCachedRequests(allReqs);

    if (!InventoryService.isTestEnv) {
      try {
        await AuthService.resolveBaseUrl();
        final response = await http
            .put(
              Uri.parse(
                  '${AuthService.activeBaseUrl}/stock-requests/${item.id}/status'),
              headers: {
                'Content-Type': 'application/json',
                'Accept': 'application/json',
              },
              body: jsonEncode({
                'status': 'disetujui',
                'qty_disetujui': finalApprovedQty,
                'tambahan_stok_gudang': extraWarehouseStock,
                'catatan_admin': finalNote,
                'reviewer_id': currentUser?.id,
                'reviewer_email': currentUser?.email,
              }),
            )
            .timeout(const Duration(seconds: 4));

        if (response.statusCode == 200) {
          await _loadAllData();
        }
      } catch (_) {}
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle, color: Colors.white),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Pengajuan "${item.namaBarang}" ($finalApprovedQty ${item.satuan}) DISETUJUI! Stok Sales & Gudang telah diperbarui.',
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF15803D),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _rejectRequestByManager(
      StockRequestItem item, String reason) async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = authProvider.currentUser;
    final reviewerRole = (currentUser?.isSuperAdmin == true) ? 'Owner' : 'Admin';
    final reviewerDisplay = currentUser != null && currentUser.name.isNotEmpty
        ? '${currentUser.name} ($reviewerRole)'
        : reviewerRole;

    final finalReason = reason.trim().isNotEmpty
        ? reason.trim()
        : 'Pengajuan stok ditolak oleh $reviewerDisplay.';

    setState(() {
      item.status = StatusPengajuanStok.ditolak;
      item.qtyDisetujui = 0;
      item.catatanAdmin = finalReason;
      item.diprosesOleh = reviewerDisplay;
    });

    final allReqs = await InventoryService.loadCachedRequests();
    final idx = allReqs.indexWhere((r) => r.id == item.id);
    if (idx != -1) {
      allReqs[idx] = item;
    } else {
      allReqs.insert(0, item);
    }
    await InventoryService.saveCachedRequests(allReqs);

    if (!InventoryService.isTestEnv) {
      try {
        await AuthService.resolveBaseUrl();
        await http
            .put(
              Uri.parse(
                  '${AuthService.activeBaseUrl}/stock-requests/${item.id}/status'),
              headers: {
                'Content-Type': 'application/json',
                'Accept': 'application/json',
              },
              body: jsonEncode({
                'status': 'ditolak',
                'catatan_admin': finalReason,
                'reviewer_id': currentUser?.id,
                'reviewer_email': currentUser?.email,
              }),
            )
            .timeout(const Duration(seconds: 4));
      } catch (_) {}
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.cancel_rounded, color: Colors.white),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Pengajuan "${item.namaBarang}" telah DITOLAK.'),
            ),
          ],
        ),
        backgroundColor: const Color(0xFFDC2626),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showRejectDialog(StockRequestItem item) {
    final reasonCtrl = TextEditingController();
    final rejectFormKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: context.panelColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.cancel_rounded, color: context.adaptiveColor(const Color(0xFFDC2626))),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Tolak Pengajuan Barang',
                style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: context.inkColor),
              ),
            ),
          ],
        ),
        content: Form(
          key: rejectFormKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Masukkan alasan penolakan untuk pengajuan "${item.namaBarang}" (${item.qtyDiajukan} ${item.satuan}) dari ${item.salesName}:',
                style: TextStyle(fontSize: 13, color: context.inkColor),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: reasonCtrl,
                maxLines: 3,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Alasan Penolakan *',
                  hintText:
                      'Contoh: Stok gudang kosong atau kuota pengajuan melebihi batas...',
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Alasan penolakan wajib diisi';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Batal', style: TextStyle(color: context.mutedColor)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () {
              if (!rejectFormKey.currentState!.validate()) return;
              Navigator.pop(ctx);
              _rejectRequestByManager(item, reasonCtrl.text.trim());
            },
            child: const Text(
              'Tolak Pengajuan',
              style:
                  TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteRequest(StockRequestItem item) async {
    setState(() {
      _requests.removeWhere((r) => r.id == item.id);
    });
    final allReqs = await InventoryService.loadCachedRequests();
    allReqs.removeWhere((r) => r.id == item.id);
    await InventoryService.saveCachedRequests(allReqs);

    if (!InventoryService.isTestEnv) {
      try {
        await AuthService.resolveBaseUrl();
        await http
            .delete(Uri.parse(
                '${AuthService.activeBaseUrl}/stock-requests/${item.id}'))
            .timeout(const Duration(seconds: 4));
      } catch (_) {}
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Pengajuan "${item.namaBarang}" telah dihapus.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showDetailAndActionDialog(StockRequestItem item,
      {required bool isManager}) {
    final qtyApproveCtrl = TextEditingController(
      text: (item.qtyDisetujui ?? item.qtyDiajukan).toString(),
    );
    final restockGudangCtrl = TextEditingController(text: '0');
    final noteCtrl = TextEditingController(text: item.catatanAdmin ?? '');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: context.panelColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        titlePadding: const EdgeInsets.fromLTRB(20, 18, 12, 0),
        title: Row(
          children: [
            Icon(
              isManager ? Icons.fact_check_rounded : Icons.inventory_2_rounded,
              color: context.adaptiveColor(const Color(0xFF1D4ED8)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                isManager
                    ? 'Penerimaan & Verifikasi Pengajuan Barang'
                    : 'Detail Pengajuan Barang',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: context.inkColor,
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close, size: 20),
              onPressed: () => Navigator.pop(ctx),
            ),
          ],
        ),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Divider(),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: context.adaptiveColor(const Color(0xFFF8FAFC)),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: context.adaptiveColor(const Color(0xFFE2E8F0))),
                  ),
                  child: Row(
                    children: [
                      ProductThumbnailWidget(
                        fotoUrl: item.fotoUrl,
                        namaBarang: item.namaBarang,
                        kategori: item.kategori,
                        size: 56,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.kategori,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: context.adaptiveColor(const Color(0xFF1E293B)),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              item.namaBarang,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: context.adaptiveColor(const Color(0xFF1D4ED8)),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Kode: ${item.kodeBarang} • Pengaju: ${item.salesName}',
                              style: TextStyle(
                                  fontSize: 12, color: context.mutedColor),
                            ),
                          ],
                        ),
                      ),
                      _buildStatusBadge(item.status),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth < 380) {
                      return Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: _buildDetailMetricBox(
                                  label: 'Tanggal Pengajuan',
                                  value: item.tanggalPengajuan,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _buildDetailMetricBox(
                                  label: 'Jenis Pengajuan',
                                  value: item.jenisFullLabel,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: _buildDetailMetricBox(
                              label: 'Jumlah Diajukan',
                              value: '${item.qtyDiajukan} ${item.satuan}',
                              highlight: true,
                            ),
                          ),
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(
                          child: _buildDetailMetricBox(
                            label: 'Tanggal Pengajuan',
                            value: item.tanggalPengajuan,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildDetailMetricBox(
                            label: 'Jenis Pengajuan',
                            value: item.jenisFullLabel,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildDetailMetricBox(
                            label: 'Jumlah Diajukan',
                            value: '${item.qtyDiajukan} ${item.satuan}',
                            highlight: true,
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _buildDetailMetricBox(
                        label: 'Stok Saat Ini (di Sales)',
                        value: '${item.stokSales} ${item.satuan}',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildDetailMetricBox(
                        label: 'Stok Gudang Pusat',
                        value: '${item.stokGudang} ${item.satuan}',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'Alasan Pengajuan Sales:',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: context.inkColor),
                ),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.adaptiveColor(const Color(0xFFF8FAFC)),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: context.adaptiveColor(const Color(0xFFE2E8F0))),
                  ),
                  child: Text(
                    item.alasan,
                    style: TextStyle(
                        fontSize: 13, color: context.inkColor, height: 1.4),
                  ),
                ),
                if (item.catatanAdmin != null &&
                    item.catatanAdmin!.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Catatan Admin / Owner:',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: context.inkColor),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: item.status == StatusPengajuanStok.ditolak
                          ? context.adaptiveColor(const Color(0xFFFEF2F2))
                          : context.adaptiveColor(const Color(0xFFEFF6FF)),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: item.status == StatusPengajuanStok.ditolak
                            ? context.adaptiveColor(const Color(0xFFFECACA))
                            : context.adaptiveColor(const Color(0xFFBFDBFE)),
                      ),
                    ),
                    child: Text(
                      item.catatanAdmin!,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: item.status == StatusPengajuanStok.ditolak
                            ? context.adaptiveColor(const Color(0xFFB91C1C))
                            : context.adaptiveColor(const Color(0xFF1E40AF)),
                      ),
                    ),
                  ),
                ],
                if (isManager) ...[
                  const SizedBox(height: 18),
                  const Divider(),
                  const SizedBox(height: 10),
                  Text(
                    'Panel Persetujuan & Penambahan Stok (Admin / Owner)',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      color: context.adaptiveColor(const Color(0xFF1E3A5F)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: qtyApproveCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'Jumlah Disetujui (${item.satuan})',
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: restockGudangCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'Tambah Stok Gudang (+)',
                            hintText: 'Opsional restock',
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: noteCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'Catatan (Wajib diisi jika menolak)',
                      hintText:
                          'Masukkan catatan persetujuan atau alasan penolakan...',
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.all(12),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        actions: [
          if (!isManager)
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Tutup'),
            ),
          if (isManager) ...[
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: context.adaptiveColor(const Color(0xFFDC2626)),
                side: const BorderSide(color: Color(0xFFDC2626)),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () {
                if (noteCtrl.text.trim().isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                          'Harap isi alasan penolakan pada kolom catatan terlebih dahulu.'),
                      backgroundColor: Color(0xFFDC2626),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                  return;
                }
                Navigator.pop(ctx);
                _rejectRequestByManager(item, noteCtrl.text.trim());
              },
              icon: const Icon(Icons.close, size: 17),
              label: const Text('Tolak Pengajuan'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF15803D),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
              onPressed: () {
                Navigator.pop(ctx);
                final approvedQty =
                    int.tryParse(qtyApproveCtrl.text.trim()) ?? item.qtyDiajukan;
                final extraGudang =
                    int.tryParse(restockGudangCtrl.text.trim()) ?? 0;
                _approveRequestByManager(
                  item,
                  customApprovedQty: approvedQty,
                  extraWarehouseStock: extraGudang,
                  adminNote: noteCtrl.text,
                );
              },
              icon: const Icon(Icons.check_circle_outline,
                  color: Colors.white, size: 18),
              label: const Text(
                'Terima & Update Stok',
                style:
                    TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDetailMetricBox({
    required String label,
    required String value,
    bool highlight = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: highlight ? context.adaptiveColor(const Color(0xFFEFF6FF)) : context.panelColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlight ? context.adaptiveColor(const Color(0xFF93C5FD)) : context.adaptiveColor(const Color(0xFFE2E8F0)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 10.5, color: context.mutedColor),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: highlight ? context.adaptiveColor(const Color(0xFF1D4ED8)) : context.inkColor,
            ),
          ),
        ],
      ),
    );
  }

  StockRequestItem? _editing;
  String? _editError;

  void _openAjukanPengajuanModal([StockRequestItem? item]) {
    _editing = item;
    _editError = null;
    setState(() {
      _selectedJenis = JenisPengajuanStok.tambah;
      _qtyCtrl.text = item?.qtyDiajukan.toString() ?? '';
      _alasanCtrl.text = item?.alasan ?? '';
      if (item != null) {
        _selectedJenis = item.jenis;
        _selectedProductId = item.productId ?? 0;
      }
      if (_products.isNotEmpty &&
          !_products.any((p) => p.id == _selectedProductId)) {
        _selectedProductId = _products.first.id;
      }
    });

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: SingleChildScrollView(
              child: _buildAjukanPengajuanCombinedSection(
                isInsideDialog: true,
                onDialogStateChanged: () { if (ctx.mounted) setDialogState(() {}); },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMonthYearFilterBar(Color roleColor) {
    final years = _availableYears;
    final hasActiveMonthFilter =
        _selectedMonthFilter != 0 || _selectedYearFilter != 0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: context.adaptiveColor(const Color(0xFFF8FAFC)),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.adaptiveColor(const Color(0xFFE2E8F0))),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.calendar_month_rounded, size: 18, color: context.adaptiveColor(roleColor)),
              const SizedBox(width: 6),
              Text(
                'Filter Periode:',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: context.adaptiveColor(const Color(0xFF334155)),
                ),
              ),
            ],
          ),
          // Dropdown Bulan
          Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: context.panelColor,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: _selectedMonthFilter != 0
                    ? context.adaptiveColor(roleColor)
                    : context.adaptiveColor(const Color(0xFFCBD5E1)),
              ),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: _selectedMonthFilter,
                icon: Icon(Icons.keyboard_arrow_down_rounded,
                    size: 18, color: context.adaptiveColor(roleColor)),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: context.adaptiveColor(const Color(0xFF0F172A)),
                ),
                items: List.generate(_monthNames.length, (idx) {
                  return DropdownMenuItem<int>(
                    value: idx,
                    child: Text(_monthNames[idx]),
                  );
                }),
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _selectedMonthFilter = val);
                  }
                },
              ),
            ),
          ),
          // Dropdown Tahun
          Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: context.panelColor,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: _selectedYearFilter != 0
                    ? context.adaptiveColor(roleColor)
                    : context.adaptiveColor(const Color(0xFFCBD5E1)),
              ),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: _selectedYearFilter,
                icon: Icon(Icons.keyboard_arrow_down_rounded,
                    size: 18, color: context.adaptiveColor(roleColor)),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: context.adaptiveColor(const Color(0xFF0F172A)),
                ),
                items: [
                  const DropdownMenuItem<int>(
                    value: 0,
                    child: Text('Semua Tahun'),
                  ),
                  ...years.map(
                    (y) => DropdownMenuItem<int>(
                      value: y,
                      child: Text('$y'),
                    ),
                  ),
                ],
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _selectedYearFilter = val);
                  }
                },
              ),
            ),
          ),
          if (hasActiveMonthFilter)
            TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: context.adaptiveColor(const Color(0xFF64748B)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () {
                setState(() {
                  _selectedMonthFilter = 0;
                  _selectedYearFilter = 0;
                });
              },
              icon: const Icon(Icons.close, size: 15),
              label: const Text(
                'Semua Waktu',
                style: TextStyle(fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final user = authProvider.currentUser;
    final isManager = (user?.isSuperAdmin == true || user?.isAdmin == true);

    final isAdmin = user?.isAdmin == true;
    final requests = _requests.where((r) {
      if (isAdmin &&
          !ReportDateFilter.includes(r.tanggalPengajuan, _requestPeriod)) {
        return false;
      }
      if (!_matchesMonthYearFilter(r.tanggalPengajuan)) {
        return false;
      }
      return true;
    }).toList();

    final filteredRequests = requests.where((r) {
      if (_selectedStatusFilter == 'Menunggu') {
        return r.status == StatusPengajuanStok.menunggu;
      }
      if (_selectedStatusFilter == 'Disetujui') {
        return r.status == StatusPengajuanStok.disetujui;
      }
      if (_selectedStatusFilter == 'Ditolak') {
        return r.status == StatusPengajuanStok.ditolak;
      }
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: context.pageColor,
      appBar: AppBar(
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: context.inkColor),
          tooltip: 'Kembali ke Dashboard',
          onPressed: _backToDashboard,
        ),
        title: Text(
          isManager ? 'Penerimaan Pengajuan Barang' : 'Pengajuan Barang Sales',
          style: TextStyle(
            color: context.inkColor,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        backgroundColor: context.panelColor,
        elevation: 0.5,
        iconTheme: IconThemeData(color: context.inkColor),
        actions: [
          IconButton(
            tooltip: 'Muat Ulang Data',
            onPressed: _isLoading ? null : _loadAllData,
            icon: _isLoading
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: context.actionColor),
                  )
                : Icon(Icons.refresh_rounded, color: context.inkColor),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12, left: 4),
            child: InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: () => _showSalesProfilePopup(user, isManager),
              child: UserAvatar(
                photoUrl: user?.photoUrl,
                name: user?.name ?? 'Sales',
                radius: 17,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSalesProfileBanner(user, isManager),
              const SizedBox(height: 14),
              if (isManager) ...[
                if (isAdmin)
                  ReportDateFilter(
                    range: _requestPeriod,
                    onChanged: (range) => setState(() => _requestPeriod = range),
                  ),
                _buildManagerStatsCards(requests),
                const SizedBox(height: 14),
              ],
              _buildPengajuanTableCard(filteredRequests, isManager),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildManagerStatsCards(List<StockRequestItem> requests) {
    final total = requests.length;
    final pending =
        requests.where((r) => r.status == StatusPengajuanStok.menunggu).length;
    final approved = requests
        .where((r) => r.status == StatusPengajuanStok.disetujui)
        .length;
    final rejected =
        requests.where((r) => r.status == StatusPengajuanStok.ditolak).length;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 640;
        final cards = [
          _buildStatCard(
            title: 'Total Masuk',
            count: '$total',
            icon: Icons.all_inbox_rounded,
            color: context.adaptiveColor(const Color(0xFF1D4ED8)),
            bgColor: context.adaptiveColor(const Color(0xFFEFF6FF)),
          ),
          _buildStatCard(
            title: 'Menunggu',
            count: '$pending',
            icon: Icons.hourglass_top_rounded,
            color: context.adaptiveColor(const Color(0xFFD97706)),
            bgColor: context.adaptiveColor(const Color(0xFFFFFBEB)),
          ),
          _buildStatCard(
            title: 'Diterima',
            count: '$approved',
            icon: Icons.check_circle_rounded,
            color: context.adaptiveColor(const Color(0xFF15803D)),
            bgColor: context.adaptiveColor(const Color(0xFFDCFCE7)),
          ),
          _buildStatCard(
            title: 'Ditolak',
            count: '$rejected',
            icon: Icons.cancel_rounded,
            color: context.adaptiveColor(const Color(0xFFDC2626)),
            bgColor: context.adaptiveColor(const Color(0xFFFEE2E2)),
          ),
        ];

        if (isNarrow) {
          return GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 2.1,
            children: cards,
          );
        }

        return Row(
          children: cards
              .map((c) => Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: c,
                    ),
                  ))
              .toList(),
        );
      },
    );
  }

  Widget _buildStatCard({
    required String title,
    required String count,
    required IconData icon,
    required Color color,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: context.panelColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.adaptiveColor(const Color(0xFFE2E8F0))),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 11,
                    color: context.adaptiveColor(const Color(0xFF64748B)),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  count,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _profileLabelForRole(UserModel? user) {
    if (user?.isSuperAdmin == true) return 'Profil Owner';
    if (user?.isAdmin == true) return 'Profil Admin';
    return 'Profil Sales';
  }

  Color _rolePrimaryColor(UserModel? user) {
    if (user?.isSuperAdmin == true) return const Color(0xFF6B21A8);
    if (user?.isAdmin == true) return const Color(0xFF1D4ED8);
    return const Color(0xFF047857);
  }

  Color _roleLightColor(UserModel? user) {
    if (user?.isSuperAdmin == true) return context.adaptiveColor(const Color(0xFFF3E8FF));
    if (user?.isAdmin == true) return context.adaptiveColor(const Color(0xFFEFF6FF));
    return context.adaptiveColor(const Color(0xFFECFDF5));
  }

  LinearGradient _roleGradient(UserModel? user) {
    if (user?.isSuperAdmin == true) {
      return const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF6B21A8), Color(0xFF4C1D95)],
      );
    }
    if (user?.isAdmin == true) {
      return const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF1D4ED8), Color(0xFF1E3A8A)],
      );
    }
    return const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF047857), Color(0xFF065F46)],
    );
  }

  Widget _buildSalesProfileBanner(UserModel? user, bool isManager) {
    final userName =
        (user?.name.isNotEmpty == true) ? user!.name : 'Sales Aktif';
    final userEmail =
        (user?.email.isNotEmpty == true) ? user!.email : 'CV Maju Bersama';
    final roleTitle = user?.roleDisplayTitle ?? 'Sales Lapangan';
    final profileLabel = _profileLabelForRole(user);
    final roleColor = _rolePrimaryColor(user);

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _showSalesProfilePopup(user, isManager),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          gradient: _roleGradient(user),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: roleColor.withValues(alpha: 0.22),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: context.panelColor,
                shape: BoxShape.circle,
              ),
              child: UserAvatar(
                photoUrl: user?.photoUrl,
                name: userName,
                radius: 24,
                backgroundColor: context.panelColor,
                textColor: context.adaptiveColor(roleColor),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        userName,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.white54),
                        ),
                        child: Text(
                          roleTitle,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    userEmail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white38),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.account_circle_outlined,
                      size: 16, color: Colors.white),
                  const SizedBox(width: 6),
                  Text(
                    profileLabel,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _backToDashboard() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    } else {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const HomeDashboardScreen()),
      );
    }
  }

  void _showSalesProfilePopup(UserModel? user, bool isManager) {
    final userName =
        (user?.name.isNotEmpty == true) ? user!.name : 'Sales Aktif';
    final userEmail = (user?.email.isNotEmpty == true) ? user!.email : '-';
    final userPhone = (user?.phone?.isNotEmpty == true) ? user!.phone! : '-';
    final roleTitle = user?.roleDisplayTitle ?? 'Sales Lapangan';
    final profileLabel = _profileLabelForRole(user);
    final roleColor = _rolePrimaryColor(user);
    final roleBgColor = _roleLightColor(user);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: context.panelColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        titlePadding: const EdgeInsets.fromLTRB(20, 18, 12, 0),
        title: Row(
          children: [
            Icon(Icons.badge_outlined, color: context.adaptiveColor(roleColor)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                profileLabel,
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.bold,
                  color: context.inkColor,
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close, size: 20),
              onPressed: () => Navigator.pop(ctx),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Divider(),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: context.adaptiveColor(roleColor), width: 2),
              ),
              child: UserAvatar(
                photoUrl: user?.photoUrl,
                name: userName,
                radius: 38,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              userName,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: context.inkColor,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: roleBgColor,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                roleTitle,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: context.adaptiveColor(roleColor),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.adaptiveColor(const Color(0xFFF8FAFC)),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: context.adaptiveColor(const Color(0xFFE2E8F0))),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.email_outlined,
                          size: 16, color: context.mutedColor),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          userEmail,
                          style: TextStyle(
                              fontSize: 12.5, color: context.inkColor),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(Icons.phone_outlined,
                          size: 16, color: context.mutedColor),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          userPhone,
                          style: TextStyle(
                              fontSize: 12.5, color: context.inkColor),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tutup'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: roleColor,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const FR11ProfilScreen()),
              );
            },
            icon: const Icon(Icons.person_outline,
                size: 17, color: Colors.white),
            label: const Text('Profil Saya',
                style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildPengajuanTableCard(
      List<StockRequestItem> filteredRequests, bool isManager) {
    final user = context.read<AuthProvider>().currentUser;
    final roleColor = _rolePrimaryColor(user);
    final roleBgColor = _roleLightColor(user);

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isMobile = constraints.maxWidth < 600;

        return Container(
          decoration: BoxDecoration(
            color: context.panelColor,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: context.adaptiveColor(const Color(0xFFE2E8F0))),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          padding: EdgeInsets.all(isMobile ? 14 : 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: roleBgColor,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          isManager
                              ? Icons.fact_check_outlined
                              : Icons.inventory_2_outlined,
                          color: context.adaptiveColor(roleColor),
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Text(
                          isManager
                              ? 'Penerimaan Pengajuan Barang'
                              : 'Pengajuan Stok',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: context.adaptiveColor(const Color(0xFF0F172A)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (!isManager)
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: roleColor,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: _openAjukanPengajuanModal,
                      icon:
                          const Icon(Icons.add, size: 18, color: Colors.white),
                      label: const Text(
                        'Ajukan Barang',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              _buildMonthYearFilterBar(roleColor),
              const SizedBox(height: 14),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children:
                      ['Semua', 'Menunggu', 'Disetujui', 'Ditolak'].map((tab) {
                    final bool active = _selectedStatusFilter == tab;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(24),
                        onTap: () =>
                            setState(() => _selectedStatusFilter = tab),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 18, vertical: 8),
                          decoration: BoxDecoration(
                            color: active
                                ? roleColor
                                : context.adaptiveColor(const Color(0xFFF1F5F9)),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: active
                                  ? roleColor
                                  : context.adaptiveColor(const Color(0xFFE2E8F0)),
                            ),
                          ),
                          child: Text(
                            tab,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: active
                                  ? Colors.white
                                  : context.adaptiveColor(const Color(0xFF475569)),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 16),
              if (!isMobile) ...[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  decoration: BoxDecoration(
                    color: context.adaptiveColor(const Color(0xFFF8FAFC)),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: context.adaptiveColor(const Color(0xFFE2E8F0))),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 28,
                        child: Text(
                          'No',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: context.adaptiveColor(const Color(0xFF475569)),
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: Text(
                          'Tanggal Pengajuan',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: context.adaptiveColor(const Color(0xFF475569)),
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 4,
                        child: Text(
                          'Barang',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: context.adaptiveColor(const Color(0xFF475569)),
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          'Jenis',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: context.adaptiveColor(const Color(0xFF475569)),
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          'Jumlah',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: context.adaptiveColor(const Color(0xFF475569)),
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: Text(
                          'Status',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: context.adaptiveColor(const Color(0xFF475569)),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: isManager ? 175 : 112,
                        child: Text(
                          'Aksi',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: context.adaptiveColor(const Color(0xFF475569)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
              ],
              if (filteredRequests.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(Icons.inbox_outlined,
                            size: 42, color: context.adaptiveColor(Colors.grey.shade400)),
                        const SizedBox(height: 8),
                        Text(
                          'Belum ada data pengajuan stok pada filter ini.',
                          textAlign: TextAlign.center,
                          style:
                              TextStyle(color: context.mutedColor, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                )
              else if (isMobile)
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: filteredRequests.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final item = filteredRequests[index];
                    return _buildMobileRequestCard(index + 1, item, isManager);
                  },
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: filteredRequests.length,
                  separatorBuilder: (_, __) =>
                      Divider(height: 1, color: context.adaptiveColor(const Color(0xFFE2E8F0))),
                  itemBuilder: (context, index) {
                    final item = filteredRequests[index];
                    return _buildRequestRow(index + 1, item, isManager);
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMobileRequestCard(
      int rowNum, StockRequestItem item, bool isManager) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.adaptiveColor(const Color(0xFFF8FAFC)),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.adaptiveColor(const Color(0xFFE2E8F0))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: context.panelColor,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: context.adaptiveColor(const Color(0xFFCBD5E1))),
                ),
                child: Text(
                  '#$rowNum • ${item.tanggalPengajuan}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: context.adaptiveColor(const Color(0xFF334155)),
                  ),
                ),
              ),
              const Spacer(),
              _buildStatusBadge(item.status),
              const SizedBox(width: 4),
              SizedBox(
                width: 28,
                height: 28,
                child: PopupMenuButton<String>(
                  icon: Icon(Icons.more_vert,
                      size: 18, color: context.adaptiveColor(const Color(0xFF64748B))),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onSelected: (val) {
                    if (val == 'edit') { _openAjukanPengajuanModal(item); } else if (val == 'detail') {
                      _showDetailAndActionDialog(item, isManager: isManager);
                    } else if (val == 'approve') {
                      _approveRequestByManager(item);
                    } else if (val == 'reject') {
                      _showRejectDialog(item);
                    } else if (val == 'delete') {
                      _deleteRequest(item);
                    }
                  },
                  itemBuilder: (ctx) => [
                    if (!isManager && item.status != StatusPengajuanStok.disetujui)
                      const PopupMenuItem(value: 'edit', child: Text('Koreksi Pengajuan')),
                    PopupMenuItem(
                      value: 'detail',
                      child: Row(
                        children: [
                          Icon(Icons.visibility_outlined,
                              size: 18, color: context.adaptiveColor(const Color(0xFF1D4ED8))),
                          const SizedBox(width: 8),
                          const Text('Lihat Detail'),
                        ],
                      ),
                    ),
                    if (isManager &&
                        item.status != StatusPengajuanStok.disetujui)
                      PopupMenuItem(
                        value: 'approve',
                        child: Row(
                          children: [
                            Icon(Icons.check_circle_outline,
                                size: 18, color: context.adaptiveColor(const Color(0xFF15803D))),
                            const SizedBox(width: 8),
                            const Text('Setujui & Tambah Stok'),
                          ],
                        ),
                      ),
                    if (isManager && item.status != StatusPengajuanStok.ditolak)
                      PopupMenuItem(
                        value: 'reject',
                        child: Row(
                          children: [
                            Icon(Icons.cancel_outlined,
                                size: 18, color: context.adaptiveColor(const Color(0xFFDC2626))),
                            const SizedBox(width: 8),
                            const Text('Tolak Pengajuan'),
                          ],
                        ),
                      ),
                    if (item.status == StatusPengajuanStok.menunggu ||
                        isManager)
                      const PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(Icons.delete_outline,
                                size: 18, color: Colors.redAccent),
                            SizedBox(width: 8),
                            Text('Hapus Pengajuan'),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              ProductThumbnailWidget(
                fotoUrl: item.fotoUrl,
                namaBarang: item.namaBarang,
                kategori: item.kategori,
                size: 44,
                borderRadius: 10,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.namaBarang,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: context.adaptiveColor(const Color(0xFF0F172A)),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isManager
                          ? '${item.kategori} • Oleh: ${item.salesName}'
                          : 'Kategori: ${item.kategori}',
                      style: TextStyle(
                          fontSize: 11.5, color: context.adaptiveColor(const Color(0xFF64748B))),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: context.panelColor,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: context.adaptiveColor(const Color(0xFFE2E8F0))),
            ),
            child: Row(
              children: [
                _buildJenisBadge(item.jenis),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Jumlah: ${item.qtyDiajukan} ${item.satuan}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: context.adaptiveColor(const Color(0xFF0F172A)),
                    ),
                  ),
                ),
                SizedBox(
                  height: 30,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.adaptiveColor(const Color(0xFF1D4ED8)),
                      side: BorderSide(color: context.adaptiveColor(const Color(0xFF93C5FD))),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () =>
                        _showDetailAndActionDialog(item, isManager: isManager),
                    child: const Text(
                      'Lihat',
                      style: TextStyle(
                          fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (item.catatanAdmin != null &&
              item.catatanAdmin!.isNotEmpty &&
              item.status == StatusPengajuanStok.ditolak) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: context.adaptiveColor(const Color(0xFFFEF2F2)),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: context.adaptiveColor(const Color(0xFFFECACA))),
              ),
              child: Text(
                'Alasan Penolakan: "${item.catatanAdmin}"',
                style:
                    TextStyle(fontSize: 11.5, color: context.adaptiveColor(const Color(0xFFB91C1C))),
              ),
            ),
          ],
          if (isManager && item.status == StatusPengajuanStok.menunggu) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.adaptiveColor(const Color(0xFFDC2626)),
                      side: BorderSide(color: context.adaptiveColor(const Color(0xFFFECACA))),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () => _showRejectDialog(item),
                    icon: const Icon(Icons.close, size: 15),
                    label: const Text(
                      'Tolak',
                      style: TextStyle(
                          fontSize: 11.5, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF15803D),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () => _approveRequestByManager(item),
                    icon: const Icon(Icons.check_circle_outline,
                        size: 15, color: Colors.white),
                    label: const Text(
                      'Terima',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRequestRow(int rowNum, StockRequestItem item, bool isManager) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(
                width: 28,
                child: Text(
                  '$rowNum',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: context.adaptiveColor(const Color(0xFF334155)),
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.tanggalPengajuan,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: context.adaptiveColor(const Color(0xFF1E293B)),
                      ),
                    ),
                    if (isManager)
                      Text(
                        item.salesName,
                        style: TextStyle(
                            fontSize: 10.5, color: context.mutedColor),
                      ),
                  ],
                ),
              ),
              Expanded(
                flex: 4,
                child: Row(
                  children: [
                    ProductThumbnailWidget(
                      fotoUrl: item.fotoUrl,
                      namaBarang: item.namaBarang,
                      kategori: item.kategori,
                      size: 38,
                      borderRadius: 8,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.kategori,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: context.adaptiveColor(const Color(0xFF0F172A)),
                            ),
                          ),
                          Text(
                            item.namaBarang,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: context.adaptiveColor(const Color(0xFF64748B)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 2,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _buildJenisBadge(item.jenis),
                ),
              ),
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${item.qtyDiajukan}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: context.adaptiveColor(const Color(0xFF0F172A)),
                      ),
                    ),
                    Text(
                      item.satuan,
                      style: TextStyle(
                          fontSize: 11, color: context.adaptiveColor(const Color(0xFF64748B))),
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 3,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _buildStatusBadge(item.status),
                ),
              ),
              SizedBox(
                width: isManager ? 210 : 112,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (isManager &&
                          item.status == StatusPengajuanStok.menunggu) ...[
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF15803D),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 7),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: () => _approveRequestByManager(item),
                          icon: const Icon(Icons.check_circle_outline,
                              size: 14, color: Colors.white),
                          label: const Text(
                            'Terima',
                            style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: Colors.white),
                          ),
                        ),
                        const SizedBox(width: 6),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: context.adaptiveColor(const Color(0xFFDC2626)),
                            side: const BorderSide(color: Color(0xFFFCA5A5)),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 7),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: () => _showRejectDialog(item),
                          child: const Text(
                            'Tolak',
                            style: TextStyle(
                                fontSize: 11.5, fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ] else ...[
                        SizedBox(
                          height: 30,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: context.adaptiveColor(const Color(0xFF1D4ED8)),
                              side: BorderSide(color: context.adaptiveColor(const Color(0xFF93C5FD))),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            onPressed: () => _showDetailAndActionDialog(item,
                                isManager: isManager),
                            child: Text(
                              isManager ? 'Verifikasi' : 'Lihat',
                              style: const TextStyle(
                                  fontSize: 11.5, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                      ],
                      SizedBox(
                        width: 28,
                        height: 28,
                        child: PopupMenuButton<String>(
                          icon: Icon(Icons.more_vert,
                              size: 18, color: context.adaptiveColor(const Color(0xFF64748B))),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onSelected: (val) {
                            if (val == 'edit') { _openAjukanPengajuanModal(item); } else if (val == 'detail') {
                              _showDetailAndActionDialog(item,
                                  isManager: isManager);
                            } else if (val == 'approve') {
                              _approveRequestByManager(item);
                            } else if (val == 'reject') {
                              _showRejectDialog(item);
                            } else if (val == 'delete') {
                              _deleteRequest(item);
                            }
                          },
                          itemBuilder: (ctx) => [
                    if (!isManager && item.status != StatusPengajuanStok.disetujui)
                      const PopupMenuItem(value: 'edit', child: Text('Koreksi Pengajuan')),
                            PopupMenuItem(
                              value: 'detail',
                              child: Row(
                                children: [
                                  Icon(Icons.visibility_outlined,
                                      size: 18, color: context.adaptiveColor(const Color(0xFF1D4ED8))),
                                  const SizedBox(width: 8),
                                  const Text('Lihat Detail'),
                                ],
                              ),
                            ),
                            if (isManager &&
                                item.status != StatusPengajuanStok.disetujui)
                              PopupMenuItem(
                                value: 'approve',
                                child: Row(
                                  children: [
                                    Icon(Icons.check_circle_outline,
                                        size: 18, color: context.adaptiveColor(const Color(0xFF15803D))),
                                    const SizedBox(width: 8),
                                    const Text('Setujui & Tambah Stok'),
                                  ],
                                ),
                              ),
                            if (isManager &&
                                item.status != StatusPengajuanStok.ditolak)
                              PopupMenuItem(
                                value: 'reject',
                                child: Row(
                                  children: [
                                    Icon(Icons.cancel_outlined,
                                        size: 18, color: context.adaptiveColor(const Color(0xFFDC2626))),
                                    const SizedBox(width: 8),
                                    const Text('Tolak Pengajuan'),
                                  ],
                                ),
                              ),
                            if (item.status == StatusPengajuanStok.menunggu ||
                                isManager)
                              const PopupMenuItem(
                                value: 'delete',
                                child: Row(
                                  children: [
                                    Icon(Icons.delete_outline,
                                        size: 18, color: Colors.redAccent),
                                    SizedBox(width: 8),
                                    Text('Hapus Pengajuan'),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (item.alasan.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: context.adaptiveColor(const Color(0xFFF8FAFC)),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: context.adaptiveColor(const Color(0xFFE2E8F0))),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline,
                      size: 15, color: context.adaptiveColor(const Color(0xFF1D4ED8))),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Alasan: "${item.alasan}"',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 11.5, color: context.adaptiveColor(const Color(0xFF475569))),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (item.catatanAdmin != null &&
              item.catatanAdmin!.isNotEmpty &&
              item.status == StatusPengajuanStok.ditolak) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: context.adaptiveColor(const Color(0xFFFEF2F2)),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: context.adaptiveColor(const Color(0xFFFECACA))),
              ),
              child: Row(
                children: [
                  Icon(Icons.cancel_outlined,
                      size: 15, color: context.adaptiveColor(const Color(0xFFDC2626))),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Alasan Penolakan: "${item.catatanAdmin}"',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 11.5, color: context.adaptiveColor(const Color(0xFFB91C1C))),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildJenisBadge(JenisPengajuanStok jenis) {
    Color bg;
    Color fg;
    String text;

    switch (jenis) {
      case JenisPengajuanStok.tambah:
        bg = context.adaptiveColor(const Color(0xFFDCFCE7));
        fg = const Color(0xFF15803D);
        text = 'Tambah';
        break;
      case JenisPengajuanStok.kurang:
        bg = context.adaptiveColor(const Color(0xFFFEE2E2));
        fg = const Color(0xFFDC2626);
        text = 'Kurang';
        break;
      case JenisPengajuanStok.retur:
        bg = context.tintColor(const Color(0xFFFEF3C7));
        fg = const Color(0xFFB45309);
        text = 'Retur';
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: context.adaptiveColor(fg),
        ),
      ),
    );
  }

  Widget _buildStatusBadge(StatusPengajuanStok status) {
    Color bg;
    Color fg;
    String text;

    switch (status) {
      case StatusPengajuanStok.menunggu:
        bg = context.tintColor(const Color(0xFFFEF3C7));
        fg = const Color(0xFFD97706);
        text = 'Menunggu';
        break;
      case StatusPengajuanStok.disetujui:
        bg = context.adaptiveColor(const Color(0xFFDCFCE7));
        fg = const Color(0xFF15803D);
        text = 'Disetujui';
        break;
      case StatusPengajuanStok.ditolak:
        bg = context.adaptiveColor(const Color(0xFFFEE2E2));
        fg = const Color(0xFFDC2626);
        text = 'Ditolak';
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: context.adaptiveColor(fg),
        ),
      ),
    );
  }

  Widget _buildAjukanPengajuanCombinedSection({
    required bool isInsideDialog,
    VoidCallback? onDialogStateChanged,
  }) {
    final selectedProd = _currentSelectedProduct;

    return LayoutBuilder(
      builder: (context, constraints) {
        final canSplitSideBySide = constraints.maxWidth >= 540;
        if (canSplitSideBySide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 6,
                child: _buildAjukanFormCard(
                  selectedProd,
                  isInsideDialog: isInsideDialog,
                  onDialogStateChanged: onDialogStateChanged,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                flex: 4,
                child: _buildStokSaatIniPreviewCard(selectedProd),
              ),
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildAjukanFormCard(
              selectedProd,
              isInsideDialog: isInsideDialog,
              onDialogStateChanged: onDialogStateChanged,
            ),
            const SizedBox(height: 14),
            _buildStokSaatIniPreviewCard(selectedProd),
          ],
        );
      },
    );
  }

  Widget _buildAjukanFormCard(
    ProductItem selectedProd, {
    required bool isInsideDialog,
    VoidCallback? onDialogStateChanged,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: context.panelColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.adaptiveColor(const Color(0xFFE2E8F0))),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Form(
        key: isInsideDialog ? _dialogFormKey : _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    _editing == null ? 'Ajukan Pengajuan Barang' : 'Koreksi ${_editing!.kodePengajuan}',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.bold,
                      color: context.adaptiveColor(const Color(0xFF0F172A)),
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close,
                      size: 20, color: context.adaptiveColor(const Color(0xFF64748B))),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: () {
                    if (Navigator.canPop(context)) {
                      Navigator.pop(context);
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            Divider(height: 1, color: context.adaptiveColor(const Color(0xFFE2E8F0))),
            const SizedBox(height: 16),
            Row(
              children: [
                Text(
                  'Pilih Barang ',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: context.adaptiveColor(const Color(0xFF1E293B)),
                  ),
                ),
                const Text('*',
                    style: TextStyle(
                        color: Colors.red, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              key: ValueKey('prod_$_selectedProductId'),
              initialValue: _products.any((p) => p.id == _selectedProductId)
                  ? _selectedProductId
                  : (_products.isNotEmpty ? _products.first.id : null),
              isExpanded: true,
              hint: Text(
                'Pilih barang yang tersedia...',
                style: TextStyle(fontSize: 13, color: context.adaptiveColor(const Color(0xFF94A3B8))),
              ),
              decoration: InputDecoration(
                filled: true,
                fillColor: context.adaptiveColor(const Color(0xFFF8FAFC)),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: context.fieldBorderColor),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: context.fieldBorderColor),
                ),
              ),
              items: _products.map((prod) {
                return DropdownMenuItem<int>(
                  value: prod.id,
                  child: Row(
                    children: [
                      ProductThumbnailWidget(
                        fotoUrl: prod.fotoUrl,
                        namaBarang: prod.namaBarang,
                        kategori: prod.kategori,
                        size: 28,
                        borderRadius: 6,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${prod.kategori} - ${prod.namaBarang}',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: context.adaptiveColor(const Color(0xFF0F172A)),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
              validator: (v) {
                if (v == null) {
                  return 'Silakan pilih barang yang diajukan';
                }
                return null;
              },
              onChanged: (val) {
                if (val != null) {
                  setState(() => _selectedProductId = val);
                  onDialogStateChanged?.call();
                }
              },
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Text(
                  'Jenis Pengajuan ',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: context.adaptiveColor(const Color(0xFF1E293B)),
                  ),
                ),
                const Text('*',
                    style: TextStyle(
                        color: Colors.red, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                _buildJenisRadioOption(
                  JenisPengajuanStok.tambah,
                  'Tambah Stok',
                  onDialogStateChanged: onDialogStateChanged,
                ),
                _buildJenisRadioOption(
                  JenisPengajuanStok.retur,
                  'Retur Barang',
                  onDialogStateChanged: onDialogStateChanged,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Text(
                  'Jumlah ',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: context.adaptiveColor(const Color(0xFF1E293B)),
                  ),
                ),
                const Text('*',
                    style: TextStyle(
                        color: Colors.red, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _qtyCtrl,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.bold),
                    decoration: InputDecoration(
                      hintText: '5',
                      filled: true,
                      fillColor: context.panelColor,
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius:
                            const BorderRadius.horizontal(left: Radius.circular(10)),
                        borderSide: BorderSide(color: context.fieldBorderColor),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius:
                            const BorderRadius.horizontal(left: Radius.circular(10)),
                        borderSide: BorderSide(color: context.fieldBorderColor),
                      ),
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) {
                        return 'Jumlah wajib diisi';
                      }
                      if ((int.tryParse(v.trim()) ?? 0) <= 0) {
                        return 'Minimal 1';
                      }
                      return null;
                    },
                  ),
                ),
                Container(
                  height: 47,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: context.adaptiveColor(const Color(0xFFF1F5F9)),
                    borderRadius: const BorderRadius.horizontal(
                        right: Radius.circular(10)),
                    border: Border.all(color: context.adaptiveColor(const Color(0xFFCBD5E1))),
                  ),
                  child: Text(
                    selectedProd.satuan,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: context.adaptiveColor(const Color(0xFF475569)),
                    ),
                  ),
                ),
              ],
            ),
            if (_selectedJenis == JenisPengajuanStok.retur) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Text(
                    'Alasan Retur ',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: context.adaptiveColor(const Color(0xFF1E293B)),
                    ),
                  ),
                  const Text('*',
                      style: TextStyle(
                          color: Colors.red, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _alasanCtrl,
                maxLines: 3,
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  hintText:
                      'Masukkan alasan retur barang (contoh: Kemasan rusak, kadaluarsa, dsb.)...',
                  filled: true,
                  fillColor: context.panelColor,
                  contentPadding: const EdgeInsets.all(12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: context.fieldBorderColor),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: context.fieldBorderColor),
                  ),
                ),
                validator: (v) {
                  if (_selectedJenis == JenisPengajuanStok.retur &&
                      (v == null || v.trim().isEmpty)) {
                    return 'Alasan retur barang wajib diisi';
                  }
                  return null;
                },
              ),
            ],
            if (_editing != null && _selectedJenis == JenisPengajuanStok.tambah)
              TextFormField(
                controller: _alasanCtrl,
                decoration: const InputDecoration(labelText: 'Catatan pengajuan'),
              ),
            if (_editError != null) Text(_editError!, style: TextStyle(color: context.adaptiveColor(kDangerColor))),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1D4ED8),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _isSubmitting
                    ? null
                    : () async {
                        final submit = _submitStockRequest(closeDialogOnSuccess: isInsideDialog);
                        onDialogStateChanged?.call();
                        await submit;
                        onDialogStateChanged?.call();
                      },
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.send_rounded,
                        size: 17, color: Colors.white),
                label: Text(
                  _isSubmitting ? 'Mengirim Pengajuan...' : _editing == null ? 'Kirim Pengajuan' : 'Kirim Koreksi',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildJenisRadioOption(
    JenisPengajuanStok value,
    String label, {
    VoidCallback? onDialogStateChanged,
  }) {
    final bool selected = _selectedJenis == value;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () {
        setState(() => _selectedJenis = value);
        onDialogStateChanged?.call();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_off,
              size: 18,
              color:
                  selected ? context.adaptiveColor(const Color(0xFF1D4ED8)) : context.adaptiveColor(const Color(0xFF94A3B8)),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                color: selected
                    ? context.adaptiveColor(const Color(0xFF0F172A))
                    : context.adaptiveColor(const Color(0xFF475569)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStokSaatIniPreviewCard(ProductItem selectedProd) {
    return Container(
      decoration: BoxDecoration(
        color: context.panelColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.adaptiveColor(const Color(0xFFE2E8F0))),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ProductThumbnailWidget(
                fotoUrl: selectedProd.fotoUrl,
                namaBarang: selectedProd.namaBarang,
                kategori: selectedProd.kategori,
                size: 64,
                borderRadius: 12,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      selectedProd.kategori,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: context.adaptiveColor(const Color(0xFF0F172A)),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      selectedProd.namaBarang,
                      style: TextStyle(
                        fontSize: 13,
                        color: context.adaptiveColor(const Color(0xFF1D4ED8)),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.adaptiveColor(const Color(0xFFF8FAFC)),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.adaptiveColor(const Color(0xFFE2E8F0))),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Stok Saat Ini (di Sales)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: context.adaptiveColor(const Color(0xFF334155)),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${selectedProd.stokSales}',
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    color: context.adaptiveColor(const Color(0xFF1E3A8A)),
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  selectedProd.satuan,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: context.adaptiveColor(const Color(0xFF64748B)),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.adaptiveColor(const Color(0xFFEFF6FF)),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.adaptiveColor(const Color(0xFFDBEAFE))),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.info_rounded,
                        size: 17, color: context.adaptiveColor(const Color(0xFF1D4ED8))),
                    const SizedBox(width: 6),
                    Text(
                      'Info',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: context.adaptiveColor(const Color(0xFF1D4ED8)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Setelah pengajuan disetujui oleh admin/owner, barang akan dikirim sesuai jadwal dan stok akan diperbarui pada sistem.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: context.adaptiveColor(const Color(0xFF1E3A8A)),
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
