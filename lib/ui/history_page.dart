import 'package:flutter/material.dart';

import '../core/day.dart';
import '../core/learning.dart';
import '../core/model.dart';
import '../core/stats.dart';
import '../main.dart';

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key, required this.services});

  final Services services;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Histórico'),
          bottom: const TabBar(tabs: [
            Tab(text: 'Semana'),
            Tab(text: 'Registro'),
            Tab(text: 'Estatísticas'),
          ]),
        ),
        body: ListenableBuilder(
          listenable: services.store,
          builder: (context, _) => TabBarView(children: [
            _WeekView(services: services),
            _LogView(services: services),
            _StatsView(services: services),
          ]),
        ),
      ),
    );
  }
}

// ---------------- Semana ----------------

class _WeekView extends StatefulWidget {
  const _WeekView({required this.services});

  final Services services;

  @override
  State<_WeekView> createState() => _WeekViewState();
}

class _WeekViewState extends State<_WeekView> {
  int _weeksBack = 0;

  @override
  Widget build(BuildContext context) {
    final store = widget.services.store;
    final today = store.today;
    final start = addDays(weekStart(today), -7 * _weeksBack);
    final days = [for (var i = 0; i < 7; i++) addDays(start, i)];
    final chores = store.data.currentChores;
    final cs = Theme.of(context).colorScheme;

    Widget cell(Chore c, String day) {
      final st = cellStatus(store.data, c, day, today);
      final (icon, color) = switch (st) {
        CellStatus.done => (Icons.check_circle, cs.primary),
        CellStatus.skipped => (Icons.redo, cs.outline),
        CellStatus.missed => (Icons.close, cs.error),
        CellStatus.pending => (Icons.radio_button_unchecked, cs.outlineVariant),
        CellStatus.inactive => (Icons.remove, cs.outlineVariant),
      };
      final e = store.data.entryFor(c.id, day);
      return Tooltip(
        message: e == null
            ? (st == CellStatus.missed ? 'Esquecida' : '')
            : e.status == EntryStatus.done
                ? (e.reason == retroReason
                    ? 'Feita (marcada depois)'
                    : 'Feita às ${hhmm(e.atTime)}')
                : 'Pulada: ${skipReasons[e.reason] ?? ''}',
        child: Icon(icon, size: 20, color: color),
      );
    }

    final rows = <TableRow>[
      TableRow(children: [
        const SizedBox(),
        for (final d in days)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: [
              Text(weekdayShort(d),
                  style: TextStyle(
                      fontWeight:
                          d == today ? FontWeight.bold : FontWeight.normal)),
              Text(dayShort(d).substring(0, 2),
                  style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
      ]),
      for (final c in chores)
        TableRow(children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('${c.emoji} ${c.name}',
                overflow: TextOverflow.ellipsis),
          ),
          for (final d in days)
            d.compareTo(today) > 0
                ? const SizedBox()
                : Center(child: cell(c, d)),
        ]),
    ];

    final stats = _weekStats(store.data, days, today);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Row(children: [
          IconButton(
            onPressed: () => setState(() => _weeksBack++),
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Text(
              _weeksBack == 0
                  ? 'Esta semana'
                  : '${dayShort(days.first)} a ${dayShort(days.last)}',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          IconButton(
            onPressed:
                _weeksBack > 0 ? () => setState(() => _weeksBack--) : null,
            icon: const Icon(Icons.chevron_right),
          ),
        ]),
        Text(
          '${stats.done} feitas · ${stats.skipped} puladas · ${stats.missed} esquecidas'
          '${stats.done + stats.missed > 0 ? ' · ${(stats.rate * 100).round()}%' : ''}',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        Table(
          columnWidths: const {0: FlexColumnWidth(3.2)},
          defaultColumnWidth: const FlexColumnWidth(1),
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: rows,
        ),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 16,
          children: [
            _legend(Icons.check_circle, cs.primary, 'Feita'),
            _legend(Icons.redo, cs.outline, 'Pulada'),
            _legend(Icons.close, cs.error, 'Esquecida'),
            _legend(Icons.radio_button_unchecked, cs.outlineVariant, 'Pendente'),
          ],
        ),
      ],
    );
  }

  Widget _legend(IconData i, Color c, String t) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [Icon(i, size: 16, color: c), const SizedBox(width: 4), Text(t)],
      );

  RangeStats _weekStats(SharedData data, List<String> days, String today) {
    var done = 0, skipped = 0, missed = 0;
    for (final d in days) {
      if (d.compareTo(today) > 0) continue;
      for (final c in data.choresOn(d)) {
        switch (cellStatus(data, c, d, today)) {
          case CellStatus.done:
            done++;
          case CellStatus.skipped:
            skipped++;
          case CellStatus.missed:
            missed++;
          default:
            break;
        }
      }
    }
    return RangeStats(done, skipped, missed);
  }
}

