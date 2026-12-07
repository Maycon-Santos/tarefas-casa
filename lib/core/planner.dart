/// Calcula quais notificações devem disparar e quando. Puro (sem plugins),
/// para ser usado tanto no Android (agendamento) quanto no Linux (timer).
library;

import 'day.dart';
import 'learning.dart';
import 'messages.dart';
import 'model.dart';

enum NoticeKind { reminder, overdue, summary }

class Notice {
  Notice({
    required this.key,
    required this.kind,
    required this.when,
    required this.title,
    required this.body,
    this.choreId,
  });

  /// Identificador estável (dia + tipo + horário), usado para não repetir.
  final String key;
  final NoticeKind kind;
  final DateTime when;
  final String title;
  final String body;

  /// Preenchido quando a notificação é de uma única tarefa (permite o botão
  /// "Feito" direto na notificação).
  final String? choreId;
}

class PlanSettings {
  const PlanSettings({
    required this.quiet,
    required this.summaryClock,
    this.remindersOn = true,
    this.overdueOn = true,
    this.summaryOn = true,
  });

  final Quiet quiet;
  final int summaryClock;
  final bool remindersOn;
  final bool overdueOn;
  final bool summaryOn;
}

/// Agrupa tarefas que vencem em janelas de 15 min para não lotar de avisos.
const int slotMinutes = 15;

List<Notice> planDay(SharedData data, String day, PlanSettings s) {
  final chores = data.choresOn(day);
  final entries = data.entriesOn(day);
  final pending = chores.where((c) => !entries.containsKey(c.id)).toList();
  final out = <Notice>[];
  if (pending.isEmpty) return out;

  final reminders = <int, List<Chore>>{};
  final overdue = <int, List<Chore>>{};
  for (final c in pending) {
    final t = timingFor(data, c, day, s.quiet);
    reminders.putIfAbsent(_slot(t.typicalClock), () => []).add(c);
    overdue.putIfAbsent(_slot(t.overdueClock), () => []).add(c);
  }

  if (s.remindersOn) {
    reminders.forEach((slot, list) {
      out.add(Notice(
        key: '$day:r:$slot',
        kind: NoticeKind.reminder,
        when: timeInDay(day, clockToLogical(slot)),
        title: reminderTitle(list.length),
        body: _names(list),
        choreId: list.length == 1 ? list.first.id : null,
      ));
    });
  }
  if (s.overdueOn) {
    overdue.forEach((slot, list) {
      out.add(Notice(
        key: '$day:o:$slot',
        kind: NoticeKind.overdue,
        when: timeInDay(day, clockToLogical(slot)),
        title: overdueTitle(list.length),
        body: '${_names(list)} ainda pendente${list.length > 1 ? 's' : ''}',
        choreId: list.length == 1 ? list.first.id : null,
      ));
    });
  }
  if (s.summaryOn && !s.quiet.contains(s.summaryClock)) {
    out.add(Notice(
      key: '$day:s',
      kind: NoticeKind.summary,
      when: timeInDay(day, clockToLogical(s.summaryClock)),
      title: summaryTitle(pending.length, chores.length),
      body: 'Pendentes: ${_names(pending)}',
    ));
  }
  out.sort((a, b) => a.when.compareTo(b.when));
  return out;
}

int _slot(int clock) => clock - clock % slotMinutes;

String _names(List<Chore> l) =>
    l.map((c) => '${c.emoji} ${c.name}').join(', ');

/// Próxima tarefa pendente (a de horário típico mais cedo). Usada no widget.
Chore? nextPending(SharedData data, String day, Quiet quiet) {
  final entries = data.entriesOn(day);
  final pending =
      data.choresOn(day).where((c) => !entries.containsKey(c.id)).toList();
  if (pending.isEmpty) return null;
  pending.sort((a, b) => clockToLogical(timingFor(data, a, day, quiet).typicalClock)
      .compareTo(clockToLogical(timingFor(data, b, day, quiet).typicalClock)));
  return pending.first;
}
