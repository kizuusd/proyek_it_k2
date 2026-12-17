import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../constants.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/sales_dashboard.dart';
import 'fr11_profil_screen.dart';

class HomeDashboardScreen extends StatefulWidget {
  const HomeDashboardScreen({Key? key}) : super(key: key);

  @override
  State<HomeDashboardScreen> createState() => _HomeDashboardScreenState();
}

class _HomeDashboardScreenState extends State<HomeDashboardScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _hasRedirected = false;
  void _confirmLogout(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.logout, color: Colors.redAccent),
            SizedBox(width: 8),
            Text('Konfirmasi Keluar', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ],
        ),
        content: const Text(
          'Apakah Anda yakin ingin keluar dari sesi akun ini?',
          style: TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Batal', style: TextStyle(color: context.mutedColor)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: context.dangerFill,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () async {
              Navigator.of(ctx).pop();
              final authProvider = Provider.of<AuthProvider>(context, listen: false);
              await authProvider.logout();
              if (context.mounted) {
                Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
              }
            },
            child: const Text('Keluar', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();

    // 1. Cek Sesi: Tampilkan indikator saat sistem sedang memvalidasi sesi
    if (authProvider.isLoading) {
      return Scaffold(
        backgroundColor: context.pageColor,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: context.actionColor),
              const SizedBox(height: 16),
              Text(
                'Memverifikasi sesi login...',
                style: TextStyle(color: context.mutedColor, fontSize: 14),
              ),
            ],
          ),
        ),
      );
    }

    // 2. Proteksi Akses: User belum login TIDAK BISA masuk ke Dashboard
    if (!authProvider.isAuthenticated || authProvider.currentUser == null) {
      if (!_hasRedirected) {
        _hasRedirected = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
          }
        });
      }

      return Scaffold(
        backgroundColor: context.pageColor,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.lock_person_rounded,
                      size: 64,
                      color: Colors.redAccent,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Akses Dashboard Dibatasi',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: context.inkColor,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Anda belum masuk ke sistem. Silakan login terlebih dahulu untuk mengakses menu dashboard dan data operasional CV Maju Bersama.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: context.mutedColor),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: kPrimaryColor,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () {
                        Navigator.pushNamedAndRemoveUntil(
                          context,
                          '/login',
                          (route) => false,
                        );
                      },
                      icon: const Icon(Icons.login, color: Colors.white),
                      label: const Text(
                        'Masuk ke Akun (Login)',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final user = authProvider.currentUser!;
    final rolePrimaryColor = user.isManager
        ? const Color(0xFF6B21A8)
        : const Color(0xFF047857);
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: context.pageColor,
      // 3. Sidebar Menu (Drawer) yang memuat seluruh menu utama aplikasi
      drawer: const AppDrawer(currentRoute: 'dashboard'),
      appBar: AppBar(
        leading: IconButton(
          icon: Icon(Icons.menu_rounded, color: context.inkColor),
          tooltip: 'Menu',
          onPressed: () => _scaffoldKey.currentState?.openDrawer(),
        ),
        title: Text(
          user.dashboardTitle,
          style: TextStyle(color: context.inkColor, fontWeight: FontWeight.bold),
        ),
        backgroundColor: context.panelColor,
        elevation: 0,
        centerTitle: false,
        actions: [
          IconButton(
            icon: Icon(Icons.person_outline, color: context.adaptiveColor(rolePrimaryColor)),
            tooltip: 'Profil Saya',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const FR11ProfilScreen()),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.redAccent),
            tooltip: 'Logout',
            onPressed: () => _confirmLogout(context),
          ),
        ],
      ),
      body: user.isManager || user.isSales
          ? SalesDashboard(user: user, key: ValueKey((user.id, user.role)))
          : const Center(child: Text('Peran akun tidak dikenali.')),
    );
  }
}
