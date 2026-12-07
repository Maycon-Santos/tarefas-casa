/// Aprende em que horário você costuma fazer cada tarefa, a partir dos
/// registros de "feita" (tarefas puladas não contam).
library;

import 'day.dart';
import 'model.dart';

/// Quantos registros são necessários para confiar no horário aprendido.
const int minSamples = 3;

/// Janela de dias considerada (hábitos mudam; o recente pesa mais).
const int lookbackDays = 30;

class ChoreTiming {
  ChoreTiming({
    required this.typicalClock,
    required this.overdueClock,
    required this.samples,
  });

  /// Horário típico (minuto do relógio, 0..1439) — quando lembrar.
  final int typicalClock;

  /// A partir de quando a tarefa é considerada atrasada.
  final int overdueClock;

  /// Quantos registros embasam o horário (0 = ainda usando o padrão).
  final int samples;

  bool get learned => samples >= minSamples;
}

class Quiet {
  const Quiet(this.startClock, this.endClock);

  /// Início e fim do silêncio (minuto do relógio). Ex.: 23:00 -> 07:00.
  final int startClock;
  final int endClock;

  bool contains(int clock) => startClock > endClock
      ? clock >= startClock || clock < endClock
      : clock >= startClock && clock < endClock;

  /// Empurra um horário que cai no silêncio para a borda mais próxima
  /// fora dele (antes do início, se for à noite; depois do fim, de manhã).
  int clamp(int clock) {
    if (!contains(clock)) return clock;
    final lStart = clockToLogical(startClock);
    final l = clockToLogical(clock);
    // Se está "depois" do início no dia lógico, vai para antes do silêncio.
    return l >= lStart ? (startClock - 15 + 1440) % 1440 : endClock;
  }
}

ChoreTiming timingFor(
  SharedData data,
  Chore chore,
  String today,
  Quiet quiet,
) {
  final from = addDays(today, -lookbackDays);
  final samples = <int>[];
  for (final e in data.entries.values) {
    if (e.deleted || e.choreId != chore.id) continue;
    if (e.status != EntryStatus.done || e.reason == retroReason) continue;
    if (e.day.compareTo(from) < 0 || e.day.compareTo(today) > 0) continue;
    samples.add(minuteOfLogicalDay(e.atTime));
  }
  samples.sort();

  int typicalL;
  int overdueL;
  if (samples.length >= minSamples) {
    typicalL = _percentile(samples, 0.5);
    final p75 = _percentile(samples, 0.75);
    overdueL = _max(p75 + 60, typicalL + 90);
  } else {
    typicalL = clockToLogical(chore.period.defaultClockMinute);
    overdueL = typicalL + 180;
  }
  overdueL = overdueL.clamp(0, 1439);

  final typical = quiet.clamp(logicalToClock(typicalL));
  var overdue = quiet.clamp(logicalToClock(overdueL));
  if (clockToLogical(overdue) < clockToLogical(typical)) overdue = typical;
  return ChoreTiming(
    typicalClock: typical,
    overdueClock: overdue,
    samples: samples.length,
  );
}

int _percentile(List<int> sorted, double p) {
  final idx = ((sorted.length - 1) * p).round();
  return sorted[idx];
}

int _max(int a, int b) => a > b ? a : b;
