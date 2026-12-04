import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_vector_tiles/flutter_map_vector_tiles.dart' as vt;
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../constants.dart';
import '../../providers/auth_provider.dart';
import '../../services/sales_position_service.dart';

class FR06MonitoringPosisiScreen extends StatefulWidget {
  const FR06MonitoringPosisiScreen({
    super.key,
    this.positionService = const SalesPositionService(),
  });

  final SalesPositionService positionService;

  @override
  State<FR06MonitoringPosisiScreen> createState() =>
      _FR06MonitoringPosisiScreenState();
}

class _FR06MonitoringPosisiScreenState extends State<FR06MonitoringPosisiScreen>
    with WidgetsBindingObserver {
  static const _indonesia = LatLng(-2.5, 118);
  static const _refreshInterval = Duration(seconds: 15);
  static const _sharingInterval = Duration(seconds: 30);
  static const _mapBlue = Color(0xFF2465B3);
  static const _mapInk = Color(0xFF233547);

  final _mapController = MapController();
  late final Future<vt.Style?> _streetStyle;
  List<SalesPosition> _positions = [];
  Timer? _refreshTimer;
  Timer? _sharingTimer;
  String? _loadError;
  String? _sharingError;
  DateTime? _lastSentAt;
  int? _selectedId;
  bool _hasLoaded = false;
  bool _loading = false;
  bool _sharing = false;
  bool _sending = false;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    const styleReader = vt.StyleReader(
      uri: 'asset://assets/maps/osm_streets.json',
      cache: false,
      headers: {
        if (!kIsWeb) 'User-Agent': 'CV-Maju-Bersama-Tracking-Sales/1.0',
      },
    );
    _streetStyle = styleReader.read().then<vt.Style?>(
      (style) => style,
      onError: (Object error) {
        positionDebug.failure('Memuat style peta OpenStreetMap', error);
        return null;
      },
    );
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadPositions());
    _refreshTimer = Timer.periodic(_refreshInterval, (_) {
      if (_foreground) unawaited(_loadPositions());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) {
      unawaited(_loadPositions());
      if (_sharing) unawaited(_sendPosition());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    _sharingTimer?.cancel();
    unawaited(_streetStyle.then((style) => style?.dispose()));
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _loadPositions() async {
    if (!mounted || _loading) return;
    setState(() => _loading = true);
    try {
      final positions = await widget.positionService.loadPositions();
      positionDebug.event('Daftar posisi dimuat (${positions.length} sales)');
      if (!mounted) return;
      final firstMarkers =
          _hasLoaded &&
          !_positions.any((position) => position.hasPosition) &&
          positions.any((position) => position.hasPosition);
      setState(() {
        _positions = positions;
        _hasLoaded = true;
        _loadError = null;
      });
      if (firstMarkers) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _hasLoaded) {
            _showAll(
              positions.where((position) => position.hasPosition).toList(),
            );
          }
        });
      }
    } on SalesPositionException catch (error) {
      positionDebug.failure('Memuat daftar posisi', error);
      if (mounted) {
        _sharingTimer?.cancel();
        setState(() {
          _loadError = error.message;
          _hasLoaded = false;
          _positions = [];
          _selectedId = null;
          _sharing = false;
        });
      }
    } catch (error) {
      positionDebug.failure('Memuat daftar posisi', error);
      if (mounted) {
        setState(
          () => _loadError =
              'Gagal memuat posisi. Periksa koneksi dan coba lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toggleSharing() {
    if (_sharing) {
      positionDebug.event('Berbagi posisi dihentikan');
      _sharingTimer?.cancel();
      setState(() {
        _sharing = false;
        _sharingError = null;
      });
      return;
    }

    positionDebug.event('Berbagi posisi diaktifkan');
    setState(() {
      _sharing = true;
      _sharingError = null;
      _lastSentAt = null;
    });
    _sharingTimer = Timer.periodic(
      _sharingInterval,
      (_) => unawaited(_sendPosition()),
    );
    unawaited(_sendPosition(requestPermission: true));
  }

  Future<void> _sendPosition({bool requestPermission = false}) async {
    if (!mounted || !_sharing || _sending || !_foreground) return;
    final user = context.read<AuthProvider>().currentUser;
    if (user == null || !user.isSales) return;

    setState(() => _sending = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        positionDebug.event('Layanan lokasi perangkat nonaktif');
        throw const SalesPositionException(
          'Aktifkan layanan lokasi perangkat untuk berbagi posisi.',
        );
      }

      var permission = await Geolocator.checkPermission();
      positionDebug.event('Izin lokasi: ${permission.name}');
      if (requestPermission &&
          permission == LocationPermission.denied &&
          mounted &&
          _sharing) {
        permission = await Geolocator.requestPermission();
        positionDebug.event('Hasil permintaan izin lokasi: ${permission.name}');
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw const SalesPositionException(
          'Izinkan akses lokasi perangkat untuk berbagi posisi.',
        );
      }

      if (!mounted || !_sharing || !_foreground) return;
      final gpsTimer = Stopwatch()..start();
      positionDebug.event('Mengambil posisi GPS (batas 15 detik)');
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      positionDebug.event(
        'Posisi GPS diperoleh (${gpsTimer.elapsedMilliseconds} ms)',
      );

      if (!mounted ||
          !_sharing ||
          !_foreground ||
          context.read<AuthProvider>().currentUser?.id != user.id) {
        return;
      }
      await widget.positionService.savePosition(
        latitude: position.latitude,
        longitude: position.longitude,
        accuracy: position.accuracy,
      );
      positionDebug.event('Posisi berhasil disimpan');
      if (!mounted || !_sharing) return;
      setState(() {
        _sharingError = null;
        _lastSentAt = DateTime.now();
      });
      unawaited(_loadPositions());
    } on SalesPositionException catch (error) {
      positionDebug.failure('Berbagi posisi', error);
      if (!mounted || !_sharing) return;
      _sharingTimer?.cancel();
      setState(() {
        _sharing = false;
        _sharingError = error.message;
      });
    } catch (error) {
      positionDebug.failure('Berbagi posisi', error);
      if (mounted && _sharing) {
        setState(
          () => _sharingError =
              'Posisi belum terkirim. Aplikasi akan mencoba lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  LatLng _point(SalesPosition position) =>
      LatLng(position.latitude!, position.longitude!);

  CameraFit? _cameraFit(List<SalesPosition> located) {
    final points = located.map(_point).toSet();
    if (points.isEmpty) return null;
    return CameraFit.coordinates(
      coordinates: points.toList(),
      padding: const EdgeInsets.fromLTRB(40, 84, 62, 50),
      maxZoom: 15,
    );
  }

  void _showAll(List<SalesPosition> located) {
    setState(() => _selectedId = null);
    final fit = _cameraFit(located);
    if (fit == null) {
      _mapController.move(_indonesia, 5);
    } else {
      _mapController.fitCamera(fit);
    }
  }

  void _select(SalesPosition position) {
    setState(() => _selectedId = position.id);
    if (position.hasPosition) {
      _mapController.move(_point(position), 15);
    }
  }

  String _formatTime(DateTime value) {
    final local = value.toLocal();
    final format = MaterialLocalizations.of(context);
    return '${format.formatShortDate(local)} · ${format.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
  }

  String _positionLabel(SalesPosition position) {
    if (position.recordedAt == null) return 'Belum ada koordinat';
    final source = switch (position.source) {
      'check_in' => 'Check-in',
      'check_out' => 'Check-out',
      _ => 'GPS',
    };
    return '$source · ${_formatTime(position.recordedAt!)}';
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;
    final located = _positions
        .where((position) => position.hasPosition)
        .toList();
    final selected = _positions
        .where((position) => position.id == _selectedId)
        .firstOrNull;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F6F9),
      appBar: AppBar(
        title: Text(
          user?.isManager == true ? 'Monitoring Posisi Sales' : 'Posisi Saya',
        ),
        backgroundColor: Colors.white,
        foregroundColor: kTextColor,
        actions: [
          IconButton(
            onPressed: _loading ? null : _loadPositions,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Segarkan posisi',
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (user?.isSales == true) _buildSharingControls(),
            if (_loadError != null)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _loadError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            Expanded(
              child: !_hasLoaded
                  ? Center(
                      child: _loading
                          ? const CircularProgressIndicator()
                          : null,
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final isWide = constraints.maxWidth >= 850;
                        final list = _buildSalesList(located.length);
                        return Flex(
                          direction: isWide ? Axis.horizontal : Axis.vertical,
                          children: [
                            Expanded(
                              flex: 2,
                              child: _buildMap(located, selected),
                            ),
                            if (isWide)
                              SizedBox(width: 330, child: list)
                            else
                              Expanded(child: list),
                          ],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSharingControls() {
    final status =
        _sharingError ??
        switch ((_sharing, _sending, _lastSentAt)) {
          (true, _, final DateTime time) =>
            'Terakhir terkirim ${_formatTime(time)}',
          (true, true, _) => 'Mengambil posisi perangkat…',
          _ => 'Bagikan GPS saat halaman ini terbuka dan aplikasi aktif.',
        };
    return Material(
      color: Colors.white,
      child: ListTile(
        title: Text(_sharing ? 'Berbagi posisi aktif' : 'Bagikan posisi'),
        subtitle: Text(status),
        trailing: Switch(
          value: _sharing,
          onChanged: _sending && !_sharing ? null : (_) => _toggleSharing(),
        ),
      ),
    );
  }

  Widget _buildMap(List<SalesPosition> located, SalesPosition? selected) {
    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            backgroundColor: const Color(0xFFF4F3EE),
            initialCenter: _indonesia,
            initialZoom: 5,
            initialCameraFit: _cameraFit(located),
            minZoom: 2,
            maxZoom: 19,
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
            ),
          ),
          children: [
            FutureBuilder<vt.Style?>(
              future: _streetStyle,
              builder: (context, snapshot) {
                final style = snapshot.data;
                if (style != null) {
                  return vt.VectorTileLayer(
                    theme: style.theme,
                    tileProviders: style.providers,
                    tileOffset: vt.TileOffset.none,
                  );
                }
                if (snapshot.connectionState == ConnectionState.done) {
                  return TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.example.demo_app',
                    maxNativeZoom: 19,
                  );
                }
                return const SizedBox.shrink();
              },
            ),
            MarkerLayer(
              markers: [
                for (final position in located)
                  if (position.id != selected?.id) _buildPin(position),
                if (selected != null && selected.hasPosition)
                  _buildPin(selected, selected: true),
              ],
            ),
            SimpleAttributionLayer.singleLink(
              text: '© OpenStreetMap contributors',
              onTap: () => launchUrl(
                Uri.parse('https://www.openstreetmap.org/copyright'),
              ),
            ),
          ],
        ),
        if (selected != null)
          Positioned(
            left: 12,
            top: 12,
            right: 12,
            child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: Material(
                  color: Colors.white,
                  elevation: 3,
                  borderRadius: BorderRadius.circular(18),
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFFEAF2FE),
                      foregroundColor: _mapBlue,
                      child: Icon(Icons.place_outlined),
                    ),
                    title: Text(
                      selected.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _mapInk,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(_positionLabel(selected)),
                    trailing: IconButton(
                      tooltip: 'Tutup detail lokasi',
                      onPressed: () => setState(() => _selectedId = null),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          right: 12,
          bottom: 34,
          child: Column(
            children: [
              Material(
                elevation: 3,
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    IconButton(
                      tooltip: 'Perbesar peta',
                      onPressed: () => _zoom(1),
                      icon: const Icon(Icons.add_rounded, color: _mapInk),
                    ),
                    const SizedBox(
                      width: 24,
                      child: Divider(height: 1, color: Color(0xFFE1E7EB)),
                    ),
                    IconButton(
                      tooltip: 'Perkecil peta',
                      onPressed: () => _zoom(-1),
                      icon: const Icon(Icons.remove_rounded, color: _mapInk),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Material(
                elevation: 3,
                color: Colors.white,
                shape: const CircleBorder(),
                child: IconButton(
                  tooltip: 'Tampilkan semua posisi',
                  onPressed: () => _showAll(located),
                  icon: const Icon(Icons.my_location_rounded, color: _mapBlue),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Marker _buildPin(SalesPosition position, {bool selected = false}) {
    final color = selected ? _mapBlue : const Color(0xFFC64138);
    return Marker(
      point: _point(position),
      width: 48,
      height: 40,
      alignment: Alignment.topCenter,
      child: Tooltip(
        message: position.name,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _selectedId = position.id),
          child: Stack(
            alignment: Alignment.topCenter,
            children: [
              Positioned(
                bottom: 0,
                child: Container(
                  width: 13,
                  height: 5,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.23),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const Icon(
                Icons.location_on_rounded,
                size: 42,
                color: Colors.white,
                shadows: [
                  Shadow(
                    color: Color(0x660F2332),
                    offset: Offset(0, 2),
                    blurRadius: 4,
                  ),
                ],
              ),
              Positioned(
                top: 2,
                child: Icon(Icons.location_on_rounded, size: 38, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _zoom(double change) {
    final camera = _mapController.camera;
    _mapController.move(camera.center, (camera.zoom + change).clamp(2.0, 19.0));
  }

  Widget _buildSalesList(int locatedCount) {
    return Material(
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(
              '$locatedCount dari ${_positions.length} sales memiliki posisi',
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _positions.isEmpty
                ? const Center(child: Text('Belum ada sales terdaftar.'))
                : ListView.builder(
                    itemCount: _positions.length,
                    itemBuilder: (context, index) {
                      final position = _positions[index];
                      return ListTile(
                        selected: position.id == _selectedId,
                        leading: Icon(
                          position.hasPosition
                              ? Icons.location_on_outlined
                              : Icons.location_off_outlined,
                        ),
                        title: Text(position.name),
                        subtitle: Text(
                          '${position.salesCode} · ${_positionLabel(position)}',
                        ),
                        onTap: position.hasPosition
                            ? () => _select(position)
                            : null,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
