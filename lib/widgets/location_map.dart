import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_vector_tiles/flutter_map_vector_tiles.dart' as vt;
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

class StreetMapLayer extends StatefulWidget {
  const StreetMapLayer({super.key});

  @override
  State<StreetMapLayer> createState() => _StreetMapLayerState();
}

class _StreetMapLayerState extends State<StreetMapLayer> {
  late final Future<vt.Style> _style;

  @override
  void initState() {
    super.initState();
    _style = const vt.StyleReader(
      uri: 'asset://assets/maps/osm_streets.json',
      cache: false,
      headers: {
        if (!kIsWeb) 'User-Agent': 'CV-Maju-Bersama-Tracking-Sales/1.0',
      },
    ).read();
  }

  @override
  void dispose() {
    unawaited(_style.then((style) => style.dispose(), onError: (Object _) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<vt.Style>(
      future: _style,
      builder: (context, snapshot) {
        final style = snapshot.data;
        if (style != null) {
          return vt.VectorTileLayer(
            theme: style.theme,
            tileProviders: style.providers,
            tileOffset: vt.TileOffset.none,
          );
        }
        if (snapshot.hasError) {
          return TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.example.demo_app',
            maxNativeZoom: 19,
          );
        }
        return const SizedBox.shrink();
      },
    );
  }
}

class OpenStreetMapAttribution extends StatelessWidget {
  const OpenStreetMapAttribution({super.key});

  @override
  Widget build(BuildContext context) => SimpleAttributionLayer.singleLink(
    text: '© OpenStreetMap contributors',
    onTap: () =>
        launchUrl(Uri.parse('https://www.openstreetmap.org/copyright')),
  );
}

class GoogleMapsButton extends StatelessWidget {
  const GoogleMapsButton({super.key, required this.point});

  final LatLng point;

  Future<void> _open(BuildContext context) async {
    final url = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': '${point.latitude},${point.longitude}',
    });
    try {
      if (await launchUrl(url, mode: LaunchMode.externalApplication)) return;
    } on PlatformException catch (error) {
      debugPrint('Google Maps: ${error.code}');
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Google Maps tidak dapat dibuka.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: () => _open(context),
    icon: const Icon(Icons.open_in_new_rounded, size: 16),
    label: const Text('Buka di Google Maps'),
  );
}
