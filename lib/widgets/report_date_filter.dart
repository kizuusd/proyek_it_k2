import 'package:flutter/material.dart';

class ReportDateFilter extends StatelessWidget {
  const ReportDateFilter({
    super.key,
    required this.range,
    required this.onChanged,
    this.lastDate,
  });

  final DateTimeRange? range;
  final ValueChanged<DateTimeRange?> onChanged;
  final DateTime? lastDate;

  static DateTime get today => DateUtils.dateOnly(DateTime.now());

  static DateTimeRange get lastSevenDays {
    final end = today;
    return DateTimeRange(
      start: DateTime(end.year, end.month, end.day - 6),
      end: end,
    );
  }

  static bool includes(String date, DateTimeRange? range) {
    final parsed = _parseDate(date.trim());
    if (parsed == null) return false;
    final day = DateUtils.dateOnly(parsed);
    return range == null
        ? DateUtils.isSameDay(day, today)
        : !day.isBefore(range.start) && !day.isAfter(range.end);
  }

  static DateTime? _parseDate(String date) {
    final isoDate = DateTime.tryParse(date);
    if (isoDate != null) return isoDate.toLocal();

    // Older cached requests store Indonesian display dates, sometimes with a time.
    final match = _requestDate.firstMatch(date);
    if (match == null) return null;
    final month = _months.indexOf(match[2]!.toLowerCase()) + 1;
    if (month == 0) return null;
    final day = int.parse(match[1]!);
    final result = DateTime(int.parse(match[3]!), month, day);
    return result.day == day && result.month == month ? result : null;
  }

  static final _requestDate = RegExp(
    r'^(\d{1,2})\s+([a-zA-Z]{3})\s+(\d{4})(?:,|$)',
  );
  static const _months = [
    'jan',
    'feb',
    'mar',
    'apr',
    'mei',
    'jun',
    'jul',
    'agu',
    'sep',
    'okt',
    'nov',
    'des',
  ];

  @override
  Widget build(BuildContext context) {
    final currentDay = today;
    final week = lastSevenDays;
    final localizations = MaterialLocalizations.of(context);
    final selected = range ?? DateTimeRange(start: currentDay, end: currentDay);
    final startLabel = localizations.formatCompactDate(selected.start);
    final endLabel = localizations.formatCompactDate(selected.end);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          startLabel == endLabel ? startLabel : '$startLabel – $endLabel',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ChoiceChip(
              label: const Text('Hari Ini'),
              selected: range == null,
              onSelected: (_) => onChanged(null),
            ),
            ChoiceChip(
              label: const Text('7 Hari Terakhir'),
              selected: range == week,
              onSelected: (_) => onChanged(week),
            ),
            TextButton.icon(
              icon: const Icon(Icons.date_range_outlined, size: 18),
              label: const Text('Pilih Rentang Tanggal'),
              onPressed: () async {
                final picked = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2000),
                  lastDate: lastDate?.isAfter(currentDay) == true
                      ? lastDate!
                      : currentDay,
                  currentDate: currentDay,
                  initialDateRange: selected,
                  helpText: 'Pilih Rentang Tanggal',
                );
                if (picked != null && context.mounted) onChanged(picked);
              },
            ),
          ],
        ),
      ],
    );
  }
}
