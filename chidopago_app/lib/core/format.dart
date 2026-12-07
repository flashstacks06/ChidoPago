// Formato de dinero y fechas en español, sin depender de intl.

String money(num v) {
  final rounded = (v * 100).round() / 100;
  final s = rounded == rounded.roundToDouble() ? rounded.toInt().toString() : rounded.toStringAsFixed(2);
  final parts = s.split('.');
  final whole = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return '\$${parts.length > 1 ? '$whole.${parts[1]}' : whole}';
}

String clock(DateTime t) {
  final l = t.toLocal();
  final h = l.hour % 12 == 0 ? 12 : l.hour % 12;
  return '$h:${l.minute.toString().padLeft(2, '0')} ${l.hour < 12 ? 'am' : 'pm'}';
}

String timeAgo(DateTime t, {DateTime? now}) {
  final d = (now ?? DateTime.now()).difference(t);
  if (d.inMinutes < 1) return 'hace un momento';
  if (d.inMinutes < 60) return 'hace ${d.inMinutes} min';
  if (d.inHours < 24) return 'hace ${d.inHours} h';
  return 'hace ${d.inDays} d';
}

const _months = ['ENE', 'FEB', 'MAR', 'ABR', 'MAY', 'JUN', 'JUL', 'AGO', 'SEP', 'OCT', 'NOV', 'DIC'];

/// "HOY", "AYER" o "5 DIC".
String dayLabel(DateTime t, {DateTime? now}) {
  final n = (now ?? DateTime.now());
  final today = DateTime(n.year, n.month, n.day);
  final day = DateTime(t.toLocal().year, t.toLocal().month, t.toLocal().day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'HOY';
  if (diff == 1) return 'AYER';
  return '${day.day} ${_months[day.month - 1]}';
}
