import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_vector_tiles/flutter_map_vector_tiles.dart' as vt;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shop_app/models/user_model.dart';
import 'package:shop_app/providers/auth_provider.dart';
import 'package:shop_app/screens/tracking_sales/fr02_master_barang_screen.dart';
import 'package:shop_app/screens/tracking_sales/fr03_master_harga_screen.dart';
import 'package:shop_app/screens/tracking_sales/fr04_jadwal_rute_screen.dart';
import 'package:shop_app/screens/tracking_sales/fr05_pendapatan_screen.dart';
import 'package:shop_app/screens/tracking_sales/fr06_monitoring_posisi_screen.dart';
import 'package:shop_app/screens/tracking_sales/fr07_keanggotaan_screen.dart';
import 'package:shop_app/screens/tracking_sales/fr08_absensi_screen.dart';
import 'package:shop_app/screens/tracking_sales/fr11_profil_screen.dart';
import 'package:shop_app/screens/tracking_sales/home_dashboard_screen.dart';
import 'package:shop_app/services/attendance_service.dart';
import 'package:shop_app/services/auth_service.dart';
import 'package:shop_app/services/inventory_service.dart';
import 'package:shop_app/services/monitoring_service.dart';
import 'package:shop_app/services/route_service.dart';
import 'package:shop_app/services/sales_position_service.dart';
import 'package:shop_app/services/transaction_service.dart';
import 'package:shop_app/services/wib_date.dart';

class _TestSalesPositionService extends SalesPositionService {
  const _TestSalesPositionService();

  @override
  Future<List<SalesPosition>> loadPositions() async => [
        SalesPosition(
          id: 1,
          name: 'Dewi',
          salesCode: 'SLS-001',
          latitude: -6.2,
          longitude: 106.8,
          accuracy: 24.6,
          offRoute: true,
          breakStarted: DateTime.now().subtract(const Duration(minutes: 61)),
          source: 'gps',
        ),
        const SalesPosition(id: 2, name: 'Budi', salesCode: 'SLS-002'),
      ];
}

class _TestRealtimeTrackSalesPositionService extends SalesPositionService {
  _TestRealtimeTrackSalesPositionService();

  int _call = 0;

  @override
  Future<List<SalesPosition>> loadPositions() async {
    _call++;
    if (_call == 1) {
      return [
        SalesPosition(
          id: 1,
          name: 'Dewi',
          salesCode: 'SLS-001',
          latitude: -6.2010,
          longitude: 106.8010,
          accuracy: 15,
          recordedAt: DateTime(2026, 12, 11, 8, 15),
          source: 'gps',
          track: [
            SalesTrackPoint(
              latitude: -6.2000,
              longitude: 106.8000,
              recordedAt: DateTime(2026, 12, 11, 8, 0),
              source: 'check_in',
            ),
            SalesTrackPoint(
              latitude: -6.2010,
              longitude: 106.8010,
              accuracy: 15,
              recordedAt: DateTime(2026, 12, 11, 8, 15),
              source: 'gps',
            ),
          ],
        ),
      ];
    }
    return [
      SalesPosition(
        id: 1,
        name: 'Dewi',
        salesCode: 'SLS-001',
        latitude: -6.2025,
        longitude: 106.8025,
        accuracy: 12,
        recordedAt: DateTime(2026, 12, 11, 8, 30),
        source: 'gps',
        track: [
          SalesTrackPoint(
            latitude: -6.2000,
            longitude: 106.8000,
            recordedAt: DateTime(2026, 12, 11, 8, 0),
            source: 'check_in',
          ),
          SalesTrackPoint(
            latitude: -6.2010,
            longitude: 106.8010,
            accuracy: 15,
            recordedAt: DateTime(2026, 12, 11, 8, 15),
            source: 'gps',
          ),
          SalesTrackPoint(
            latitude: -6.2025,
            longitude: 106.8025,
            accuracy: 12,
            recordedAt: DateTime(2026, 12, 11, 8, 30),
            source: 'gps',
          ),
        ],
      ),
    ];
  }
}

