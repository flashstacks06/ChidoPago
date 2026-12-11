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

const _weekdays = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
const _monthsFull = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];

String _cap(String s) => s[0].toUpperCase() + s.substring(1);
int _h12(DateTime t) => t.hour % 12 == 0 ? 12 : t.hour % 12;

/// "Lunes 7".
String dayName(DateTime t) {
  final l = t.toLocal();
  return '${_cap(_weekdays[l.weekday - 1])} ${l.day}';
}

/// "Lun 7".
String dayShort(DateTime t) {
  final l = t.toLocal();
  return '${_cap(_weekdays[l.weekday - 1]).substring(0, 3)} ${l.day}';
}

/// "Lunes 7 de diciembre".
String dayLong(DateTime t) {
  final l = t.toLocal();
  return '${dayName(l)} de ${_monthsFull[l.month - 1]}';
}

/// "10:00" (de 1 a 12, sin am/pm).
String hourMin(DateTime t) => '${_h12(t.toLocal())}:${t.toLocal().minute.toString().padLeft(2, '0')}';

/// "10 a 12", "12 a 2".
String windowShort(DateTime s, DateTime e) => '${_h12(s.toLocal())} a ${_h12(e.toLocal())}';

/// "10:00 a 12:00".
String windowLong(DateTime s, DateTime e) => '${hourMin(s)} a ${hourMin(e)}';
