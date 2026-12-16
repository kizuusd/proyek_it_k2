import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../constants.dart';
import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';
import '../../services/inventory_service.dart';
import '../../services/transaction_service.dart';
import '../../services/wib_date.dart';
import '../../widgets/report_date_filter.dart';

class FR05PendapatanScreen extends StatefulWidget {
  const FR05PendapatanScreen({Key? key}) : super(key: key);

  @override
  State<FR05PendapatanScreen> createState() => _FR05PendapatanScreenState();
}

class _FR05PendapatanScreenState extends State<FR05PendapatanScreen> {
  List<SalesTransaction> _transactions = [];
  List<ProductItem> _products = [];
  List<UserModel> _salesList = [];
  bool _isLoading = true;

  String _statusFilter = 'Semua'; // Semua, Menunggu, Disetujui, Ditolak
  int? _salesFilterId;
  int? _productFilterId;
  DateTime? _selectedDate;
  DateTimeRange? _selectedPeriod;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final authProvider = context.read<AuthProvider>();
    final user = authProvider.currentUser;
    final isManager = user?.isManager ?? false;
    final isOwner = user?.isSuperAdmin ?? false;

    final txs = await TransactionService.fetchTransactions(
      salesId: isManager ? null : user?.id,
    );
    final prods = isOwner
        ? <ProductItem>[]
        : await InventoryService.fetchProducts(salesId: user?.id, forSale: user?.isSales == true);

    List<UserModel> salesUsers = [];
    if (isManager && !isOwner) {
      final allUsers = await authProvider.getAllUsers();
      salesUsers = allUsers.where((u) => u.isSales && u.id != null).toList();
    }

