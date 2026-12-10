import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../services/attendance_service.dart';
import 'location_map.dart';

Future<void> showAttendanceLocationDetail(
  BuildContext context, {
  required String name,
  required String description,
  required LatLng point,
  required AttendanceRecord? record,
  AttendanceEvidence? loadedEvidence,
  bool loadedCheckout = false,
}) {
  Widget phase(bool checkout) {
    final attendance = record!;
    final label = checkout ? 'Check-Out' : 'Check-In';
    final time = checkout ? attendance.checkoutTime : attendance.checkinTime;
    final available = checkout
        ? attendance.hasCheckoutEvidence
        : attendance.hasCheckinEvidence;
    final evidence = available
        ? (loadedEvidence != null && loadedCheckout == checkout
              ? Future.value(loadedEvidence)
              : AttendanceService.fetchEvidence(
                  attendance.id,
                  checkout: checkout,
                ))
        : null;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            time == null ? label : '$label · $time',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 6),
          if (evidence == null)
            Text(time == null ? 'Belum ada $label.' : 'Foto tidak tersedia.')
          else
            FutureBuilder<AttendanceEvidence>(
              future: evidence,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Text(
                    snapshot.error.toString().replaceFirst('Exception: ', ''),
                  );
                }
                final data = snapshot.data;
                if (data == null) return const LinearProgressIndicator();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Image.memory(
                      data.photo,
                      height: 160,
                      fit: BoxFit.contain,
                      semanticLabel: 'Foto $label',
                      errorBuilder: (_, error, stack) =>
                          const Text('Foto tidak dapat ditampilkan.'),
                    ),
                    GoogleMapsButton(
                      point: LatLng(data.latitude, data.longitude),
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  final sections = record == null
      ? [const Text('Belum ada absensi untuk tanggal lokasi ini.')]
      : [Text('Absensi · ${record.tanggal}'), phase(false), phase(true)];
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(name),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(description),
              GoogleMapsButton(point: point),
              const Divider(),
              ...sections,
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Tutup'),
        ),
      ],
    ),
  );
}
