import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../constants.dart';
import '../../providers/auth_provider.dart';
import '../../services/sales_position_service.dart';
import '../../widgets/attendance_location_detail.dart';
import '../../widgets/location_map.dart';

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
  Duration _refreshInterval = const Duration(seconds: 10);
  Duration _sharingInterval = const Duration(seconds: 15);
  late final String _intervalKey;
  static const _options = [10, 15, 30, 60, 120, 180];
  static const _mapBlue = Color(0xFF2465B3);
  static const _mapInk = Color(0xFF233547);
  static const _detailZoom = 16.0;
  static const _trackPalette = <Color>[
    Color(0xFF047857),
    Color(0xFF7C3AED),
    Color(0xFFD97706),
    Color(0xFF0284C7),
    Color(0xFFDB2777),
  ];

  final _mapController = MapController();
  final _distanceCalc = const Distance();
  List<SalesPosition> _positions = [];
  final Map<int, List<SalesTrackPoint>> _liveTracks = {};
  Timer? _refreshTimer;
  Timer? _sharingTimer;
  String? _loadError;
  String? _sharingError;
  DateTime? _lastSentAt;
  DateTime? _lastRefreshedAt;
  int? _selectedId;
  bool _hasLoaded = false;
  bool _loading = false;
  bool _sharing = false;
  bool _sending = false;
  bool _foreground = true;
  bool _showTracks = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadPositions());
    final user = context.read<AuthProvider>().currentUser;
    _intervalKey = 'position_interval_${user?.id}';
    _schedule();
    unawaited(_restoreInterval());
  }

  Future<void> _restoreInterval() async {
    final prefs = await SharedPreferences.getInstance();
    final seconds = prefs.getInt(_intervalKey);
    if (mounted && seconds != null && _options.contains(seconds)) {
      _setInterval(seconds);
    }
  }

  void _setInterval(int seconds) {
    setState(() {
      _sharingInterval = Duration(seconds: seconds);
      _refreshInterval = Duration(seconds: seconds);
    });
    _schedule();
  }

  void _schedule() {
    _refreshTimer?.cancel();
    _sharingTimer?.cancel();
    if (_sharing) {
      _sharingTimer = Timer.periodic(_sharingInterval, (_) => unawaited(_sendPosition()));
    }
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
    _mapController.dispose();
    super.dispose();
  }

  void _mergeTracks(List<SalesPosition> positions) {
    for (final pos in positions) {
      final merged = <SalesTrackPoint>[];
      final existing = _liveTracks[pos.id] ?? const <SalesTrackPoint>[];

      void appendPoint(SalesTrackPoint pt) {
        if (merged.isNotEmpty) {
          final last = merged.last;
          final sameCoords =
              (last.latitude - pt.latitude).abs() < 1e-6 &&
              (last.longitude - pt.longitude).abs() < 1e-6;
          if (sameCoords && last.source == pt.source) return;
        }
        merged.add(pt);
      }

      if (pos.track.isNotEmpty) {
        for (final pt in pos.track) {
          appendPoint(pt);
        }
        // Tambahkan titik sesi terbaru yang mungkin belum masuk snapshot track
        for (final pt in existing) {
          final afterBackend = merged.isEmpty ||
              (pt.recordedAt != null &&
                  merged.last.recordedAt != null &&
                  pt.recordedAt!.isAfter(merged.last.recordedAt!));
          if (afterBackend) appendPoint(pt);
        }
      } else {
        for (final pt in existing) {
          appendPoint(pt);
        }
      }

      // Hanya tambahkan koordinat latest ke jejak realtime jika sudah ada jejak
      // atau merupakan pembaruan posisi berbeda selama sesi monitoring aktif.
      if (pos.hasPosition) {
        final latestPt = SalesTrackPoint(
          latitude: pos.latitude!,
          longitude: pos.longitude!,
          accuracy: pos.accuracy,
          recordedAt: pos.recordedAt,
          source: pos.source,
        );
        if (merged.isNotEmpty) {
          appendPoint(latestPt);
        } else if (existing.isEmpty) {
          merged.add(latestPt);
        }
      }

      _liveTracks[pos.id] = merged;
    }
  }

  List<SalesTrackPoint> _trackFor(SalesPosition position) {
    final live = _liveTracks[position.id];
    if (live != null && live.isNotEmpty) return live;
    return position.track;
  }

  double _trackDistanceMeters(List<SalesTrackPoint> pts) {
    if (pts.length < 2) return 0;
    double total = 0;
    for (var i = 1; i < pts.length; i++) {
      total += _distanceCalc.as(
        LengthUnit.Meter,
        LatLng(pts[i - 1].latitude, pts[i - 1].longitude),
        LatLng(pts[i].latitude, pts[i].longitude),
      );
    }
    return total;
  }

  String _formatDistance(double meters) {
    if (meters >= 1000) {
      return '${(meters / 1000).toStringAsFixed(2)} km';
    }
    return '${meters.round()} m';
  }

  Color _trackColorFor(SalesPosition position, {bool selected = false}) {
    if (selected) return _mapBlue;
    return _trackPalette[position.id % _trackPalette.length];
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
      _mergeTracks(positions);
      setState(() {
        _positions = positions;
        _hasLoaded = true;
        _loadError = null;
        _lastRefreshedAt = DateTime.now();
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
    _schedule();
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
    final points = <LatLng>{};
    for (final p in located) {
      points.add(_point(p));
      if (_showTracks) {
        for (final tp in _trackFor(p)) {
          points.add(LatLng(tp.latitude, tp.longitude));
        }
      }
    }
    if (points.isEmpty) return null;
    return CameraFit.coordinates(
      coordinates: points.toList(),
      padding: const EdgeInsets.fromLTRB(40, 84, 62, 50),
      maxZoom: _detailZoom,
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

  void _fitSalesTrack(SalesPosition position) {
    final track = _trackFor(position);
    final coords = track
        .map((e) => LatLng(e.latitude, e.longitude))
        .toSet()
        .toList();
    if (coords.length >= 2) {
      _mapController.fitCamera(
        CameraFit.coordinates(
          coordinates: coords,
          padding: const EdgeInsets.fromLTRB(48, 120, 62, 60),
          maxZoom: _detailZoom,
        ),
      );
    } else if (position.hasPosition) {
      _mapController.move(_point(position), _detailZoom);
    }
  }

  void _select(SalesPosition position) {
    setState(() => _selectedId = position.id);
    if (_showTracks && _trackFor(position).length >= 2) {
      _fitSalesTrack(position);
    } else if (position.hasPosition) {
      _mapController.move(_point(position), _detailZoom);
    }
  }

  String _formatTime(DateTime value) {
    final local = value.toLocal();
    final format = MaterialLocalizations.of(context);
    return '${format.formatShortDate(local)} · ${format.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
  }

  String _formatShortClock(DateTime value) {
    final local = value.toLocal();
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    final s = local.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  String _sourceLabel(String? source) {
    return switch (source) {
      'check_in' => 'Check-in',
      'check_out' => 'Check-out',
      'gps' => 'GPS',
      _ => 'Lokasi tercatat',
    };
  }

  String _positionLabel(SalesPosition position) {
    if (!position.hasPosition) return 'Belum ada lokasi';
    return [
      _sourceLabel(position.source),
      if (position.recordedAt case final time?) _formatTime(time),
      if (position.accuracy case final meters?)
        'Perkiraan akurasi ±${meters.ceil()} m'
      else
        'Akurasi tidak tersedia',
    ].join(' · ');
  }

  void _showTrackHistorySheet(SalesPosition position) {
    final track = _trackFor(position);
    final distMeters = _trackDistanceMeters(track);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.panelColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.55,
        maxChildSize: 0.85,
        minChildSize: 0.35,
        builder: (_, scrollCtrl) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.route_rounded, color: context.adaptiveColor(_mapBlue)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Riwayat Jejak Perjalanan · ${position.name}',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.bold,
                        color: context.adaptiveColor(_mapInk),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${track.length} titik lokasi tercatat · Total jarak ${_formatDistance(distMeters)}',
                style: TextStyle(fontSize: 12, color: context.adaptiveColor(kSecondaryColor)),
              ),
              const Divider(height: 18),
              Expanded(
                child: track.isEmpty
                    ? const Center(
                        child: Text('Belum ada titik jejak perjalanan hari ini.'),
                      )
                    : ListView.separated(
                        controller: scrollCtrl,
                        itemCount: track.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, idx) {
                          final pt = track[track.length - 1 - idx];
                          final seq = track.length - idx;
                          final isLatest = idx == 0;
                          final isStart = idx == track.length - 1;
                          return ListTile(
                            dense: true,
                            leading: CircleAvatar(
                              radius: 14,
                              backgroundColor: isLatest
                                  ? _mapBlue
                                  : isStart
                                      ? const Color(0xFF047857)
                                      : const Color(0xFFE2E8F0),
                              child: Text(
                                '$seq',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: (isLatest || isStart)
                                      ? Colors.white
                                      : _mapInk,
                                ),
                              ),
                            ),
                            title: Text(
                              '${_sourceLabel(pt.source)}${isLatest ? ' (Posisi Terkini)' : isStart ? ' (Titik Awal)' : ''}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              '${pt.latitude.toStringAsFixed(6)}, ${pt.longitude.toStringAsFixed(6)}'
                              '${pt.accuracy != null ? ' · ±${pt.accuracy!.ceil()} m' : ''}',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            trailing: Text(
                              pt.recordedAt != null
                                  ? _formatShortClock(pt.recordedAt!)
                                  : '-',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: context.adaptiveColor(_mapInk),
                              ),
                            ),
                            onTap: () {
                              Navigator.pop(ctx);
                              _mapController.move(
                                LatLng(pt.latitude, pt.longitude),
                                _detailZoom,
                              );
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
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
      backgroundColor: context.pageColor,
      appBar: AppBar(
        title: Row(
          children: [
            Flexible(
              child: Text(
                user?.isManager == true ? 'Monitoring Posisi Sales' : 'Posisi Saya',
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFDCFCE7),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF86EFAC)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.circle, size: 7, color: Color(0xFF15803D)),
                  const SizedBox(width: 4),
                  Text(
                    _lastRefreshedAt != null
                        ? 'LIVE ${_formatShortClock(_lastRefreshedAt!)}'
                        : 'LIVE',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF15803D),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        backgroundColor: context.panelColor,
        foregroundColor: context.inkColor,
        actions: [
          PopupMenuButton<int>(
            tooltip: 'Interval pembaruan lokasi',
            icon: const Icon(Icons.tune),
            initialValue: (user?.isSales == true ? _sharingInterval : _refreshInterval).inSeconds,
            onSelected: (seconds) async {
              _setInterval(seconds);
              final prefs = await SharedPreferences.getInstance();
              await prefs.setInt(_intervalKey, seconds);
            },
            itemBuilder: (_) => [
              const PopupMenuItem<int>(enabled: false, child: Text('Perbarui lokasi setiap')),
              for (final seconds in _options)
                PopupMenuItem(value: seconds, child: Text(seconds < 60 ? '$seconds detik' : '${seconds ~/ 60} menit')),
            ],
          ),
          IconButton(
            onPressed: () => setState(() => _showTracks = !_showTracks),
            icon: Icon(
              _showTracks ? Icons.route_rounded : Icons.route_outlined,
              color: _showTracks ? context.adaptiveColor(_mapBlue) : context.mutedColor,
            ),
            tooltip: _showTracks ? 'Sembunyikan jejak' : 'Tampilkan jejak',
          ),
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
            if (_positions.isNotEmpty)
              _BreakPanel(positions: _positions),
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
      color: context.panelColor,
      child: ListTile(
        title: Text(_sharing ? 'Berbagi posisi aktif' : 'Bagikan posisi'),
        subtitle: Text('$status (interval ${_sharingInterval.inSeconds} detik)'),
        trailing: Switch(
          value: _sharing,
          onChanged: _sending && !_sharing ? null : (_) => _toggleSharing(),
        ),
      ),
    );
  }

  Widget _buildMap(List<SalesPosition> located, SalesPosition? selected) {
    final focused = selected ?? (located.length == 1 ? located.single : null);
    final accuracy = focused?.accuracy;

    final polylines = <Polyline>[];
    final trackMarkers = <Marker>[];

    if (_showTracks) {
      for (final pos in located) {
        final pts = _trackFor(pos);
        if (pts.length < 2) continue;
        final isSelected = pos.id == selected?.id;
        final color = _trackColorFor(pos, selected: isSelected);
        polylines.add(
          Polyline(
            points: pts.map((e) => LatLng(e.latitude, e.longitude)).toList(),
            strokeWidth: isSelected ? 4.5 : 3.0,
            color: isSelected ? color : color.withValues(alpha: 0.7),
          ),
        );

        // Titik awal & titik perantara sebagai marker dot (agar CircleLayer tetap 1 untuk akurasi GPS)
        for (var i = 0; i < pts.length - 1; i++) {
          final pt = pts[i];
          final isStart = i == 0;
          trackMarkers.add(
            Marker(
              point: LatLng(pt.latitude, pt.longitude),
              width: isStart ? 18 : 10,
              height: isStart ? 18 : 10,
              child: Tooltip(
                message: isStart
                    ? 'Titik awal · ${pos.name}'
                    : '${_sourceLabel(pt.source)} · ${pt.recordedAt != null ? _formatShortClock(pt.recordedAt!) : ''}',
                child: Container(
                  decoration: BoxDecoration(
                    color: isStart ? const Color(0xFF047857) : color,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.8),
                  ),
                ),
              ),
            ),
          );
        }
      }
    }

    final selectedTrack = selected != null ? _trackFor(selected) : const <SalesTrackPoint>[];

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            backgroundColor: context.adaptiveColor(const Color(0xFFF4F3EE)),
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
            const StreetMapLayer(),
            if (polylines.isNotEmpty) PolylineLayer(polylines: polylines),
            if (focused != null &&
                focused.hasPosition &&
                accuracy != null &&
                accuracy > 0)
              CircleLayer(
                circles: [
                  CircleMarker(
                    point: _point(focused),
                    radius: accuracy,
                    useRadiusInMeter: true,
                    color: _mapBlue.withValues(alpha: 0.15),
                    borderColor: _mapBlue.withValues(alpha: 0.65),
                    borderStrokeWidth: 2,
                  ),
                ],
              ),
            MarkerLayer(
              markers: [
                ...trackMarkers,
                for (final position in located)
                  if (position.id != selected?.id) _buildPin(position),
                if (selected != null && selected.hasPosition)
                  _buildPin(selected, selected: true),
              ],
            ),
            const OpenStreetMapAttribution(),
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
                constraints: const BoxConstraints(maxWidth: 360),
                child: Material(
                  color: context.panelColor,
                  elevation: 3,
                  borderRadius: BorderRadius.circular(18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: context.adaptiveColor(const Color(0xFFEAF2FE)),
                          foregroundColor: context.adaptiveColor(_mapBlue),
                          child: const Icon(Icons.place_outlined),
                        ),
                        title: Text(
                          selected.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: context.adaptiveColor(_mapInk),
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
                      if (selectedTrack.length >= 2)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                          child: Text(
                            'Jejak perjalanan: ${selectedTrack.length} titik · ${_formatDistance(_trackDistanceMeters(selectedTrack))}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: context.adaptiveColor(const Color(0xFF047857)),
                            ),
                          ),
                        ),
                      if (selected.hasPosition)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              GoogleMapsButton(point: _point(selected)),
                              if (selectedTrack.length >= 2)
                                TextButton.icon(
                                  onPressed: () => _fitSalesTrack(selected),
                                  icon: const Icon(Icons.route_rounded, size: 16),
                                  label: const Text('Lihat Jejak'),
                                ),
                              if (selectedTrack.isNotEmpty)
                                TextButton.icon(
                                  onPressed: () =>
                                      _showTrackHistorySheet(selected),
                                  icon: const Icon(Icons.history_rounded, size: 16),
                                  label: const Text('Riwayat Jejak'),
                                ),
                            ],
                          ),
                        ),
                    ],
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
                color: context.panelColor,
                borderRadius: BorderRadius.circular(22),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    IconButton(
                      tooltip: 'Perbesar peta',
                      onPressed: () => _zoom(1),
                      icon: Icon(Icons.add_rounded, color: context.adaptiveColor(_mapInk)),
                    ),
                    SizedBox(
                      width: 24,
                      child: Divider(height: 1, color: context.adaptiveColor(const Color(0xFFE1E7EB))),
                    ),
                    IconButton(
                      tooltip: 'Perkecil peta',
                      onPressed: () => _zoom(-1),
                      icon: Icon(Icons.remove_rounded, color: context.adaptiveColor(_mapInk)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Material(
                elevation: 3,
                color: context.panelColor,
                shape: const CircleBorder(),
                child: IconButton(
                  tooltip: 'Tampilkan semua posisi',
                  onPressed: () => _showAll(located),
                  icon: Icon(Icons.my_location_rounded, color: context.adaptiveColor(_mapBlue)),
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
          onTap: () {
            setState(() => _selectedId = position.id);
            showAttendanceLocationDetail(
              context,
              name: position.name,
              description: _positionLabel(position),
              point: _point(position),
              record: position.attendance,
            );
          },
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
      color: context.panelColor,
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
                      final track = _trackFor(position);
                      final hasTrack = track.length >= 2;
                      return ListTile(
                        selected: position.id == _selectedId,
                        leading: Icon(
                          position.hasPosition
                              ? Icons.location_on_outlined
                              : Icons.location_off_outlined,
                          color: hasTrack
                              ? _trackColorFor(
                                  position,
                                  selected: position.id == _selectedId,
                                )
                              : null,
                        ),
                        title: Text(position.name),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${position.salesCode} · ${_positionLabel(position)}',
                            ),
                            if (hasTrack)
                              Text(
                                'Jejak: ${track.length} titik · ${_formatDistance(_trackDistanceMeters(track))}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: context.adaptiveColor(const Color(0xFF047857)),
                                ),
                              ),
                          ],
                        ),
                        trailing: track.isNotEmpty
                            ? IconButton(
                                tooltip: 'Riwayat jejak ${position.name}',
                                icon: const Icon(Icons.route_rounded, size: 20),
                                onPressed: () =>
                                    _showTrackHistorySheet(position),
                              )
                            : null,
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


class _BreakPanel extends StatelessWidget {
  const _BreakPanel({required this.positions});

  final List<SalesPosition> positions;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: positions.any((p) => p.breakStarted != null)
          ? Stream.periodic(const Duration(seconds: 1), (i) => i)
          : null,
      builder: (context, _) {
        final now = DateTime.now();
        final messages = <Widget>[];
        for (final p in positions) {
          final start = p.breakStarted;
          final elapsed = start == null ? null : now.difference(start);
          final lateBreak = (elapsed?.inMinutes ?? 0) >= 60;
          final warning = p.offRoute || lateBreak;
          if (!warning && elapsed == null) continue;
          final labels = [
            if (p.offRoute) 'Keluar jalur (>500 m)',
            if (elapsed != null)
              '${lateBreak ? "Istirahat melebihi batas" : "Istirahat"} ${elapsed.inMinutes}:${(elapsed.inSeconds % 60).toString().padLeft(2, "0")}',
          ];
          messages.add(Row(children: [
            Icon(warning ? Icons.notifications_active : Icons.timer_outlined,
              color: warning ? context.adaptiveColor(kDangerColor) : context.actionColor, size: 19),
            const SizedBox(width: 8),
            Expanded(child: Text('${p.name} - ${labels.join(" / ")}',
              style: TextStyle(color: warning ? context.adaptiveColor(kDangerColor) : context.inkColor, fontWeight: FontWeight.w600))),
          ]));
        }
        return Material(color: context.panelColor, child: Column(children: [
          if (messages.isNotEmpty) ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 86),
            child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Column(children: messages)),
          ),
        ]));
      },
    );
  }
}
