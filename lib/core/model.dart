/// Modelo de dados. Tudo que é sincronizado entre aparelhos tem um id único
/// e um carimbo `updatedAt`; na fusão vence a versão mais recente
/// (last-writer-wins). Assim nada duplica nem se perde, mesmo que os dois
/// aparelhos tenham mudado coisas enquanto estavam desconectados.
library;

enum Period { manha, tarde, noite }

extension PeriodInfo on Period {
  String get label => switch (this) {
        Period.manha => 'Manhã',
        Period.tarde => 'Tarde',
        Period.noite => 'Noite',
      };

  /// Horário inicial (minuto do relógio) antes de o app aprender o seu.
  int get defaultClockMinute => switch (this) {
        Period.manha => 9 * 60,
        Period.tarde => 15 * 60,
        Period.noite => 20 * 60,
      };
}

/// Vence quem tem `updatedAt` maior; empate decidido pelo id do aparelho.
bool _newer(int aAt, String aBy, int bAt, String bBy) =>
    aAt > bAt || (aAt == bAt && aBy.compareTo(bBy) > 0);

class Chore {
  Chore({
    required this.id,
    required this.name,
    required this.emoji,
    required this.period,
    required this.order,
    required this.createdDay,
    this.archivedDay,
    required this.updatedAt,
    required this.by,
  });

  final String id;
  String name;
  String emoji;
  Period period;
  int order;

  /// Primeiro dia em que a tarefa passa a contar.
  String createdDay;

  /// Se arquivada, a partir de que dia deixa de contar.
  String? archivedDay;
  int updatedAt;
  String by;

  bool activeOn(String day) =>
      createdDay.compareTo(day) <= 0 &&
      (archivedDay == null || archivedDay!.compareTo(day) > 0);

  bool isNewerThan(Chore o) => _newer(updatedAt, by, o.updatedAt, o.by);

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'emoji': emoji,
        'period': period.name,
        'order': order,
        'createdDay': createdDay,
        'archivedDay': archivedDay,
        'updatedAt': updatedAt,
        'by': by,
      };

  factory Chore.fromJson(Map<String, dynamic> j) => Chore(
        id: j['id'] as String,
        name: j['name'] as String,
        emoji: (j['emoji'] as String?) ?? '✅',
        period: Period.values.firstWhere(
          (p) => p.name == j['period'],
          orElse: () => Period.tarde,
        ),
        order: (j['order'] as num?)?.toInt() ?? 0,
        createdDay: j['createdDay'] as String,
        archivedDay: j['archivedDay'] as String?,
        updatedAt: (j['updatedAt'] as num).toInt(),
        by: (j['by'] as String?) ?? '',
      );
}

enum EntryStatus { done, skipped }

/// Motivo usado em "feita" marcada depois, num dia passado.
const retroReason = 'retro';

/// Motivos rápidos para pular uma tarefa.
const skipReasons = <String, String>{
  'vez_dela': 'Era a vez dela',
  'nao_precisou': 'Não precisou hoje',
  'amanha': 'Deixei para amanhã',
};

class Entry {
  Entry({
    required this.id,
    required this.choreId,
    required this.day,
    required this.status,
    this.reason,
    required this.at,
    this.deleted = false,
    required this.updatedAt,
    required this.by,
  });

  final String id;
  final String choreId;
  final String day;
  final EntryStatus status;
  final String? reason;

  /// Quando foi feita/pulada (ms desde epoch).
  final int at;

  /// "Desfazer" marca como apagada (em vez de remover), para a fusão
  /// propagar o desfazer para o outro aparelho.
  bool deleted;
  int updatedAt;
  String by;

  DateTime get atTime => DateTime.fromMillisecondsSinceEpoch(at);

  bool isNewerThan(Entry o) => _newer(updatedAt, by, o.updatedAt, o.by);

  Map<String, dynamic> toJson() => {
        'id': id,
        'choreId': choreId,
        'day': day,
        'status': status.name,
        'reason': reason,
        'at': at,
        'deleted': deleted,
        'updatedAt': updatedAt,
        'by': by,
      };

  factory Entry.fromJson(Map<String, dynamic> j) => Entry(
        id: j['id'] as String,
        choreId: j['choreId'] as String,
        day: j['day'] as String,
        status: j['status'] == 'skipped' ? EntryStatus.skipped : EntryStatus.done,
        reason: j['reason'] as String?,
        at: (j['at'] as num).toInt(),
        deleted: (j['deleted'] as bool?) ?? false,
        updatedAt: (j['updatedAt'] as num).toInt(),
        by: (j['by'] as String?) ?? '',
      );
}

