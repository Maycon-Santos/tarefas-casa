/// Estatísticas do histórico.
library;

import 'day.dart';
import 'model.dart';

enum CellStatus { done, skipped, missed, pending, inactive }

CellStatus cellStatus(SharedData data, Chore c, String day, String today) {
  if (!c.activeOn(day)) return CellStatus.inactive;
  final e = data.entryFor(c.id, day);
  if (e != null) {
    return e.status == EntryStatus.done ? CellStatus.done : CellStatus.skipped;
  }
  return day.compareTo(today) < 0 ? CellStatus.missed : CellStatus.pending;
}

class RangeStats {
  RangeStats(this.done, this.skipped, this.missed);
  final int done;
  final int skipped;
  final int missed;

  /// % feitas entre as que eram para fazer (puladas não contam contra).
  double get rate => done + missed == 0 ? 0 : done / (done + missed);
}

/// Estatística dos [days] dias até ontem, mais hoje se já estiver fechado.
RangeStats rangeStats(SharedData data, String today, int days) {
  var done = 0, skipped = 0, missed = 0;
  for (var i = 0; i < days; i++) {
    final day = addDays(today, -i);
    for (final c in data.choresOn(day)) {
      switch (cellStatus(data, c, day, today)) {
        case CellStatus.done:
          done++;
        case CellStatus.skipped:
          skipped++;
        case CellStatus.missed:
          missed++;
        case CellStatus.pending:
        case CellStatus.inactive:
          break;
      }
    }
  }
  return RangeStats(done, skipped, missed);
}

/// Dia "fechado": nenhuma tarefa esquecida/pendente.
bool dayClosed(SharedData data, String day, String today) {
  final chores = data.choresOn(day);
  if (chores.isEmpty) return false;
  return chores.every((c) {
    final s = cellStatus(data, c, day, today);
    return s == CellStatus.done || s == CellStatus.skipped;
  });
}

/// Sequência de dias fechados, contando de ontem para trás (e hoje, se já
/// estiver fechado).
int currentStreak(SharedData data, String today) {
  var streak = dayClosed(data, today, today) ? 1 : 0;
  var day = addDays(today, -1);
  for (var i = 0; i < 365; i++) {
    if (!dayClosed(data, day, today)) break;
    streak++;
    day = addDays(day, -1);
  }
  return streak;
}

int bestStreak(SharedData data, String today, {int days = 365}) {
  var best = 0, cur = 0;
  for (var i = days; i >= 0; i--) {
    final day = addDays(today, -i);
    if (dayClosed(data, day, today)) {
      cur++;
      if (cur > best) best = cur;
    } else if (day != today) {
      cur = 0;
    }
  }
  return best;
}

class ChoreForgotten {
  ChoreForgotten(this.chore, this.missed, this.done);
  final Chore chore;
  final int missed;
  final int done;
}

/// Ranking das tarefas mais esquecidas nos últimos [days] dias.
List<ChoreForgotten> mostForgotten(SharedData data, String today,
    {int days = 30}) {
  final out = <ChoreForgotten>[];
  for (final c in data.currentChores) {
    var missed = 0, done = 0;
    for (var i = 1; i <= days; i++) {
      final s = cellStatus(data, c, addDays(today, -i), today);
      if (s == CellStatus.missed) missed++;
      if (s == CellStatus.done) done++;
    }
    out.add(ChoreForgotten(c, missed, done));
  }
  out.sort((a, b) => b.missed.compareTo(a.missed));
  return out;
}
