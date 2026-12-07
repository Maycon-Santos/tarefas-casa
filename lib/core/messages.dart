/// Textos motivacionais.
library;

import 'dart:math';

final _rnd = Random();

String _pick(List<String> l) => l[_rnd.nextInt(l.length)];

String reminderTitle(int count) => count == 1
    ? _pick(const [
        'Bora? 💪',
        'Hora de mandar ver! 🚀',
        'Mais uma pra conta ✅',
        'Partiu? Rapidinho! ⚡',
      ])
    : _pick([
        'Combo de $count tarefas 💪',
        '$count tarefas te esperando 🚀',
      ]);

String overdueTitle(int count) => count == 1
    ? _pick(const [
        'Ainda dá tempo! ⏰',
        'Não deixa escapar! 🎯',
        'Falta pouco pra fechar o dia ⏳',
      ])
    : 'Ainda dá tempo: $count tarefas ⏰';

String summaryTitle(int pending, int total) {
  final done = total - pending;
  if (pending == 0) return 'Dia 100%! 🏆';
  if (pending <= 2) return 'Faltam só $pending para fechar o dia 100%! 🔥';
  return 'Você já fez $done de $total hoje. Bora fechar? 💪';
}

String progressHeadline(int done, int total, int pending) {
  if (total == 0) return 'Nenhuma tarefa para hoje';
  if (pending == 0) {
    return _pickStable(done, const [
      'Dia 100%! Mandou muito 🏆',
      'Tudo feito! Pode descansar 🛋️',
      'Dia fechado com chave de ouro ✨',
    ]);
  }
  if (pending == 1) return 'Falta só 1 para fechar o dia 100%! 🔥';
  if (pending <= 3) return 'Faltam $pending para fechar o dia 100%! 💪';
  if (done == 0) return 'Bora começar o dia? 🚀';
  return '$done feitas, faltam $pending. Segue firme! 💪';
}

String celebrate() => _pick(const [
      'Boa! ✅',
      'Mandou bem! 💪',
      'Mais uma! 🎉',
      'Isso aí! 🚀',
      'Show! ⭐',
    ]);

String _pickStable(int seed, List<String> l) => l[seed % l.length];
