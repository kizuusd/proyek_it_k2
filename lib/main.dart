import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'providers/auth_provider.dart';
import 'routes.dart';
import 'screens/tracking_sales/fr01_login_screen.dart';
import 'screens/tracking_sales/home_dashboard_screen.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppTheme.restore();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()..checkAuthSession()),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  Timer? _expiryTimer;
  DateTime? _deadline;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _scheduleExpiry);
  }

  void _scheduleExpiry() {
    _expiryTimer?.cancel();
    final deadline = _deadline;
    if (deadline == null) return;
    _expiryTimer = Timer(deadline.difference(DateTime.now()), () {
      if (mounted) {
        unawaited(context.read<AuthProvider>().expireSession(deadline));
      }
    });
  }

  @override
  void dispose() {
    _expiryTimer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (_deadline != auth.sessionExpiresAt) {
      _deadline = auth.sessionExpiresAt;
      _scheduleExpiry();
    }
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppTheme.mode,
      builder: (context, mode, _) => MaterialApp(
      themeMode: mode,
      darkTheme: AppTheme.darkTheme,
      key: ValueKey(auth.expiredSessions),
      debugShowCheckedModeBanner: false,
      title: 'CV Maju Bersama',
      theme: AppTheme.lightTheme(context),
      home: const _LaunchScreen(),
      routes: routes,
      ),
    );
  }
}

class _LaunchScreen extends StatefulWidget {
  const _LaunchScreen();

  @override
  State<_LaunchScreen> createState() => _LaunchScreenState();
}

class _LaunchScreenState extends State<_LaunchScreen> {
  bool? _hasSavedSession;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (_hasSavedSession == null && auth.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    _hasSavedSession ??= auth.isAuthenticated;
    return _hasSavedSession!
        ? const HomeDashboardScreen()
        : const FR01LoginScreen();
  }
}

