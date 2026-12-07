import 'package:flutter/material.dart';

import '../core/day.dart';
import '../core/learning.dart';
import '../core/messages.dart';
import '../core/model.dart';
import '../main.dart';
import 'history_page.dart';
import 'settings_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.services});

  final Services services;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  /// 0 = hoje, -1 = ontem... (para corrigir algo que esqueceu de marcar).
  int _offset = 0;

  @override
  Widget build(BuildContext context) {
    final s = widget.services;
    return ListenableBuilder(
      listenable: Listenable.merge([s.store, s.sync]),
      builder: (context, _) {
        final store = s.store;
        final today = store.today;
        final day = addDays(today, _offset);
        final data = store.data;
        final chores = data.choresOn(day);
        final entries = data.entriesOn(day);
        final quiet = store.settings.quiet;
        final timings = {
          for (final c in chores) c.id: timingFor(data, c, today, quiet),
        };
        final pending = chores.where((c) => !entries.containsKey(c.id)).toList()
          ..sort((a, b) => clockToLogical(timings[a.id]!.typicalClock)
              .compareTo(clockToLogical(timings[b.id]!.typicalClock)));
        final finished = chores.where((c) => entries.containsKey(c.id)).toList()
          ..sort((a, b) => entries[b.id]!.at.compareTo(entries[a.id]!.at));
        final done = entries.values
            .where((e) => e.status == EntryStatus.done)
            .length;

        return Scaffold(
          appBar: AppBar(
            title: Text(_offset == 0
                ? 'Hoje'
                : _offset == -1
                    ? 'Ontem'
                    : dayShort(day)),
            actions: [
              _SyncButton(services: s),
              IconButton(
                tooltip: 'Histórico',
                icon: const Icon(Icons.calendar_month_outlined),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => HistoryPage(services: s)),
                ),
              ),
              IconButton(
                tooltip: 'Configurações',
                icon: const Icon(Icons.settings_outlined),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => SettingsPage(services: s)),
                ),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
            children: [
              _DayNav(
                label: dayLong(day),
                canBack: _offset > -7,
                canForward: _offset < 0,
                onBack: () => setState(() => _offset--),
                onForward: () => setState(() => _offset++),
              ),
              _ProgressCard(
                done: done,
                total: chores.length,
                pending: pending.length,
              ),
              if (pending.isNotEmpty) _header(context, 'Pendentes'),
              for (final c in pending)
                _ChoreTile(
                  chore: c,
                  subtitle: _pendingSubtitle(timings[c.id]!),
                  onDone: () => _markDone(c, day),
                  onSkip: () => _askSkip(c, day),
                ),
              if (finished.isNotEmpty) _header(context, 'Concluídas'),
              for (final c in finished)
                _ChoreTile(
                  chore: c,
                  entry: entries[c.id],
                  subtitle: _entrySubtitle(entries[c.id]!),
                  onUndo: () => store.undo(c.id, day: day),
                ),
              if (chores.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Text(
                    'Nenhuma tarefa. Adicione em Configurações → Tarefas.',
                    textAlign: TextAlign.center,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _header(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 18, 8, 6),
        child: Text(text,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(color: Theme.of(context).colorScheme.primary)),
      );

  String _pendingSubtitle(ChoreTiming t) {
    final at = hhmmFromClock(t.typicalClock);
    return t.learned ? 'Você costuma fazer por volta das $at' : 'Lembrete às $at';
  }

  String _entrySubtitle(Entry e) {
    if (e.status == EntryStatus.done) {
      return e.reason == retroReason
          ? 'Feita (marcada depois)'
          : 'Feita às ${hhmm(e.atTime)}';
    }
    return 'Pulada · ${skipReasons[e.reason] ?? 'sem motivo'}';
  }

  Future<void> _markDone(Chore c, String day) async {
    final store = widget.services.store;
    await store.markDone(c.id, day: day);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('${celebrate()}  ${c.name}'),
        duration: const Duration(seconds: 3),
        action: SnackBarAction(
          label: 'Desfazer',
          onPressed: () => store.undo(c.id, day: day),
        ),
      ));
  }

  Future<void> _askSkip(Chore c, String day) async {
    final reason = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('Pular "${c.name}"',
                  style: Theme.of(context).textTheme.titleMedium),
            ),
            for (final r in skipReasons.entries)
              ListTile(
                leading: Icon(switch (r.key) {
                  'vez_dela' => Icons.favorite_outline,
                  'nao_precisou' => Icons.check_circle_outline,
                  _ => Icons.schedule,
                }),
                title: Text(r.value),
                onTap: () => Navigator.pop(context, r.key),
              ),
          ],
        ),
      ),
    );
    if (reason != null) {
      await widget.services.store.skip(c.id, reason, day: day);
    }
  }
}