void main() {
  test('HPP memakai snapshot, riwayat, lalu estimasi satuan yang sama', () {
    final tx = TransactionService.defaultTransactions().first;
    final products = {for (final p in InventoryService.defaultProducts()) p.id: p};
    products[1]!.hargaBeli = 10000;
    final partial = approvedIncome([tx], products: products);
    expect(partial.omzet, 370000);
    expect(partial.profit, 50000);
    expect(partial.estimated, isTrue);
    expect(partial.missing, {tx.items.last.namaBarang});
    expect(tx.items.first.hargaBeli, isNull);
    products[2]!.hargaBeli = 18000;
    expect(approvedIncome([tx], products: products).profit, 90000);
    products[1]!.satuan = 'Pcs';
    expect(approvedIncome([tx], products: products, productId: 1).profit, isNull);
    final historic = TransactionItemDetail.fromJson({
      ...tx.items.first.toJson(),
      'harga_beli_snapshot': '0.00',
      'harga_beli_riwayat': '12000.00',
    });
    expect(historic.pendapatan, 30000);
    expect(TransactionItemDetail.fromJson(historic.toJson()).hargaPokok, 12000);
    final saved = TransactionItemDetail.fromJson({...historic.toJson(), 'harga_beli_snapshot': 11000});
    expect(saved.unitCost(products), 11000);
  });

  test('Profit per pak mencakup untung, impas, rugi dan modal kosong', () {
    final item = ProductItem.fromJson({
      'harga': 15000,
      'harga_beli': '9000.00',
      'satuan': 'Pack',
    });
    expect(ProductItem.profitPerUnit(item.harga, item.hargaBeli), 6000);
    expect(ProductItem.profitPerUnit(9000, 9000), 0);
    expect(ProductItem.profitPerUnit(8000, 9000), -1000);
    expect(ProductItem.profitPerUnit(15000, null), isNull);
    expect(ProductItem.profitPerUnit(15000, 0), isNull);
  });

  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await InventoryService.clearCache();
    await AttendanceService.clearCache();
    await RouteService.clearCache();
    await TransactionService.clearCache();
  });

  group('Doc 01 — Profil & Ubah Password', () {
    test('Rejects wrong old password and same new password, succeeds on valid input', () async {
      final authService = AuthService();

      expect(
        () => authService.updatePassword(
          email: 'sales@majubersama.com',
          oldPassword: 'wrong_password',
          newPassword: 'newpassword123',
        ),
        throwsA(predicate((e) => e.toString().contains('Password lama yang Anda masukkan salah'))),
      );

      expect(
        () => authService.updatePassword(
          email: 'sales@majubersama.com',
          oldPassword: 'password123',
          newPassword: 'password123',
        ),
        throwsA(predicate((e) => e.toString().contains('tidak boleh sama'))),
      );

      final ok = await authService.updatePassword(
        email: 'sales@majubersama.com',
        oldPassword: 'password123',
        newPassword: 'salesnew789',
      );
      expect(ok, isTrue);

      final loginNew = await authService.loginWithEmail('sales@majubersama.com', 'salesnew789');
      expect(loginNew.user.email, 'sales@majubersama.com');
    });

    testWidgets('FR11ProfilScreen shows Password Lama, Password Baru, Konfirmasi Password Baru',
        (WidgetTester tester) async {
      final provider = AuthProvider();
      await tester.runAsync(() async {
        await provider.login('sales@majubersama.com', 'password123');
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [ChangeNotifierProvider<AuthProvider>.value(value: provider)],
          child: const MaterialApp(home: FR11ProfilScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Password Lama'), findsOneWidget);
      expect(find.text('Password Baru'), findsOneWidget);
      expect(find.text('Konfirmasi Password Baru'), findsOneWidget);
    });
  });

  group('Doc 02 — Data Barang Sales untuk Role Sales', () {
    testWidgets('Sales can see Data Barang Sales menu and active product catalog with detail only',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await InventoryService.saveCachedProducts([
        ProductItem(
          id: 1,
          kodeBarang: 'BRG-001',
          namaBarang: 'Plastik Kresek 1kg',
          kategori: 'Plastik',
          deskripsi: 'Plastik tebal untuk toko',
          harga: 15000,
          stokGudang: 100,
          stokSales: 15,
          isActive: true,
        ),
        ProductItem(
          id: 2,
          kodeBarang: 'BRG-002',
          namaBarang: 'Barang Gudang Saja',
          kategori: 'Sembako',
          harga: 20000,
          stokGudang: 200,
          stokSales: 0,
          isActive: true,
        ),
        ProductItem(
          id: 3,
          kodeBarang: 'BRG-003',
          namaBarang: 'Produk Nonaktif Rahasia',
          kategori: 'Lainnya',
          harga: 30000,
          stokGudang: 50,
          stokSales: 10,
          isActive: false,
        ),
      ]);

      final salesProvider = AuthProvider();
      await tester.runAsync(() async {
        await salesProvider.login('sales@majubersama.com', 'password123');
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [ChangeNotifierProvider<AuthProvider>.value(value: salesProvider)],
          child: const MaterialApp(home: HomeDashboardScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Omzet disetujui'), findsOneWidget);

      // Drawer memuat "Data Barang Sales" untuk role Sales
      await tester.tap(find.byIcon(Icons.menu_rounded));
      await tester.pumpAndSettle();
      final drawerFinder = find.byType(Drawer);
      expect(find.descendant(of: drawerFinder, matching: find.text('Data Barang Sales')), findsOneWidget);

      // Navigasi ke Data Barang Sales
      await tester.tap(find.descendant(of: drawerFinder, matching: find.text('Data Barang Sales')));
      await tester.pumpAndSettle();

      expect(find.byType(FR02MasterBarangScreen), findsOneWidget);
      expect(find.text('Data Barang Sales'), findsOneWidget);
      expect(find.text('Barang yang Dibawa Sales'), findsOneWidget);
      expect(find.text('Stok Dibawa'), findsOneWidget);
      expect(find.text('Stok Gudang'), findsNothing);
      expect(find.text('Plastik Kresek 1kg'), findsOneWidget);
      expect(find.text('15'), findsOneWidget);
      expect(find.text('100'), findsNothing);
      expect(find.text('Barang Gudang Saja'), findsNothing);
      expect(find.text('Produk Nonaktif Rahasia'), findsNothing);
      expect(find.text('Tambah Barang'), findsNothing);
      expect(find.text('Detail'), findsOneWidget);

      // Buka Detail barang
      await tester.tap(find.text('Detail'));
      await tester.pumpAndSettle();
      expect(find.text('Harga Berlaku'), findsOneWidget);
      expect(find.text('Stok Dibawa Sales'), findsOneWidget);
      expect(find.text('15 Pack'), findsOneWidget);
      expect(find.text('Plastik tebal untuk toko'), findsOneWidget);
    });
  });

  group('Doc 03 — Harga Produk & Riwayat Harga', () {
    test('updateProductPrice saves price history and closes previous active price', () async {
      await InventoryService.updateProductPrice(
        1,
        17500,
        updatedBy: 2,
        updatedByName: 'Agung Prasetyo Wibowo',
        keterangan: 'Penyesuaian harga Q4',
      );

      final history = await InventoryService.fetchPriceHistory(1);
      expect(history.length, greaterThanOrEqualTo(2));
      expect(history.first.hargaJual, 17500);
      expect(history.first.keterangan, 'Penyesuaian harga Q4');
      expect(history.first.isCurrentlyActive, isTrue);
      expect(history[1].isCurrentlyActive, isFalse);
    });

    testWidgets('FR03 hides inactive products from Sales and displays Riwayat Harga',
        (WidgetTester tester) async {
      await InventoryService.saveCachedProducts([
        ProductItem(
          id: 1,
          kodeBarang: 'BRG-001',
          namaBarang: 'Produk Aktif',
          harga: 15000,
          stokGudang: 10,
          isActive: true,
        ),
        ProductItem(
          id: 2,
          kodeBarang: 'BRG-002',
          namaBarang: 'Produk Nonaktif',
          harga: 25000,
          stokGudang: 10,
          isActive: false,
        ),
      ]);

      final salesProvider = AuthProvider();
      await tester.runAsync(() async {
        await salesProvider.login('sales@majubersama.com', 'password123');
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [ChangeNotifierProvider<AuthProvider>.value(value: salesProvider)],
          child: const MaterialApp(home: FR03MasterHargaScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Produk Aktif'), findsWidgets);
      expect(find.text('Produk Nonaktif'), findsNothing);
      expect(find.byIcon(Icons.history_rounded), findsOneWidget);
    });
  });

  group('Doc 04 — Keanggotaan Sales', () {
    test('Admin can suspend Sales and record status history; Sales cannot change status', () async {
      final authService = AuthService();
      final admin = (await authService.loginWithEmail('admin@majubersama.com', 'password123')).user;
      final sales = (await authService.loginWithEmail('ahmad.sales@majubersama.com', 'password123')).user;

      expect(
        () => authService.updateMembershipStatus(
          targetUserId: 3,
          actor: sales,
          membershipStatus: 'nonaktif',
          reason: 'Coba ubah sendiri',
        ),
        throwsA(predicate((e) => e.toString().contains('Akses ditolak'))),
      );

      final updated = await authService.updateMembershipStatus(
        targetUserId: sales.id!,
        actor: admin,
        membershipStatus: 'ditangguhkan',
        reason: 'Evaluasi bulanan',
      );
      expect(updated.membershipStatus, 'ditangguhkan');
      expect(updated.isActive, isFalse);

      final logs = await authService.getMembershipStatusHistory(sales.id!);
      expect(logs.isNotEmpty, isTrue);
      expect(logs.first.newStatus, 'ditangguhkan');
      expect(logs.first.reason, 'Evaluasi bulanan');
    });

    test('FR07 email edits survive reload and keep the same login account', () async {
      final service = AuthService();
      final users = await service.getAllUsers();
      final admin = users.firstWhere((user) => user.isAdmin);
      final sales = users.firstWhere((user) => user.isSales);

      await expectLater(
        service.updateMemberProfile(
          targetUserId: sales.id!,
          actor: sales,
          email: 'new@example.com',
        ),
        throwsException,
      );
      await expectLater(
        service.updateMemberProfile(
          targetUserId: sales.id!,
          actor: admin,
          email: admin.email.toUpperCase(),
        ),
        throwsException,
      );
      await service.updateMemberProfile(
        targetUserId: sales.id!,
        actor: admin,
        email: ' New@Example.com ',
      );

      final reloaded = AuthService();
      await expectLater(
        reloaded.loginWithEmail(sales.email, 'password123'),
        throwsException,
      );
      final login = await reloaded.loginWithEmail('new@example.com', 'password123');
      expect(login.user.id, sales.id);
      expect(login.user.email, 'new@example.com');
    });

    test('FR07 only managers can delete Sales and deleted accounts stay removed', () async {
      final service = AuthService();
      final users = await service.getAllUsers();
      final owner = users.firstWhere((user) => user.isSuperAdmin);
      final admin = users.firstWhere((user) => user.isAdmin);
      final sales = users.where((user) => user.isSales).toList();

      await expectLater(
        service.deleteSalesMember(targetUserId: sales.first.id!, actor: sales.last),
        throwsException,
      );
      await expectLater(
        service.deleteSalesMember(targetUserId: owner.id!, actor: admin),
        throwsException,
      );
      await service.deleteSalesMember(targetUserId: sales.first.id!, actor: admin);
      await service.deleteSalesMember(targetUserId: sales.last.id!, actor: owner);

      final reloaded = AuthService();
      final remainingIds = (await reloaded.getAllUsers()).map((user) => user.id);
      expect(remainingIds, isNot(contains(sales.first.id)));
      expect(remainingIds, isNot(contains(sales.last.id)));
      await expectLater(
        reloaded.loginWithEmail(sales.first.email, 'password123'),
        throwsException,
      );
    });

    testWidgets('FR07 shows the saved email in the open detail dialog and list', (tester) async {
      tester.view.physicalSize = const Size(1280, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final provider = AuthProvider();
      await tester.runAsync(() => provider.login('admin@majubersama.com', 'password123'));
      await tester.runAsync(() => tester.pumpWidget(
            ChangeNotifierProvider<AuthProvider>.value(
              value: provider,
              child: const MaterialApp(home: FR07KeanggotaanScreen()),
            ),
          ));
      await tester.pumpAndSettle();

      const oldEmail = 'sales@majubersama.com';
      const newEmail = 'updated-sales@example.com';
      await tester.runAsync(() => tester.tap(find.text(oldEmail)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ubah Email'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), newEmail);
      await tester.runAsync(() => tester.tap(find.text('Simpan')));
      await tester.pumpAndSettle();

      expect(find.text('Riwayat Perubahan Status'), findsOneWidget);
      expect(find.descendant(of: find.byType(AlertDialog), matching: find.text(newEmail)), findsOneWidget);
      await tester.tap(find.text('Tutup'));
      await tester.pumpAndSettle();
      expect(find.text(newEmail), findsOneWidget);
      expect(find.text(oldEmail), findsNothing);
    });

    for (final role in ['admin', 'owner']) {
      testWidgets('FR07 $role can delete Sales from the fixed card action', (tester) async {
        tester.view.physicalSize = const Size(1280, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final provider = AuthProvider();
        await tester.runAsync(() async {
          expect(await provider.login('$role@majubersama.com', 'password123'), isTrue);
          await tester.pumpWidget(
            ChangeNotifierProvider<AuthProvider>.value(
              value: provider,
              child: const MaterialApp(home: FR07KeanggotaanScreen()),
            ),
          );
        });
        await tester.pumpAndSettle();

        const salesEmail = 'sales@majubersama.com';
        final card = find.ancestor(of: find.text(salesEmail), matching: find.byType(Card));
        final delete = find.descendant(
          of: card,
          matching: find.byTooltip('Hapus Anggota Sales'),
        );
        await tester.tap(delete);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Batal'));
        await tester.pumpAndSettle();
        expect(find.text(salesEmail), findsOneWidget);

        await tester.tap(delete);
        await tester.pumpAndSettle();
        await tester.runAsync(() => tester.tap(find.text('Hapus')));
        await tester.pumpAndSettle();
        expect(find.text(salesEmail), findsNothing);
        expect(find.text('Anggota Sales berhasil dihapus.'), findsOneWidget);
      });
    }

    testWidgets('FR07 shows personal membership card for Sales', (WidgetTester tester) async {
      final salesProvider = AuthProvider();
      await tester.runAsync(() async {
        await salesProvider.login('sales@majubersama.com', 'password123');
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [ChangeNotifierProvider<AuthProvider>.value(value: salesProvider)],
          child: const MaterialApp(home: FR07KeanggotaanScreen()),
        ),
      );
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();

      expect(find.text('Keanggotaan Saya'), findsOneWidget);
      expect(find.text('Edit Informasi Pribadi'), findsOneWidget);
      expect(find.byTooltip('Hapus Anggota Sales'), findsNothing);
    });
  });

  group('Doc 05 — Absensi Sales', () {
    test('Check-in prevents duplicates, check-out calculates duration, Admin can correct with audit trail',
        () async {
      final evidence = AttendanceEvidence(
        photo: Uint8List.fromList([1, 2, 3]),
        latitude: -7.25,
        longitude: 112.75,
      );
      expect(evidence.toJson(), {
        'photo': 'AQID',
        'latitude': -7.25,
        'longitude': 112.75,
      });
      final rec = await AttendanceService.checkIn(
        salesId: 3,
        salesName: 'Muhammad Ulil Abshor',
        salesEmail: 'sales@majubersama.com',
        catatan: 'Masuk pagi',
        evidence: evidence,
      );
      expect(rec.checkinTime, isNotNull);
      expect(rec.hasCheckinEvidence, isTrue);

      expect(
        () => AttendanceService.checkIn(
          salesId: 3,
          salesName: 'Muhammad Ulil Abshor',
          salesEmail: 'sales@majubersama.com',
        ),
        throwsA(predicate((e) => e.toString().contains('sudah melakukan check-in'))),
      );

      final outRec = await AttendanceService.checkOut(
        salesId: 3,
        salesEmail: 'sales@majubersama.com',
        evidence: evidence,
      );
      expect(outRec.checkoutTime, isNotNull);
      expect(outRec.durasiKerja, isNotNull);
      expect(outRec.hasCheckoutEvidence, isTrue);

      final corrected = await AttendanceService.correctAttendance(
        attendanceId: outRec.id,
        actorId: 2,
        actorEmail: 'admin@majubersama.com',
        actorName: 'Agung Prasetyo Wibowo',
        status: 'hadir',
        checkinTime: '08:00',
        checkoutTime: '17:00',
        reason: 'Koreksi jam kerja sesuai surat tugas',
      );
      expect(corrected.status, 'hadir');
      expect(corrected.hasCheckinEvidence, isTrue);
      expect(corrected.hasCheckoutEvidence, isTrue);
      expect(corrected.durasiKerja, 540);

      final corrLogs = await AttendanceService.fetchCorrections(outRec.id);
      expect(corrLogs.length, 1);
      expect(corrLogs.first.reason, 'Koreksi jam kerja sesuai surat tugas');
    });

    testWidgets('FR08 Owner can filter attendance and reset the results', (tester) async {
      final provider = AuthProvider();
      await tester.runAsync(() async {
        expect(await provider.login('owner@majubersama.com', 'password123'), isTrue);
        await tester.pumpWidget(
          ChangeNotifierProvider<AuthProvider>.value(
            value: provider,
            child: const MaterialApp(home: FR08AbsensiScreen()),
          ),
        );
      });
      await tester.pumpAndSettle();

      expect(find.text('Daftar Kehadiran Sales (0)'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, '7 Hari Terakhir'));
      await tester.pumpAndSettle();
      expect(find.text('Daftar Kehadiran Sales (2)'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Terlambat'));
      await tester.pumpAndSettle();
      expect(find.text('Daftar Kehadiran Sales (1)'), findsOneWidget);
      expect(find.text('Ahmad Hidayat'), findsOneWidget);
      expect(find.text('Muhammad Ulil Abshor'), findsNothing);

      await tester.tap(find.text('Reset Filter'));
      await tester.pumpAndSettle();
      expect(find.text('Daftar Kehadiran Sales (0)'), findsOneWidget);

      await tester.tap(find.text('Pilih Rentang Tanggal'));
      await tester.pumpAndSettle();
      expect(find.byType(DateRangePickerDialog), findsOneWidget);
    });

    testWidgets('FR08 Owner can edit and save attendance hours', (tester) async {
      final provider = AuthProvider();
      await tester.runAsync(() => provider.login('owner@majubersama.com', 'password123'));
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: const MaterialApp(home: FR08AbsensiScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final methods = <String>[];
      await http.runWithClient(() async {
        await tester.tap(find.byTooltip('Pengaturan Jam Absensi'));
        await tester.pumpAndSettle();
        expect(find.text('08:30 WIB'), findsOneWidget);
        expect(find.text('17:00 WIB'), findsOneWidget);
        await tester.tap(find.text('Hapus batas check-out'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Simpan'));
        await tester.pumpAndSettle();
        expect(find.text('Jam absensi berhasil disimpan.'), findsOneWidget);
      }, () => MockClient((request) async {
        expect(request.url.path, '/api/attendances/hours');
        expect(request.headers['authorization'], startsWith('Bearer '));
        methods.add(request.method);
        if (request.method == 'GET') {
          return http.Response('{"checkin_deadline":"08:30","checkout_earliest":"17:00"}', 200);
        }
        expect(request.body, '{"checkin_deadline":"08:30","checkout_earliest":null}');
        return http.Response(request.body, 200);
      }));
      expect(methods, ['GET', 'PUT']);
    });

    testWidgets('Admin only sees dated attendance and income for today by default', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1024, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final provider = AuthProvider()..useMock = true;
      await tester.runAsync(() async {
        expect(await provider.login('admin@majubersama.com', 'password123'), isTrue);
      });

      Future<void> open(Widget screen) async {
        await tester.runAsync(() async {
          await tester.pumpWidget(
            ChangeNotifierProvider<AuthProvider>.value(
              value: provider,
              child: MaterialApp(home: screen),
            ),
          );
        });
        await tester.pumpAndSettle();
      }

      await open(const FR08AbsensiScreen());
      expect(find.text('Daftar Kehadiran Sales (0)'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, '7 Hari Terakhir'));
      await tester.pumpAndSettle();
      expect(find.text('Daftar Kehadiran Sales (2)'), findsOneWidget);
      await tester.tap(find.text('Reset Filter'));
      await tester.pumpAndSettle();
      expect(find.text('Daftar Kehadiran Sales (0)'), findsOneWidget);

      await open(const FR05PendapatanScreen());
      expect(find.text('Daftar Catatan Penjualan (1)'), findsOneWidget);
      expect(find.textContaining('Toko Sinar Makmur'), findsNothing);
      await tester.tap(find.widgetWithText(ChoiceChip, '7 Hari Terakhir'));
      await tester.pumpAndSettle();
      expect(find.text('Daftar Catatan Penjualan (3)'), findsOneWidget);
      await tester.tap(find.text('Reset Filter'));
      await tester.pumpAndSettle();
      expect(find.text('Daftar Catatan Penjualan (1)'), findsOneWidget);
    });

    testWidgets('FR05 Owner defaults to today and totals the selected product', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1024, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final provider = AuthProvider();
      await tester.runAsync(() async {
        expect(await provider.login('owner@majubersama.com', 'password123'), isTrue);
        await tester.pumpWidget(
          ChangeNotifierProvider<AuthProvider>.value(
            value: provider,
            child: const MaterialApp(home: FR05PendapatanScreen()),
          ),
        );
      });
      await tester.pumpAndSettle();

      expect(find.text('Daftar Catatan Penjualan (1)'), findsOneWidget);
      expect(find.textContaining('Warung Berkah Jaya'), findsOneWidget);
      expect(find.textContaining('Toko Sinar Makmur'), findsNothing);

      await tester.tap(find.widgetWithText(ChoiceChip, '7 Hari Terakhir'));
      await tester.pumpAndSettle();
      expect(find.text('Daftar Catatan Penjualan (3)'), findsOneWidget);
      await tester.tap(find.text('Semua Produk'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Plastik Kresek 1kg').last);
      await tester.pumpAndSettle();
      expect(find.text('Daftar Catatan Penjualan (1)'), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const ValueKey('approved-omzet'))).data,
          TransactionService.formatRp(150000));

      await tester.tap(find.text('Reset Filter'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Warung Berkah Jaya'), findsOneWidget);
      expect(find.text('Semua Produk'), findsOneWidget);
    });

    testWidgets('FR08 renders Check-In and Check-Out buttons for Sales', (WidgetTester tester) async {
      final salesProvider = AuthProvider();
      await tester.runAsync(() async {
        await salesProvider.login('sales@majubersama.com', 'password123');
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [ChangeNotifierProvider<AuthProvider>.value(value: salesProvider)],
          child: const MaterialApp(home: FR08AbsensiScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Status Absensi Hari Ini'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Check-In'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Check-Out'), findsOneWidget);
      expect(find.text('Tambah Foto Absensi'), findsOneWidget);
      expect(tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Check-In'),
      ).onPressed, isNull);
    });

    testWidgets('FR08 displays the saved check-in point on a map', (tester) async {
      tester.view.physicalSize = const Size(412, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final provider = AuthProvider();
      final record = await tester.runAsync(() async {
        await provider.login('sales@majubersama.com', 'password123');
        final sales = provider.currentUser!;
        return AttendanceService.checkIn(
          salesId: sales.id!,
          salesName: sales.name,
          salesEmail: sales.email,
          evidence: AttendanceEvidence(
            photo: Uint8List.fromList([1, 2, 3]),
            latitude: -7.25,
            longitude: 112.75,
          ),
        );
      });

      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: provider,
          child: const MaterialApp(home: FR08AbsensiScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await http.runWithClient(() async {
        final button = find.text('Bukti Check-In');
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
      }, () => MockClient((request) async {
        expect(request.url.path, '/api/attendances/${record!.id}/evidence/checkin');
        return http.Response(
          '{"photo":"iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aPhoAAAAASUVORK5CYII=",'
          '"latitude":-7.25,"longitude":112.75}',
          200,
        );
      }));

      expect(find.text('Lokasi Check-In'), findsOneWidget);
      final point = tester.widget<MarkerLayer>(find.byType(MarkerLayer)).markers.single.point;
      expect(point.latitude, -7.25);
      expect(point.longitude, 112.75);
      final photo = find.descendant(of: find.byType(AlertDialog), matching: find.byType(Image));
      expect(tester.getSize(photo).width, lessThanOrEqualTo(144));
      expect(tester.getSize(photo).height, lessThanOrEqualTo(108));
      expect(tester.getTopLeft(photo).dy, greaterThan(tester.getBottomLeft(find.byType(FlutterMap)).dy));
      expect(find.text('Buka di Google Maps'), findsOneWidget);
      await tester.tap(find.byTooltip('Detail lokasi absensi'));
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byType(AlertDialog).last,
          matching: find.bySemanticsLabel('Foto Check-In')), findsOneWidget);
      expect(find.text('Belum ada Check-Out.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('Doc 06 — Penjadwalan Rute Sales', () {
    for (final role in ['admin', 'owner']) {
      testWidgets('FR04 $role filters and reloads today and history', (tester) async {
        final provider = AuthProvider();
        final today = wibToday();
        final yesterday = DateTime(today.year, today.month, today.day - 1);
        final routes = RouteService.defaultRoutes();
        routes.first.tanggal = yesterday.toIso8601String().split('T').first;
        await tester.runAsync(() async {
          expect(await provider.login('$role@majubersama.com', 'password123'), isTrue);
          await RouteService.saveCached([routes.first]);
      });

      final screen = ChangeNotifierProvider<AuthProvider>.value(
        value: provider,
        child: const MaterialApp(home: FR04PenjadwalanRuteScreen()),
      );
      await tester.pumpWidget(screen);
      await tester.pumpAndSettle();
      expect(find.text('Semua Sales'), findsOneWidget);
      expect(find.text('Belum ada jadwal rute hari ini.'), findsOneWidget);
      await tester.tap(find.text('Hari Ini'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Switch to input'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), '${yesterday.month}/${yesterday.day}/${yesterday.year}');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Toko Sinar Makmur'), findsOneWidget);
      await tester.tap(find.byTooltip('Kembali ke hari ini'));
      await tester.pumpAndSettle();
      expect(find.text('Toko Sinar Makmur'), findsNothing);

      await tester.runAsync(() => RouteService.saveCached(routes));
      await tester.tap(find.byTooltip('Muat Ulang'));
      await tester.pumpAndSettle();
      expect(find.text('Warung Berkah Jaya'), findsOneWidget);
      expect(find.text('Toko Sinar Makmur'), findsNothing);
      await tester.tap(find.text('Semua Sales'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ahmad Hidayat').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Belum Dikunjungi'));
      await tester.pumpAndSettle();
      expect(find.text('Minimarket Sumber Rejeki'), findsOneWidget);
      expect(find.text('Warung Berkah Jaya'), findsNothing);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Selesai'));
      await tester.pumpAndSettle();
      expect(find.text('Belum ada jadwal kunjungan pada filter ini.'), findsOneWidget);

      await tester.tap(find.text('Ahmad Hidayat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Semua Sales').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Semua Tanggal'));
      await tester.pumpAndSettle();
      expect(find.text('Semua Tanggal'), findsOneWidget);
      expect(find.text('Toko Sinar Makmur'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() => RouteService.saveCached([routes.first]));
      await tester.pumpWidget(screen);
      await tester.pumpAndSettle();
      expect(find.text('Hari Ini'), findsOneWidget);
      expect(find.text('Belum ada jadwal rute hari ini.'), findsOneWidget);
      });
    }

    test('Detects schedule conflict and validates end time after start time', () async {
      final today = RouteService.todayYmd();
      expect(
        () => RouteService.createRoute(
          actorId: 2,
          actorEmail: 'admin@majubersama.com',
          salesId: 3,
          salesName: 'Muhammad Ulil Abshor',
          isSalesActive: true,
          tanggal: today,
          waktuMulai: '11:00',
          waktuSelesai: '10:00',
          namaTujuan: 'Toko Invalid',
          alamatTujuan: 'Jl. Test',
          urutan: 3,
        ),
        throwsA(predicate((e) => e.toString().contains('lebih akhir'))),
      );

      // Default route for sales 3 is 08:30-09:30 -> 09:00-10:00 should conflict
      expect(
        () => RouteService.createRoute(
          actorId: 2,
          actorEmail: 'admin@majubersama.com',
          salesId: 3,
          salesName: 'Muhammad Ulil Abshor',
          isSalesActive: true,
          tanggal: today,
          waktuMulai: '09:00',
          waktuSelesai: '10:00',
          namaTujuan: 'Toko Bentrok',
          alamatTujuan: 'Jl. Test',
          urutan: 3,
        ),
        throwsA(predicate((e) => e.toString().contains('bentrok'))),
      );

      final created = await RouteService.createRoute(
        actorId: 2,
        actorEmail: 'admin@majubersama.com',
        salesId: 3,
        salesName: 'Muhammad Ulil Abshor',
        isSalesActive: true,
        tanggal: today,
        waktuMulai: '13:00',
        waktuSelesai: '14:00',
        namaTujuan: 'Toko Lancar',
        alamatTujuan: 'Jl. Pahlawan 9',
        urutan: 3,
      );
      expect(created.namaTujuan, 'Toko Lancar');
    });

    testWidgets('FR04 renders Sales visit update UI', (WidgetTester tester) async {
      final salesProvider = AuthProvider();
      await tester.runAsync(() async {
        await salesProvider.login('sales@majubersama.com', 'password123');
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [ChangeNotifierProvider<AuthProvider>.value(value: salesProvider)],
          child: const MaterialApp(home: FR04PenjadwalanRuteScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Penjadwalan Rute'), findsOneWidget);
      expect(find.text('Update Status Kunjungan'), findsWidgets);
      final updateButton = find.text('Update Status Kunjungan').first;
      await tester.ensureVisible(updateButton);
      await tester.tap(updateButton);
      await tester.pumpAndSettle();
      expect(find.text('Ambil foto dan lokasi'), findsOneWidget);
    });
  });

  group('Doc 07 — Pencatatan Pendapatan Sales', () {
    test('WIB changes calendar date at 17:00 UTC', () {
      expect(wibToday(DateTime.utc(2026, 12, 10, 16, 59)), DateTime(2026, 12, 10));
      expect(wibToday(DateTime.utc(2026, 12, 10, 17)), DateTime(2026, 12, 11));
    });

    for (final role in ['admin', 'owner']) {
      testWidgets('FR05 $role combines filters and reloads the selected period', (tester) async {
        await tester.binding.setSurfaceSize(const Size(1024, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final provider = AuthProvider()..useMock = true;
        await tester.runAsync(() async {
          expect(await provider.login('$role@majubersama.com', 'password123'), isTrue);
          await tester.pumpWidget(
            ChangeNotifierProvider<AuthProvider>.value(
              value: provider,
              child: const MaterialApp(home: FR05PendapatanScreen()),
            ),
          );
        });
        await tester.pumpAndSettle();
        expect(find.text('Rp0'), findsOneWidget);
        expect(find.textContaining('Menunggu verifikasi: 1 catatan.'), findsOneWidget);
        expect(find.text('Daftar Catatan Penjualan (1)'), findsOneWidget);

        await tester.tap(find.widgetWithText(ChoiceChip, '7 Hari Terakhir'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Semua Sales'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Muhammad Ulil Abshor').last);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ChoiceChip, 'Menunggu'));
        await tester.pumpAndSettle();
        expect(find.text('Daftar Catatan Penjualan (1)'), findsOneWidget);
        expect(tester.widget<Text>(find.byKey(const ValueKey('approved-omzet'))).data,
            TransactionService.formatRp(370000));
        expect(find.textContaining('Menunggu verifikasi: 1 catatan.'), findsOneWidget);
        expect(find.textContaining('Toko Sinar Makmur'), findsNothing);

        await tester.runAsync(() async {
          await TransactionService.saveCached([]);
          await tester.tap(find.byTooltip('Muat Ulang'));
        });
        await tester.pumpAndSettle();
        expect(find.text('Rp0'), findsOneWidget);
        expect(find.textContaining('Menunggu verifikasi: 0 catatan.'), findsOneWidget);
        expect(find.text('Belum ada transaksi pada filter ini.'), findsOneWidget);
        expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '7 Hari Terakhir')).selected, isTrue);
      });
    }

    test('Preserves historical price snapshot and blocks direct edit on approved transaction', () async {
      await InventoryService.saveCachedProducts([
        ProductItem(
          id: 1,
          kodeBarang: 'BRG-001',
          namaBarang: 'Plastik Kresek 1kg',
          harga: 15000,
          stokGudang: 100,
          isActive: true,
        ),
      ]);

      await InventoryService.updateProductPrice(1, 15000, hargaBeli: 9000);
      final tx = await TransactionService.createTransaction(
        salesId: 3,
        salesName: 'Muhammad Ulil Abshor',
        isSalesActive: true,
        tanggal: TransactionService.todayYmd(),
        namaPelanggan: 'Toko Maju',
        catatan: 'Order perdana',
        items: [
          {'product_id': 1, 'qty': 4, 'diskon_item': 3000},
        ],
      );
      expect(tx.total, 57000);
      expect(tx.items.single.diskon, 3000);
      expect(tx.items.single.pendapatan, 21000);
      expect(tx.items.first.hargaSatuan, 15000);

      // Harga dan diskon transaksi tetap mengikuti nilai saat dicatat.
      expect(approvedProfit([tx]), 0);
      await InventoryService.updateProductPrice(1, 20000, hargaBeli: 12000);
      final allTxs = await TransactionService.loadCached();
      final savedTx = allTxs.firstWhere((t) => t.id == tx.id);
      expect(savedTx.total, 57000);
      expect(savedTx.items.first.hargaSatuan, 15000);

      // Approve and verify direct re-verification is blocked
      final approved = await TransactionService.verifyTransaction(
        transactionId: tx.id,
        actorId: 2,
        actorEmail: 'admin@majubersama.com',
        actorName: 'Agung Prasetyo Wibowo',
        status: StatusVerifikasiTransaksi.disetujui,
      );
      expect(approved.statusVerifikasi, StatusVerifikasiTransaksi.disetujui);
      expect(approvedProfit([approved]), 21000);
      expect(approvedProfit([approved], productId: 1), 21000);
      expect(approvedProfit([approved], productId: 2), 0);
      expect(approvedProfit([SalesTransaction.fromJson(approved.toJson())]), 21000);

      expect(
        () => TransactionService.verifyTransaction(
          transactionId: tx.id,
          actorId: 2,
          actorEmail: 'admin@majubersama.com',
          actorName: 'Agung Prasetyo Wibowo',
          status: StatusVerifikasiTransaksi.ditolak,
          alasanPenolakan: 'Ubah langsung',
        ),
        throwsA(predicate((e) => e.toString().contains('tidak dapat diedit langsung'))),
      );
    });

    testWidgets('FR05 menghitung diskon per produk dan menolak diskon berlebih', (tester) async {
      final provider = AuthProvider();
      await tester.runAsync(() => provider.login('sales@majubersama.com', 'password123'));
      await InventoryService.updateProductPrice(1, 15000, hargaBeli: 9000);
      await tester.pumpWidget(ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(home: FR05PendapatanScreen()),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Catat Penjualan'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Harga pokok per Pack'), findsOneWidget);
      final discount = find.widgetWithText(TextField, 'Diskon total produk (Rp)');
      await tester.enterText(discount, '16000');
      await tester.pumpAndSettle();
      expect(find.text('Diskon melebihi harga jual total'), findsOneWidget);
      await tester.enterText(discount, '1000');
      await tester.pumpAndSettle();
      expect(find.text('Estimasi pendapatan  Rp 5.000'), findsOneWidget);
    });

    testWidgets('FR05 renders Sales income screen with Catat Penjualan button',
        (WidgetTester tester) async {
      final salesProvider = AuthProvider();
      await tester.runAsync(() async {
        await salesProvider.login('sales@majubersama.com', 'password123');
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [ChangeNotifierProvider<AuthProvider>.value(value: salesProvider)],
          child: const MaterialApp(home: FR05PendapatanScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Omzet disetujui'), findsOneWidget);
      expect(find.text('Catat Penjualan'), findsOneWidget);
      expect(find.textContaining('Warung Berkah Jaya'), findsOneWidget);
      expect(find.textContaining('Toko Sinar Makmur'), findsNothing);

      final today = wibToday();
      final yesterday = DateTime(today.year, today.month, today.day - 1);
      await tester.tap(find.text(today.toIso8601String().split('T').first));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Switch to input'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), '${yesterday.month}/${yesterday.day}/${yesterday.year}');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Toko Sinar Makmur'), findsOneWidget);
      expect(find.textContaining('Warung Berkah Jaya'), findsNothing);
      expect(find.textContaining('Menunggu verifikasi: 0 catatan.'), findsOneWidget);
    });
  });

  group('Doc 08 — Monitoring Sales', () {
    test('Summary computes approved omzet only from approved transactions', () async {
      const admin = UserModel(
        id: 2,
        name: 'Agung Prasetyo Wibowo',
        email: 'admin@majubersama.com',
        role: 'administrator',
      );
      final summary = await MonitoringService.loadSummary(currentUser: admin);
      // Default transactions: id 1 disetujui (370000), id 2 menunggu (185000), id 3 ditolak (220000)
      expect(summary.approvedOmzet, 370000);
      expect(summary.approvedTxCount, 1);
      expect(summary.pendingTxCount, 1);
      expect(summary.rejectedTxCount, 1);
    });

    test('SalesPosition reads GPS accuracy and track points when available', () {
      final json = <String, dynamic>{'id': 1, 'name': 'Dewi'};
      expect(SalesPosition.fromJson(json).accuracy, isNull);
      expect(SalesPosition.fromJson({...json, 'accuracy': 0}).accuracy, isNull);
      expect(SalesPosition.fromJson({...json, 'accuracy': 24.6}).accuracy, 24.6);

      final withTrack = SalesPosition.fromJson({
        ...json,
        'track': [
          {
            'latitude': -6.200,
            'longitude': 106.800,
            'source': 'check_in',
            'recorded_at': '2026-12-11T08:00:00.000Z',
          },
          {
            'latitude': -6.205,
            'longitude': 106.805,
            'accuracy': 12.0,
            'source': 'gps',
            'recorded_at': '2026-12-11T08:15:00.000Z',
          },
        ],
      });
      expect(withTrack.track.length, 2);
      expect(withTrack.track.first.source, 'check_in');
      expect(withTrack.track.last.accuracy, 12.0);
    });

    testWidgets('FR06 shows sales positions and estimated GPS accuracy',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final ownerProvider = AuthProvider();
      await tester.runAsync(() async {
        await ownerProvider.login('owner@majubersama.com', 'password123');
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [ChangeNotifierProvider<AuthProvider>.value(value: ownerProvider)],
          child: const MaterialApp(
            home: FR06MonitoringPosisiScreen(
              positionService: _TestSalesPositionService(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Monitoring Posisi Sales'), findsOneWidget);
      expect(find.textContaining('Keluar jalur'), findsOneWidget);
      expect(find.textContaining('Istirahat melebihi batas'), findsOneWidget);
      await tester.tap(find.byTooltip('Interval pembaruan lokasi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2 menit'));
      await tester.pumpAndSettle();
      expect((await SharedPreferences.getInstance()).getInt('position_interval_${ownerProvider.currentUser?.id}'), 120);
      final vectorLayer = tester.widget<vt.VectorTileLayer>(
        find.byType(vt.VectorTileLayer),
      );
      expect(
        vectorLayer.theme.layers.map((layer) => layer.id),
        containsAll(['ocean', 'land-use', 'local-roads', 'main-roads', 'street-names']),
      );
      expect(find.text('1 dari 2 sales memiliki posisi'), findsOneWidget);
      expect(find.byTooltip('Dewi'), findsOneWidget);
      expect(find.byTooltip('Budi'), findsNothing);
      expect(find.text('SLS-002 · Belum ada lokasi'), findsOneWidget);
      expect(find.textContaining('Perkiraan akurasi ±25 m'), findsOneWidget);
      final circle = tester.widget<CircleLayer>(find.byType(CircleLayer)).circles.single;
      expect(circle.radius, 24.6);
      expect(circle.useRadiusInMeter, isTrue);
      await tester.tap(find.text('Dewi'));
      await tester.pump();
      expect(find.byTooltip('Tutup detail lokasi'), findsOneWidget);
      expect(find.text('Buka di Google Maps'), findsOneWidget);

      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Perbesar peta'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Tampilkan semua posisi'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Tutup detail lokasi'), findsNothing);
      expect(find.byTooltip('Dewi'), findsOneWidget);
      await tester.tap(find.byTooltip('Dewi'));
      await tester.pumpAndSettle();
      expect(find.text('Belum ada absensi untuk tanggal lokasi ini.'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('FR06 renders realtime polyline movement track and updates on refresh',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final ownerProvider = AuthProvider();
      await tester.runAsync(() async {
        await ownerProvider.login('owner@majubersama.com', 'password123');
      });

      final trackService = _TestRealtimeTrackSalesPositionService();
      await tester.pumpWidget(
        MultiProvider(
          providers: [ChangeNotifierProvider<AuthProvider>.value(value: ownerProvider)],
          child: MaterialApp(
            home: FR06MonitoringPosisiScreen(positionService: trackService),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Awalnya terdapat 2 titik jejak pada PolylineLayer
      var polylineLayer = tester.widget<PolylineLayer>(find.byType(PolylineLayer));
      expect(polylineLayer.polylines.single.points.length, 2);
      expect(find.textContaining('Jejak: 2 titik'), findsOneWidget);

      // Refresh realtime -> titik ke-3 masuk ke PolylineLayer
      await tester.tap(find.byTooltip('Segarkan posisi'));
      await tester.pumpAndSettle();

      polylineLayer = tester.widget<PolylineLayer>(find.byType(PolylineLayer));
      expect(polylineLayer.polylines.single.points.length, 3);
      expect(find.textContaining('Jejak: 3 titik'), findsOneWidget);

      // Buka Riwayat Jejak
      await tester.tap(find.byTooltip('Riwayat jejak Dewi'));
      await tester.pumpAndSettle();
      expect(find.text('Riwayat Jejak Perjalanan · Dewi'), findsOneWidget);
      expect(find.textContaining('GPS (Posisi Terkini)'), findsOneWidget);
      expect(find.textContaining('Check-in (Titik Awal)'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
