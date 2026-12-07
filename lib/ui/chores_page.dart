import 'package:flutter/material.dart';

import '../core/model.dart';
import '../main.dart';

class ChoresPage extends StatelessWidget {
  const ChoresPage({super.key, required this.services});

  final Services services;

  @override
  Widget build(BuildContext context) {
    final store = services.store;
    return Scaffold(
      appBar: AppBar(title: const Text('Tarefas diárias')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, null),
        icon: const Icon(Icons.add),
        label: const Text('Nova tarefa'),
      ),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final chores = store.data.currentChores;
          return ReorderableListView.builder(
            padding: const EdgeInsets.only(bottom: 96),
            itemCount: chores.length,
            onReorder: (from, to) {
              final list = [...chores];
              if (to > from) to--;
              list.insert(to, list.removeAt(from));
              store.reorder(list);
            },
            itemBuilder: (context, i) {
              final c = chores[i];
              return ListTile(
                key: ValueKey(c.id),
                leading: Text(c.emoji, style: const TextStyle(fontSize: 24)),
                title: Text(c.name),
                subtitle: Text('Período inicial: ${c.period.label}'),
                onTap: () => _edit(context, c),
                trailing: const Icon(Icons.drag_handle),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _edit(BuildContext context, Chore? chore) async {
    final result = await showDialog<_EditResult>(
      context: context,
      builder: (_) => _ChoreDialog(chore: chore),
    );
    if (result == null) return;
    final store = services.store;
    if (result.archive && chore != null) {
      await store.archiveChore(chore);
    } else if (chore == null) {
      await store.addChore(result.name, result.emoji, result.period);
    } else {
      await store.updateChore(chore,
          name: result.name, emoji: result.emoji, period: result.period);
    }
  }
}

class _EditResult {
  _EditResult(this.name, this.emoji, this.period, {this.archive = false});
  final String name;
  final String emoji;
  final Period period;
  final bool archive;
}

class _ChoreDialog extends StatefulWidget {
  const _ChoreDialog({this.chore});

  final Chore? chore;

  @override
  State<_ChoreDialog> createState() => _ChoreDialogState();
}

class _ChoreDialogState extends State<_ChoreDialog> {
  late final _name = TextEditingController(text: widget.chore?.name ?? '');
  late String _emoji = widget.chore?.emoji ?? '✅';
  late Period _period = widget.chore?.period ?? Period.tarde;

  static const _emojis = [
    '✅', '🍽️', '🥣', '🧺', '👕', '🧦', '🐱', '🐟', '🗑️', '🧽',
    '🧹', '🛏️', '🪴', '🚿', '🧻', '🛒', '🍳', '🐶', '🪟', '🧴',
  ];

  @override
  Widget build(BuildContext context) {
    final editing = widget.chore != null;
    return AlertDialog(
      title: Text(editing ? 'Editar tarefa' : 'Nova tarefa'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _name,
              autofocus: !editing,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nome'),
            ),
            const SizedBox(height: 16),
            const Text('Ícone'),
            const SizedBox(height: 4),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final e in _emojis)
                  ChoiceChip(
                    label: Text(e, style: const TextStyle(fontSize: 18)),
                    selected: _emoji == e,
                    onSelected: (_) => setState(() => _emoji = e),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            const Text('Quando costuma ser (até o app aprender)'),
            const SizedBox(height: 8),
            SegmentedButton<Period>(
              segments: [
                for (final p in Period.values)
                  ButtonSegment(value: p, label: Text(p.label)),
              ],
              selected: {_period},
              onSelectionChanged: (s) => setState(() => _period = s.first),
            ),
          ],
        ),
      ),
      actions: [
        if (editing)
          TextButton(
            onPressed: () => Navigator.pop(
                context, _EditResult('', '', _period, archive: true)),
            child: Text('Remover',
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar')),
        FilledButton(
          onPressed: () {
            final name = _name.text.trim();
            if (name.isEmpty) return;
            Navigator.pop(context, _EditResult(name, _emoji, _period));
          },
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}
