import 'package:flutter_test/flutter_test.dart';
import 'package:tarefas_casa/core/day.dart';
import 'package:tarefas_casa/core/learning.dart';
import 'package:tarefas_casa/core/model.dart';
import 'package:tarefas_casa/core/planner.dart';
import 'package:tarefas_casa/core/stats.dart';
import 'package:tarefas_casa/sync/crypto.dart' as crypto;

Entry _entry(String id, String chore, DateTime at,
        {EntryStatus status = EntryStatus.done,
        int? updatedAt,
        String by = 'a',
        String? reason}) =>
    Entry(
      id: id,
      choreId: chore,
      day: dayKey(at),
      status: status,
      reason: reason,
      at: at.millisecondsSinceEpoch,
      updatedAt: updatedAt ?? at.millisecondsSinceEpoch,
      by: by,
    );

SharedData _withDefaults(String today) {
  final d = SharedData();
  for (final c in defaultChores(today, 'dev')) {
    d.chores[c.id] = c;
  }
  return d;
}

void main() {
  const quiet = Quiet(23 * 60, 7 * 60);

  group('dia lógico', () {
    test('antes das 04:00 conta para o dia anterior', () {
      expect(dayKey(DateTime(2026, 12, 8, 0, 30)), '2026-12-07');
      expect(dayKey(DateTime(2026, 12, 8, 3, 59)), '2026-12-07');
      expect(dayKey(DateTime(2026, 12, 8, 4, 0)), '2026-12-08');
    });

    test('addDays atravessa meses e anos', () {
      expect(addDays('2026-12-31', 1), '2027-01-01');
      expect(addDays('2026-03-01', -1), '2026-02-28');
    });

    test('semana começa na segunda', () {
      expect(weekStart('2026-12-07'), '2026-12-07'); // segunda
      expect(weekStart('2026-12-13'), '2026-12-07'); // domingo
    });
  });

  group('fusão (sync)', () {
    test('une registros dos dois aparelhos sem duplicar', () {
      final a = _withDefaults('2026-12-07');
      final b = _withDefaults('2026-12-07');
      a.entries['1'] = _entry('1', 'louca', DateTime(2026, 12, 7, 21));
      b.entries['2'] = _entry('2', 'lixo', DateTime(2026, 12, 7, 22), by: 'b');

      expect(a.merge(b), 1);
      expect(b.merge(a), 1);
      expect(a.entries.length, 2);
      expect(b.entries.length, 2);
      // Fundir de novo não muda nada (idempotente).
      expect(a.merge(b), 0);
      // Tarefas padrão têm ids fixos: nada duplica.
      expect(a.chores.length, defaultChores('x', 'y').length);
    });

    test('desfazer em um aparelho propaga para o outro', () {
      final a = SharedData();
      final b = SharedData();
      final e = _entry('1', 'louca', DateTime(2026, 12, 7, 21), updatedAt: 100);
      a.entries['1'] = e;
      b.merge(a);
      a.entries['1']!
        ..deleted = true
        ..updatedAt = 200;
      b.merge(a);
      expect(b.entries['1']!.deleted, isTrue);
      expect(b.entryFor('louca', '2026-12-07'), isNull);
    });

    test('a versão mais recente vence', () {
      final a = SharedData();
      final b = SharedData();
      a.chores['c'] = Chore(
          id: 'c', name: 'Velho', emoji: 'x', period: Period.manha,
          order: 0, createdDay: '2026-12-01', updatedAt: 10, by: 'a');
      b.chores['c'] = Chore(
          id: 'c', name: 'Novo', emoji: 'x', period: Period.manha,
          order: 0, createdDay: '2026-12-01', updatedAt: 20, by: 'b');
      a.merge(b);
      b.merge(a);
      expect(a.chores['c']!.name, 'Novo');
      expect(b.chores['c']!.name, 'Novo');
    });

    test('serialização ida e volta', () {
      final a = _withDefaults('2026-12-07');
      a.entries['1'] = _entry('1', 'louca', DateTime(2026, 12, 7, 21),
          status: EntryStatus.skipped, reason: 'vez_dela');
      final b = SharedData.fromJson(a.toJson());
      expect(b.entries['1']!.status, EntryStatus.skipped);
      expect(b.entries['1']!.reason, 'vez_dela');
      expect(b.chores.length, a.chores.length);
    });
  });

  group('aprendizado de horário', () {
    test('usa o padrão do período antes de ter registros', () {
      final d = _withDefaults('2026-12-07');
      final t = timingFor(d, d.chores['louca']!, '2026-12-07', quiet);
      expect(t.learned, isFalse);
      expect(t.typicalClock, 20 * 60);
    });

    test('aprende a mediana dos horários em que foi feita', () {
      final d = _withDefaults('2026-12-07');
      final times = [21 * 60 + 10, 21 * 60 + 30, 21 * 60 + 50, 22 * 60 + 40];
      for (var i = 0; i < times.length; i++) {
        final at = DateTime(2026, 12, 1 + i, times[i] ~/ 60, times[i] % 60);
        d.entries['$i'] = _entry('$i', 'louca', at);
      }
      final t = timingFor(d, d.chores['louca']!, '2026-12-07', quiet);
      expect(t.learned, isTrue);
      expect(t.samples, 4);
      expect(t.typicalClock, 21 * 60 + 50);
      expect(t.overdueClock, greaterThan(t.typicalClock));
    });

    test('puladas e marcadas depois não entram no aprendizado', () {
      final d = _withDefaults('2026-12-07');
      for (var i = 0; i < 5; i++) {
        d.entries['s$i'] = _entry('s$i', 'louca', DateTime(2026, 12, 1 + i, 8),
            status: EntryStatus.skipped, reason: 'vez_dela');
        d.entries['r$i'] = _entry('r$i', 'louca', DateTime(2026, 12, 1 + i, 9),
            reason: retroReason);
      }
      final t = timingFor(d, d.chores['louca']!, '2026-12-07', quiet);
      expect(t.learned, isFalse);
    });

    test('tarefa feita depois da meia-noite conta como noite', () {
      final d = _withDefaults('2026-12-10');
      for (var i = 0; i < 3; i++) {
        d.entries['$i'] =
            _entry('$i', 'louca', DateTime(2026, 12, 2 + i, 0, 30));
      }
      final t = timingFor(d, d.chores['louca']!, '2026-12-10', quiet);
      // 00:30 cai no silêncio (23h–7h): o lembrete vai para antes dele.
      expect(t.typicalClock, 22 * 60 + 45);
    });
  });

  group('silêncio', () {
    test('identifica e ajusta horários no silêncio', () {
      expect(quiet.contains(23 * 60 + 30), isTrue);
      expect(quiet.contains(6 * 60), isTrue);
      expect(quiet.contains(7 * 60), isFalse);
      expect(quiet.clamp(6 * 60), 7 * 60); // madrugada -> 07:00
      expect(quiet.clamp(23 * 60 + 30), 22 * 60 + 45); // noite -> antes
      expect(quiet.clamp(12 * 60), 12 * 60);
    });
  });

  group('planejamento de avisos', () {
    test('agrupa tarefas do mesmo horário em um aviso', () {
      final d = _withDefaults('2026-12-07');
      final plan = planDay(
          d,
          '2026-12-07',
          const PlanSettings(quiet: quiet, summaryClock: 21 * 60 + 30));
      final reminders =
          plan.where((n) => n.kind == NoticeKind.reminder).toList();
      // 3 períodos padrão -> 3 lembretes agrupados.
      expect(reminders.length, 3);
      expect(plan.where((n) => n.kind == NoticeKind.summary).length, 1);
      for (final n in plan) {
        expect(quiet.contains(n.when.hour * 60 + n.when.minute), isFalse);
      }
    });

    test('nada é avisado se tudo foi feito ou pulado', () {
      final d = _withDefaults('2026-12-07');
      var i = 0;
      for (final c in d.chores.values) {
        d.entries['${i++}'] = _entry('$i', c.id, DateTime(2026, 12, 7, 10));
      }
      expect(
          planDay(d, '2026-12-07',
              const PlanSettings(quiet: quiet, summaryClock: 21 * 60 + 30)),
          isEmpty);
    });
  });

  group('estatísticas', () {
    test('puladas não contam contra e sequência de dias fechados', () {
      final d = SharedData();
      d.chores['a'] = Chore(
          id: 'a', name: 'A', emoji: 'a', period: Period.manha, order: 0,
          createdDay: '2026-12-01', updatedAt: 0, by: '');
      d.entries['1'] = _entry('1', 'a', DateTime(2026, 12, 4, 10));
      d.entries['2'] = _entry('2', 'a', DateTime(2026, 12, 5, 10),
          status: EntryStatus.skipped, reason: 'vez_dela');
      d.entries['3'] = _entry('3', 'a', DateTime(2026, 12, 6, 10));
      const today = '2026-12-07';
      expect(currentStreak(d, today), 3);
      final s = rangeStats(d, today, 7);
      expect(s.done, 2);
      expect(s.skipped, 1);
      expect(s.missed, 3); // dias 1, 2 e 3
      expect(mostForgotten(d, today).first.missed, 3);
    });
  });

  group('criptografia', () {
    test('abre com o mesmo segredo e recusa outro', () async {
      final secret = crypto.newSecret();
      final box = await crypto.seal(secret, {'oi': 'mundo'});
      expect((await crypto.open(secret, box))['oi'], 'mundo');
      await expectLater(
          crypto.open(crypto.newSecret(), box), throwsA(anything));
    });
  });
}
