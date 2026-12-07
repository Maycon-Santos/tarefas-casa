/// Utilidades de data. O "dia" do app começa às 04:00: lavar a louça à
/// 00:30 ainda conta para o dia anterior.
library;

const int dayStartHour = 4;

/// Chave do dia lógico, no formato yyyy-MM-dd.
String dayKey(DateTime t) {
  final d = t.subtract(const Duration(hours: dayStartHour));
  return '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';
}

/// Data (meia-noite) correspondente a uma chave de dia.
DateTime dayFromKey(String key) {
  final p = key.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

String addDays(String key, int days) {
  final d = dayFromKey(key);
  final n = DateTime(d.year, d.month, d.day + days);
  return dayKey(n.add(const Duration(hours: dayStartHour)));
}

/// Minutos desde o início do dia lógico (04:00 => 0, 03:59 => 1439).
int minuteOfLogicalDay(DateTime t) {
  final m = t.hour * 60 + t.minute - dayStartHour * 60;
  return m < 0 ? m + 1440 : m;
}

/// Converte minuto do dia lógico em DateTime real dentro do dia [key].
DateTime timeInDay(String key, int logicalMinute) {
  final d = dayFromKey(key);
  return DateTime(d.year, d.month, d.day, dayStartHour)
      .add(Duration(minutes: logicalMinute));
}

/// Minuto do relógio (0..1439) -> minuto do dia lógico.
int clockToLogical(int clockMinute) {
  final m = clockMinute - dayStartHour * 60;
  return m < 0 ? m + 1440 : m;
}

int logicalToClock(int logical) => (logical + dayStartHour * 60) % 1440;

String hhmm(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';

String hhmmFromClock(int clockMinute) =>
    '${_two(clockMinute ~/ 60)}:${_two(clockMinute % 60)}';

const _weekdays = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];
const _weekdaysLong = [
  'segunda-feira',
  'terça-feira',
  'quarta-feira',
  'quinta-feira',
  'sexta-feira',
  'sábado',
  'domingo',
];
const _months = [
  'jan', 'fev', 'mar', 'abr', 'mai', 'jun',
  'jul', 'ago', 'set', 'out', 'nov', 'dez',
];

String weekdayShort(String key) => _weekdays[dayFromKey(key).weekday - 1];

/// "segunda-feira, 7 de dez"
String dayLong(String key) {
  final d = dayFromKey(key);
  return '${_weekdaysLong[d.weekday - 1]}, ${d.day} de ${_months[d.month - 1]}';
}

/// "07/12"
String dayShort(String key) {
  final d = dayFromKey(key);
  return '${_two(d.day)}/${_two(d.month)}';
}

/// "07/12 às 21:14"
String dateTimeLabel(DateTime t) =>
    '${_two(t.day)}/${_two(t.month)} às ${hhmm(t)}';

/// Segunda-feira da semana do dia [key].
String weekStart(String key) {
  final d = dayFromKey(key);
  return addDays(key, -(d.weekday - 1));
}

String _two(int n) => n.toString().padLeft(2, '0');
