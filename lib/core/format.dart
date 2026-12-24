import 'package:intl/intl.dart';

String euros(int cents) => NumberFormat.currency(locale: 'fr_FR', symbol: '€', decimalDigits: cents % 100 == 0 ? 0 : 2).format(cents / 100);
String percent(double value) => '${(value * 100).round()} %';
String longDate(DateTime date) => DateFormat('d MMMM y', 'fr_FR').format(date.toLocal());
String shortDate(DateTime date) => DateFormat('d MMM', 'fr_FR').format(date.toLocal());
String hour(DateTime date) => DateFormat("H'h'mm", 'fr_FR').format(date.toLocal());
String monthOf(DateTime date) => DateFormat('MMM', 'fr_FR').format(date.toLocal()).replaceAll('.', '');

/// "Aujourd'hui", "Hier", then the date.
String recently(DateTime date) {
  final now = DateTime.now(), day = date.toLocal();
  final days = DateTime(now.year, now.month, now.day).difference(DateTime(day.year, day.month, day.day)).inDays;
  return switch (days) { 0 => 'Aujourd’hui', 1 => 'Hier', _ when day.year == now.year => DateFormat('d MMMM', 'fr_FR').format(day), _ => longDate(day) };
}

/// `plural(3, 'membre')` → "3 membres". French keeps the singular for 0 and 1.
String plural(int count, String one, [String? many]) => '$count ${count < 2 ? one : many ?? '${one}s'}';