// ---------------- Registro (data e hora) ----------------

class _LogView extends StatelessWidget {
  const _LogView({required this.services});

  final Services services;

  @override
  Widget build(BuildContext context) {
    final data = services.store.data;
    final list = data.entries.values.where((e) => !e.deleted).toList()
      ..sort((a, b) => b.at.compareTo(a.at));
    if (list.isEmpty) {
      return const Center(child: Text('Nada registrado ainda.'));
    }
    final items = <Widget>[];
    String? lastDay;
    for (final e in list.take(500)) {
      if (e.day != lastDay) {
        lastDay = e.day;
        items.add(Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(dayLong(e.day),
              style: Theme.of(context).textTheme.titleSmall),
        ));
      }
      final c = data.chores[e.choreId];
      final done = e.status == EntryStatus.done;
      items.add(ListTile(
        dense: true,
        leading: Text(c?.emoji ?? '❔', style: const TextStyle(fontSize: 20)),
        title: Text(c?.name ?? 'Tarefa removida'),
        subtitle: Text(done
            ? (e.reason == retroReason
                ? 'Feita (marcada depois)'
                : 'Feita em ${dateTimeLabel(e.atTime)}')
            : 'Pulada em ${dateTimeLabel(e.atTime)} · ${skipReasons[e.reason] ?? ''}'),
        trailing: Icon(done ? Icons.check_circle : Icons.redo,
            color: done
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.outline),
      ));
    }
    return ListView(children: items);
  }
}

// ---------------- Estatísticas ----------------

class _StatsView extends StatelessWidget {
  const _StatsView({required this.services});

  final Services services;

  @override
  Widget build(BuildContext context) {
    final store = services.store;
    final data = store.data;
    final today = store.today;
    final week = rangeStats(data, today, 7);
    final month = rangeStats(data, today, 30);
    final streak = currentStreak(data, today);
    final best = bestStreak(data, today);
    final forgotten =
        mostForgotten(data, today).where((f) => f.missed > 0).take(5).toList();
    final quiet = store.settings.quiet;

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Row(children: [
          Expanded(child: _Tile('${(week.rate * 100).round()}%', 'feitas em 7 dias')),
          Expanded(child: _Tile('${(month.rate * 100).round()}%', 'feitas em 30 dias')),
        ]),
        Row(children: [
          Expanded(child: _Tile('$streak 🔥', 'dias seguidos fechados')),
          Expanded(child: _Tile('$best 🏆', 'melhor sequência')),
        ]),
        Row(children: [
          Expanded(child: _Tile('${month.done}', 'tarefas feitas no mês')),
          Expanded(child: _Tile('${month.skipped}', 'puladas no mês')),
        ]),
        const SizedBox(height: 8),
        const Padding(
          padding: EdgeInsets.all(8),
          child: Text('As puladas não contam contra a porcentagem.',
              style: TextStyle(fontStyle: FontStyle.italic)),
        ),
        _section(context, 'Mais esquecidas (30 dias)'),
        if (forgotten.isEmpty)
          const ListTile(title: Text('Nenhuma tarefa esquecida. Mandou bem! 🎉')),
        for (final f in forgotten)
          ListTile(
            leading: Text(f.chore.emoji, style: const TextStyle(fontSize: 22)),
            title: Text(f.chore.name),
            trailing: Text('${f.missed}×'),
            subtitle: Text('${f.done} vezes feita'),
          ),
        _section(context, 'Seus horários'),
        for (final c in data.currentChores)
          Builder(builder: (context) {
            final t = timingFor(data, c, today, quiet);
            return ListTile(
              dense: true,
              leading: Text(c.emoji, style: const TextStyle(fontSize: 20)),
              title: Text(c.name),
              trailing: Text(hhmmFromClock(t.typicalClock)),
              subtitle: Text(t.learned
                  ? 'Aprendido com ${t.samples} registros'
                  : 'Padrão (${c.period.label}). Aprende após $minSamples registros'),
            );
          }),
      ],
    );
  }

  Widget _section(BuildContext context, String t) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 20, 8, 4),
        child: Text(t, style: Theme.of(context).textTheme.titleMedium),
      );
}

class _Tile extends StatelessWidget {
  const _Tile(this.value, this.label);

  final String value, label;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, style: Theme.of(context).textTheme.headlineMedium),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