/// Dados sincronizados: tarefas + registros.
class SharedData {
  SharedData({Map<String, Chore>? chores, Map<String, Entry>? entries})
      : chores = chores ?? {},
        entries = entries ?? {};

  final Map<String, Chore> chores;
  final Map<String, Entry> entries;

  /// Funde [other] em this. Retorna quantos itens mudaram.
  int merge(SharedData other) {
    var changed = 0;
    for (final c in other.chores.values) {
      final mine = chores[c.id];
      if (mine == null || c.isNewerThan(mine)) {
        chores[c.id] = Chore.fromJson(c.toJson());
        changed++;
      }
    }
    for (final e in other.entries.values) {
      final mine = entries[e.id];
      if (mine == null || e.isNewerThan(mine)) {
        entries[e.id] = Entry.fromJson(e.toJson());
        changed++;
      }
    }
    return changed;
  }

  Map<String, dynamic> toJson() => {
        'chores': chores.values.map((c) => c.toJson()).toList(),
        'entries': entries.values.map((e) => e.toJson()).toList(),
      };

  factory SharedData.fromJson(Map<String, dynamic> j) => SharedData(
        chores: {
          for (final c in (j['chores'] as List? ?? const []))
            (c as Map)['id'] as String:
                Chore.fromJson(Map<String, dynamic>.from(c)),
        },
        entries: {
          for (final e in (j['entries'] as List? ?? const []))
            (e as Map)['id'] as String:
                Entry.fromJson(Map<String, dynamic>.from(e)),
        },
      );

  /// Tarefas que contam no dia, na ordem definida.
  List<Chore> choresOn(String day) {
    final list = chores.values.where((c) => c.activeOn(day)).toList()
      ..sort((a, b) => a.order != b.order
          ? a.order.compareTo(b.order)
          : a.name.compareTo(b.name));
    return list;
  }

  /// Tarefas não arquivadas (para a tela de edição).
  List<Chore> get currentChores {
    final list = chores.values.where((c) => c.archivedDay == null).toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    return list;
  }

  /// Registro vigente de uma tarefa num dia (o mais recente não apagado).
  Entry? entryFor(String choreId, String day) {
    Entry? best;
    for (final e in entries.values) {
      if (e.deleted || e.choreId != choreId || e.day != day) continue;
      if (best == null || e.at > best.at) best = e;
    }
    return best;
  }

  /// Mapa choreId -> registro vigente, para um dia.
  Map<String, Entry> entriesOn(String day) {
    final m = <String, Entry>{};
    for (final e in entries.values) {
      if (e.deleted || e.day != day) continue;
      final cur = m[e.choreId];
      if (cur == null || e.at > cur.at) m[e.choreId] = e;
    }
    return m;
  }
}

/// Tarefas padrão. Os ids são fixos para que PC e celular, criados
/// separadamente, tenham as mesmas tarefas e a fusão não duplique nada.
List<Chore> defaultChores(String today, String deviceId) {
  const defs = <(String, String, String, Period)>[
    ('louca', 'Lavar a louça', '🍽️', Period.noite),
    ('guardar_louca', 'Guardar a louça seca', '🥣', Period.manha),
    ('roupa_lavar', 'Colocar roupa para lavar', '🧺', Period.manha),
    ('roupa_estender', 'Estender as roupas', '👕', Period.manha),
    ('roupa_recolher', 'Recolher as roupas', '🧦', Period.tarde),
    ('areia_gato', 'Trocar a areia do gato', '🐱', Period.manha),
    ('comida_gato', 'Comida e água do gato', '🐟', Period.manha),
    ('lixo', 'Tirar o lixo', '🗑️', Period.noite),
    ('fogao_pia', 'Limpar fogão e pia', '🧽', Period.noite),
    ('varrer', 'Varrer a casa', '🧹', Period.tarde),
    ('cama', 'Arrumar a cama', '🛏️', Period.manha),
    ('plantas', 'Regar as plantas', '🪴', Period.manha),
  ];
  var i = 0;
  return [
    for (final d in defs)
      Chore(
        id: d.$1,
        name: d.$2,
        emoji: d.$3,
        period: d.$4,
        order: i++,
        createdDay: today,
        // updatedAt 0: qualquer edição real vence o padrão.
        updatedAt: 0,
        by: '',
      ),
  ];
}
