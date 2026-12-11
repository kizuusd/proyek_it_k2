DateTime wibToday([DateTime? now]) {
  final wib = (now ?? DateTime.now()).toUtc().add(const Duration(hours: 7));
  return DateTime(wib.year, wib.month, wib.day);
}