class _DayNav extends StatelessWidget {
  const _DayNav({
    required this.label,
    required this.canBack,
    required this.canForward,
    required this.onBack,
    required this.onForward,
  });

  final String label;
  final bool canBack, canForward;
  final VoidCallback onBack, onForward;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          tooltip: 'Dia anterior',
          onPressed: canBack ? onBack : null,
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: Text(label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge),
        ),
        IconButton(
          tooltip: 'Próximo dia',
          onPressed: canForward ? onForward : null,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard(
      {required this.done, required this.total, required this.pending});

  final int done, total, pending;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final closed = total - pending;
    final value = total == 0 ? 0.0 : closed / total;
    return Card(
      color: pending == 0 && total > 0 ? cs.primaryContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(progressHeadline(done, total, pending),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(value: value, minHeight: 10),
            ),
            const SizedBox(height: 8),
            Text('$done feitas · ${closed - done} puladas · $pending pendentes',
                style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _ChoreTile extends StatelessWidget {
  const _ChoreTile({
    required this.chore,
    required this.subtitle,
    this.entry,
    this.onDone,
    this.onSkip,
    this.onUndo,
  });

  final Chore chore;
  final Entry? entry;
  final String subtitle;
  final VoidCallback? onDone, onSkip, onUndo;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDone = entry?.status == EntryStatus.done;
    final isSkipped = entry?.status == EntryStatus.skipped;
    return Card(
      elevation: 0,
      color: entry == null
          ? cs.surfaceContainerHighest
          : cs.surfaceContainerLow,
      child: ListTile(
        contentPadding: const EdgeInsets.only(left: 16, right: 4),
        leading: Text(chore.emoji, style: const TextStyle(fontSize: 26)),
        title: Text(
          chore.name,
          style: TextStyle(
            decoration: isDone ? TextDecoration.lineThrough : null,
            color: entry != null ? cs.onSurfaceVariant : null,
          ),
        ),
        subtitle: Text(subtitle),
        onTap: onDone,
        onLongPress: onSkip,
        trailing: entry == null
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Pular',
                    icon: const Icon(Icons.redo),
                    onPressed: onSkip,
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Feita',
                    icon: const Icon(Icons.check),
                    onPressed: onDone,
                  ),
                ],
              )
            : IconButton(
                tooltip: 'Desfazer',
                icon: Icon(isSkipped ? Icons.redo : Icons.check_circle,
                    color: isSkipped ? cs.outline : cs.primary),
                onPressed: onUndo,
              ),
      ),
    );
  }
}

class _SyncButton extends StatelessWidget {
  const _SyncButton({required this.services});

  final Services services;

  @override
  Widget build(BuildContext context) {
    final sync = services.sync;
    final paired = services.store.settings.peers.isNotEmpty;
    final last = sync.lastSyncAt;
    final recent =
        last != null && DateTime.now().difference(last).inMinutes < 5;
    return IconButton(
      tooltip: paired
          ? '${sync.status}${last != null ? ' · ${hhmm(last)}' : ''}'
          : 'Nenhum aparelho pareado',
      icon: Icon(!paired
          ? Icons.sync_disabled
          : recent
              ? Icons.devices
              : Icons.sync),
      onPressed: () async {
        final messenger = ScaffoldMessenger.of(context);
        if (!paired) {
          messenger.showSnackBar(const SnackBar(
              content: Text(
                  'Pareie o PC e o celular em Configurações → Aparelhos')));
          return;
        }
        await sync.syncNow();
        messenger.showSnackBar(SnackBar(content: Text(sync.status)));
      },
    );
  }
}