    if (mounted) {
      setState(() {
        _transactions = txs;
        _products = prods;
        _salesList = salesUsers;
        final selectedSales = _salesFilterId;
        if (selectedSales != null &&
            !(isOwner
                ? txs.any((tx) => tx.salesId == selectedSales)
                : salesUsers.any((sales) => sales.id == selectedSales))) {
          _salesFilterId = null;
        }
        final selectedProduct = _productFilterId;
        if (selectedProduct != null &&
            !(isOwner
                ? txs.any((tx) => tx.items.any((item) => item.productId == selectedProduct))
                : prods.any((product) => product.id == selectedProduct))) {
          _productFilterId = null;
        }
        _isLoading = false;
      });
    }
  }

  Iterable<SalesTransaction> _transactionsForPeriod(DateTimeRange period) {
    return _transactions.where((t) {
      if (_salesFilterId != null && t.salesId != _salesFilterId) {
        return false;
      }
      if (_productFilterId != null &&
          !t.items.any((it) => it.productId == _productFilterId)) {
        return false;
      }
      return ReportDateFilter.includes(t.tanggal, period);
    });
  }

  String _money(int? amount) => amount == null
      ? 'Belum tersedia'
      : '${amount < 0 ? "-" : ""}${TransactionService.formatRp(amount.abs())}';

  String _prices(int? cost, int price, String unit) =>
      'Harga pokok per $unit  ${_money((cost ?? 0) > 0 ? cost : null)}\n'
      'Harga jual per $unit  ${_money(price)}';

  void _showCreateTransactionDialog() {
    final user = context.read<AuthProvider>().currentUser;
    if (user == null) return;

    final activeProducts = _products.where((p) => p.isActive).toList();
    if (activeProducts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tidak ada produk aktif yang tersedia untuk transaksi.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final pelangganCtrl = TextEditingController();
    final catatanCtrl = TextEditingController();
    final tanggalCtrl = TextEditingController(text: TransactionService.todayYmd());
    final qtyCtrl = TextEditingController(text: '1');
    final discountCtrl = TextEditingController();

    ProductItem selectedProd = activeProducts.first;
    final List<Map<String, dynamic>> cart = [];
    bool saving = false;

    int calcTotal() => cart.fold<int>(0, (s, e) => s + (e['subtotal'] as int));

    int? cartIncome() {
      var total = 0;
      for (final line in cart) {
        final cost = line['cost'] as int?;
        if (cost == null || cost <= 0) return null;
        total += (line['subtotal'] as int) - cost * (line['qty'] as int);
      }
      return total;
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          final qty = int.tryParse(qtyCtrl.text) ?? 0;
          final discount = discountCtrl.text.isEmpty ? 0 : int.tryParse(discountCtrl.text);
          final validDiscount = discount != null && discount >= 0 && discount <= qty * selectedProd.harga;
          final margin = ProductItem.profitPerUnit(selectedProd.harga, selectedProd.hargaBeli);
          final income = margin == null || qty <= 0 || !validDiscount ? null : margin * qty - discount;
          return AlertDialog(
          backgroundColor: context.panelColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              Icon(Icons.point_of_sale_rounded, color: context.actionColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Catat Penjualan / Pendapatan',
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: context.inkColor),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 460,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: tanggalCtrl,
                    readOnly: true,
                    decoration: InputDecoration(
                      labelText: 'Tanggal Transaksi',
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
                  const SizedBox(height: 10),
                  TextField(
                    controller: pelangganCtrl,
                    decoration: InputDecoration(
                      labelText: 'Nama Pelanggan / Toko (Opsional)',
                      hintText: 'Contoh: Toko Sinar Makmur',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Tambah Item Produk (Harga Mengikuti Master Harga Berlaku):',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: context.inkColor),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<int>(
                    initialValue: selectedProd.id,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Pilih Produk Aktif',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    items: activeProducts
                        .map(
                          (p) => DropdownMenuItem<int>(
                            value: p.id,
                            child: Text(
                              '${p.namaBarang} (${p.formattedHarga}/${p.satuan})',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() {
                          selectedProd = activeProducts.firstWhere((p) => p.id == val);
                          discountCtrl.clear();
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  Text(_prices(selectedProd.hargaBeli, selectedProd.harga, selectedProd.satuan)),
                  const SizedBox(height: 12),
                  TextField(
                    controller: discountCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setDialogState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Diskon total produk (Rp)',
                      hintText: '0',
                      errorText: validDiscount ? null : 'Diskon melebihi harga jual total',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('Estimasi pendapatan  ${_money(income)}',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: qtyCtrl,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          onChanged: (_) => setDialogState(() {}),
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'Jumlah (${selectedProd.satuan})',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF047857),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: !validDiscount || saving ? null : () {
                          final q = qty;
                          if (q <= 0) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Jumlah harus lebih besar dari 0.'),
                                backgroundColor: Colors.redAccent,
                              ),
                            );
                            return;
                          }
                          setDialogState(() {
                            final existingIdx =
                                cart.indexWhere((c) => c['product_id'] == selectedProd.id);
                            if (existingIdx != -1) {
                              final newQty = (cart[existingIdx]['qty'] as int) + q;
                              cart[existingIdx]['qty'] = newQty;
                              final totalDiscount = (cart[existingIdx]['diskon_item'] as int) + discount;
                              cart[existingIdx]['diskon_item'] = totalDiscount;
                              cart[existingIdx]['subtotal'] = newQty * selectedProd.harga - totalDiscount;
                            } else {
                              cart.add({
                                'product_id': selectedProd.id,
                                'nama': selectedProd.namaBarang,
                                'satuan': selectedProd.satuan,
                                'harga': selectedProd.harga,
                                'cost': selectedProd.hargaBeli,
                                'qty': q,
                                'diskon_item': discount,
                                'subtotal': q * selectedProd.harga - discount,
                              });
                            }
                            qtyCtrl.text = '1';
                            discountCtrl.clear();
                          });
                        },
                        icon: const Icon(Icons.add, size: 17, color: Colors.white),
                        label: const Text('Tambah', style: TextStyle(color: Colors.white)),
                      ),
                    ],
                  ),
                  if (cart.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: context.adaptiveColor(const Color(0xFFF8FAFC)),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: context.adaptiveColor(const Color(0xFFE2E8F0))),
                      ),
                      child: Column(
                        children: [
                          ...cart.asMap().entries.map((entry) {
                            final i = entry.key;
                            final it = entry.value;
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${it['nama']} (${it['qty']} ${it['satuan']} × ${_money(it['harga'])})\n'
                                      'Diskon ${_money(it['diskon_item'])}',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                  Text(
                                    TransactionService.formatRp(it['subtotal'] as int),
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline, size: 17, color: Colors.redAccent),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                    onPressed: () => setDialogState(() => cart.removeAt(i)),
                                  ),
                                ],
                              ),
                            );
                          }),
                          const Divider(),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Flexible(child: Text('Total jual', style: TextStyle(fontWeight: FontWeight.bold))),
                              Text(
                                TransactionService.formatRp(calcTotal()),
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                  color: context.adaptiveColor(const Color(0xFF047857)),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text('Pendapatan keranjang  ${_money(cartIncome())}',
                              style: const TextStyle(fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: catatanCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'Catatan Transaksi (Opsional)',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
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
              onPressed: saving || cart.isEmpty
                  ? null
                  : () async {
                      setDialogState(() => saving = true);
                      try {
                        final nav = Navigator.of(ctx);
                        await TransactionService.createTransaction(
                          salesId: user.id ?? 3,
                          salesName: user.name,
                          isSalesActive: user.isActive && !user.isSuspended,
                          tanggal: tanggalCtrl.text.trim(),
                          namaPelanggan: pelangganCtrl.text.trim(),
                          catatan: catatanCtrl.text.trim(),
                          items: cart
                              .map((c) => {
                                    'product_id': c['product_id'] as int,
                                    'qty': c['qty'] as int,
                                    'diskon_item': c['diskon_item'] as int,
                                  })
                              .toList(),
                        );
                        if (!mounted) return;
                        nav.pop();
                        await _loadData();
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Catatan penjualan berhasil disimpan & menunggu verifikasi.'),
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
                  : const Text('Simpan Penjualan', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
        },
      ),
    );
  }

  Future<void> _approveTransaction(SalesTransaction tx) async {
    final user = context.read<AuthProvider>().currentUser;
    if (user == null || !user.isManager) return;
    try {
      await TransactionService.verifyTransaction(
        transactionId: tx.id,
        actorId: user.id ?? 2,
        actorEmail: user.email,
        actorName: user.name,
        status: StatusVerifikasiTransaksi.disetujui,
      );
      if (!mounted) return;
      await _loadData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Transaksi ${tx.kodeTransaksi} disetujui.'),
          backgroundColor: const Color(0xFF047857),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  void _showRejectOrCancelDialog(SalesTransaction tx, {required bool isCancelApproved}) {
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
          title: Text(
            isCancelApproved ? 'Koreksi / Batalkan Transaksi' : 'Tolak Catatan Penjualan',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${tx.kodeTransaksi} • ${TransactionService.formatRp(tx.total)}',
                  style: TextStyle(fontSize: 12.5, color: context.mutedColor),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: reasonCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: isCancelApproved ? 'Alasan Pembatalan (Audit) *' : 'Alasan Penolakan *',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Alasan wajib diisi' : null,
                ),
              ],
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
                        if (isCancelApproved) {
                          await TransactionService.cancelApprovedTransaction(
                            transactionId: tx.id,
                            actorId: user.id ?? 2,
                            actorEmail: user.email,
                            actorName: user.name,
                            reason: reasonCtrl.text.trim(),
                          );
                        } else {
                          await TransactionService.verifyTransaction(
                            transactionId: tx.id,
                            actorId: user.id ?? 2,
                            actorEmail: user.email,
                            actorName: user.name,
                            status: StatusVerifikasiTransaksi.ditolak,
                            alasanPenolakan: reasonCtrl.text.trim(),
                          );
                        }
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
              child: Text(
                isCancelApproved ? 'Batalkan Transaksi' : 'Tolak Catatan',
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showDetailDialog(SalesTransaction tx) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: context.panelColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          tx.kodeTransaksi,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: context.inkColor),
        ),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Sales: ${tx.salesName}', style: const TextStyle(fontSize: 12.5)),
                Text('Pelanggan: ${tx.namaPelanggan}', style: const TextStyle(fontSize: 12.5)),
                Text('Tanggal: ${tx.tanggal}', style: const TextStyle(fontSize: 12.5)),
                Text('Status Verifikasi: ${tx.statusLabel}',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                if (tx.verifiedByName != null)
                  Text('Pemeriksa: ${tx.verifiedByName}', style: TextStyle(fontSize: 12, color: context.mutedColor)),
                if (tx.alasanPenolakan != null && tx.alasanPenolakan!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Keterangan Penolakan/Pembatalan: ${tx.alasanPenolakan}',
                      style: const TextStyle(fontSize: 12, color: Colors.redAccent),
                    ),
                  ),
                const Divider(height: 18),
                const Text(
                  'Detail Item (Harga Tersimpan Saat Transaksi):',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                ...tx.items.map(
                  (it) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${it.namaBarang} (${it.qty} ${it.satuan})\n'
                            '${_prices(it.hargaBeli, it.hargaSatuan, it.satuan)}\n'
                            'Diskon  ${_money(it.diskon)}\n'
                            'Pendapatan  ${_money(it.pendapatan)}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        Text(
                          TransactionService.formatRp(it.subtotal),
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Total Omzet Penjualan', style: TextStyle(fontWeight: FontWeight.bold)),
                    Text(
                      TransactionService.formatRp(tx.total),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: context.adaptiveColor(const Color(0xFF047857)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tutup')),
        ],
      ),
    );
  }

  Color _statusColor(StatusVerifikasiTransaksi s) {
    switch (s) {
      case StatusVerifikasiTransaksi.disetujui:
        return const Color(0xFF047857);
      case StatusVerifikasiTransaksi.ditolak:
        return const Color(0xFFDC2626);
      case StatusVerifikasiTransaksi.menunggu:
        return const Color(0xFFD97706);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;
    final isManager = user?.isManager ?? false;
    final isOwner = user?.isSuperAdmin ?? false;
    final today = wibToday();
    final selectedDay = isManager ? today : _selectedDate ?? today;
    final dayRange = DateTimeRange(start: selectedDay, end: selectedDay);
    final period = isManager ? _selectedPeriod ?? dayRange : dayRange;
    final periodTransactions = _transactionsForPeriod(period).toList();
    final filtered = periodTransactions.where((t) {
      return _statusFilter == 'Semua' || t.statusLabel == _statusFilter;
    }).toList();
    final salesOptions = isOwner
        ? {for (final tx in _transactions) tx.salesId: tx.salesName}
        : {for (final sales in _salesList) sales.id!: sales.name};
    final productOptions = isOwner
        ? {
            for (final tx in _transactions)
              for (final item in tx.items) item.productId: item.namaBarang,
          }
        : {for (final product in _products) product.id: product.namaBarang};
    final productForOmzet = _productFilterId;

    final profit = approvedProfit(periodTransactions, productId: productForOmzet);
    final grossSales = periodTransactions
        .where((tx) => tx.statusVerifikasi == StatusVerifikasiTransaksi.disetujui)
        .expand((tx) => tx.items)
        .where((item) => productForOmzet == null || item.productId == productForOmzet)
        .fold<int>(0, (sum, item) => sum + item.hargaSatuan * item.qty);
    final approvedOmzet = periodTransactions
        .where((t) => t.statusVerifikasi == StatusVerifikasiTransaksi.disetujui)
        .fold<int>(0, (sum, transaction) {
          if (productForOmzet == null) return sum + transaction.total;
          return sum + transaction.items
              .where((item) => item.productId == productForOmzet)
              .fold<int>(0, (subtotal, item) => subtotal + item.subtotal);
        });
    final pendingCount =
        periodTransactions.where((t) => t.statusVerifikasi == StatusVerifikasiTransaksi.menunggu).length;

    return Scaffold(
      backgroundColor: context.pageColor,
      appBar: AppBar(
        title: Text('Pendapatan Sales', style: TextStyle(color: context.inkColor, fontWeight: FontWeight.bold)),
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
                  // Ringkasan transaksi yang disetujui
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      gradient: kPrimaryGradientColor,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    width: double.infinity,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 16,
                          runSpacing: 8,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Pendapatan Sales', style: TextStyle(color: Colors.white, fontSize: 13)),
                                Text(
                                  profit == null ? 'HPP belum lengkap' : _money(profit),
                                  style: TextStyle(color: Colors.white, fontSize: profit == null ? 16 : 24, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Total Omzet Penjualan (Disetujui)', style: TextStyle(color: Colors.white, fontSize: 13)),
                                Text(
                                  approvedOmzet == 0 ? 'Rp0' : TransactionService.formatRp(approvedOmzet),
                                  style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 18,
                          runSpacing: 4,
                          children: [
                            for (final label in [
                              'Harga jual  ${_money(grossSales)}',
                              'Diskon  ${_money(grossSales - approvedOmzet)}',
                              'Harga pokok  ${_money(profit == null ? null : approvedOmzet - profit)}',
                            ])
                              Text(label, style: const TextStyle(color: Colors.white, fontSize: 12)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Pendapatan = omzet setelah diskon − harga pokok. Menunggu verifikasi: $pendingCount catatan.',
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  if (isManager) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Filter Data', style: TextStyle(fontWeight: FontWeight.bold)),
                        TextButton(
                          onPressed: _selectedPeriod == null && _salesFilterId == null &&
                                  _productFilterId == null && _statusFilter == 'Semua'
                              ? null
                              : () => setState(() {
                                    _selectedPeriod = null;
                                    _salesFilterId = null;
                                    _productFilterId = null;
                                    _statusFilter = 'Semua';
                                  }),
                          child: const Text('Reset Filter'),
                        ),
                      ],
                    ),
                    ReportDateFilter(
                      range: _selectedPeriod,
                      currentDate: today,
                      lastDate: isOwner ? null : DateTime(2030),
                      onChanged: (range) => setState(() => _selectedPeriod = range),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (isManager) ...[
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<int?>(
                            key: ValueKey(('sales', _salesFilterId)),
                            initialValue: salesOptions.containsKey(_salesFilterId) ? _salesFilterId : null,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: 'Sales',
                              filled: true,
                              fillColor: context.panelColor,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            items: [
                              const DropdownMenuItem<int?>(value: null, child: Text('Semua Sales')),
                              ...salesOptions.entries.map(
                                (sales) => DropdownMenuItem<int?>(
                                  value: sales.key,
                                  child: Text(sales.value, overflow: TextOverflow.ellipsis),
                                ),
                              ),
                            ],
                            onChanged: (v) => setState(() => _salesFilterId = v),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<int?>(
                            key: ValueKey(('product', _productFilterId)),
                            initialValue: productOptions.containsKey(_productFilterId) ? _productFilterId : null,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: 'Produk',
                              filled: true,
                              fillColor: context.panelColor,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            items: [
                              const DropdownMenuItem<int?>(value: null, child: Text('Semua Produk')),
                              ...productOptions.entries.map(
                                (product) => DropdownMenuItem<int?>(
                                  value: product.key,
                                  child: Text(product.value, overflow: TextOverflow.ellipsis),
                                ),
                              ),
                            ],
                            onChanged: (v) => setState(() => _productFilterId = v),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],

                  Row(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: ['Semua', 'Menunggu', 'Disetujui', 'Ditolak'].map((st) {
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
                      ),
                      if (!isManager) OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: context.panelColor,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: const Icon(Icons.calendar_today_outlined, size: 15),
                        label: Text(selectedDay.toIso8601String().split('T').first, style: const TextStyle(fontSize: 11.5)),
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: selectedDay,
                            currentDate: today,
                            firstDate: DateTime(2024),
                            lastDate: DateTime(2030),
                          );
                          if (picked != null && mounted) {
                            setState(() => _selectedDate = picked);
                          }
                        },
                      ),
                      if (!isManager && _selectedDate != null)
                        IconButton(
                          tooltip: 'Kembali ke hari ini',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => setState(() => _selectedDate = null),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  Text(
                    'Daftar Catatan Penjualan (${filtered.length})',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: context.inkColor),
                  ),
                  const SizedBox(height: 10),

                  if (filtered.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      decoration: BoxDecoration(
                        color: context.panelColor,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        children: [
                          Icon(Icons.receipt_long_outlined, size: 42, color: context.mutedColor),
                          const SizedBox(height: 8),
                          Text(
                            'Belum ada transaksi pada filter ini.',
                            style: TextStyle(fontSize: 13, color: context.mutedColor),
                          ),
                        ],
                      ),
                    )
                  else
                    ...filtered.map((tx) => _buildTransactionCard(tx, isManager)),
                ],
              ),
            ),
      floatingActionButton: !isManager
          ? FloatingActionButton.extended(
              backgroundColor: kPrimaryColor,
              onPressed: _showCreateTransactionDialog,
              icon: const Icon(Icons.add, color: Colors.white),
              label: const Text('Catat Penjualan', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            )
          : null,
    );
  }

  Widget _buildTransactionCard(SalesTransaction tx, bool isManager) {
    final c = _statusColor(tx.statusVerifikasi);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      elevation: 1.5,
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () => _showDetailDialog(tx),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: context.adaptiveColor(kPrimaryLightColor),
                    child: Icon(Icons.receipt_long, color: context.actionColor, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tx.kodeTransaksi,
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: context.inkColor),
                        ),
                        Text(
                          '${tx.tanggal} • ${tx.namaPelanggan}${isManager ? ' • ${tx.salesName}' : ''}',
                          style: TextStyle(fontSize: 11.5, color: context.mutedColor),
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
                      tx.statusLabel,
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: c),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                tx.items.map((i) => '${i.namaBarang} (${i.qty} ${i.satuan})').join(', '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: context.inkColor),
              ),
              if (tx.alasanPenolakan != null && tx.alasanPenolakan!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Alasan: ${tx.alasanPenolakan}',
                  style: const TextStyle(fontSize: 11.5, color: Colors.redAccent),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    TransactionService.formatRp(tx.total),
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.bold,
                      color: c,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        onPressed: () => _showDetailDialog(tx),
                        child: const Text('Detail', style: TextStyle(fontSize: 12)),
                      ),
                      if (isManager && tx.statusVerifikasi == StatusVerifikasiTransaksi.menunggu) ...[
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF047857),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            minimumSize: Size.zero,
                          ),
                          onPressed: () => _approveTransaction(tx),
                          child: const Text('Setujui', style: TextStyle(fontSize: 11.5, color: Colors.white)),
                        ),
                        const SizedBox(width: 6),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.redAccent,
                            side: const BorderSide(color: Colors.redAccent),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            minimumSize: Size.zero,
                          ),
                          onPressed: () => _showRejectOrCancelDialog(tx, isCancelApproved: false),
                          child: const Text('Tolak', style: TextStyle(fontSize: 11.5)),
                        ),
                      ],
                      if (isManager && tx.statusVerifikasi == StatusVerifikasiTransaksi.disetujui)
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.orange.shade800,
                            side: BorderSide(color: Colors.orange.shade300),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            minimumSize: Size.zero,
                          ),
                          onPressed: () => _showRejectOrCancelDialog(tx, isCancelApproved: true),
                          child: const Text('Koreksi/Batal', style: TextStyle(fontSize: 11.5)),
                        ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
