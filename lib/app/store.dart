/// Estado do app + persistência em arquivo JSON local (nada vai para nuvem).
///
/// Dois arquivos:
///  - data.json  -> tarefas e registros (sincronizados entre aparelhos)
///  - local.json -> configurações e aparelhos pareados (só deste aparelho)
///
/// Antes de gravar, o arquivo em disco é relido e fundido. Assim, se o
/// widget ou a notificação (que rodam em segundo plano) gravaram algo, nada
/// é sobrescrito.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../core/day.dart';
import '../core/learning.dart';
import '../core/model.dart';
import '../core/planner.dart';

const _uuid = Uuid();

class Peer {
  Peer({
    required this.id,
    required this.name,
    required this.secret,
    this.host,
    this.port,
    this.lastSync,
  });

  final String id;
  String name;

  /// Segredo compartilhado (base64), combinado no pareamento por QR code.
  final String secret;
  String? host;
  int? port;
  int? lastSync;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'secret': secret,
        'host': host,
        'port': port,
        'lastSync': lastSync,
      };

  factory Peer.fromJson(Map<String, dynamic> j) => Peer(
        id: j['id'] as String,
        name: j['name'] as String,
        secret: j['secret'] as String,
        host: j['host'] as String?,
        port: (j['port'] as num?)?.toInt(),
        lastSync: (j['lastSync'] as num?)?.toInt(),
      );
}

class LocalSettings {
  LocalSettings({
    required this.deviceId,
    required this.deviceName,
    this.quietStart = 23 * 60,
    this.quietEnd = 7 * 60,
    this.summaryClock = 21 * 60 + 30,
    this.remindersOn = true,
    this.overdueOn = true,
    this.summaryOn = true,
    List<Peer>? peers,
    List<String>? firedNotices,
  })  : peers = peers ?? [],
        firedNotices = firedNotices ?? [];

  final String deviceId;
  String deviceName;
  int quietStart;
  int quietEnd;
  int summaryClock;
  bool remindersOn;
  bool overdueOn;
  bool summaryOn;
  final List<Peer> peers;

  /// Avisos já mostrados (Linux), para não repetir após reiniciar.
  List<String> firedNotices;

  Quiet get quiet => Quiet(quietStart, quietEnd);

  PlanSettings get plan => PlanSettings(
        quiet: quiet,
        summaryClock: summaryClock,
        remindersOn: remindersOn,
        overdueOn: overdueOn,
        summaryOn: summaryOn,
      );

  Map<String, dynamic> toJson() => {
        'deviceId': deviceId,
        'deviceName': deviceName,
        'quietStart': quietStart,
        'quietEnd': quietEnd,
        'summaryClock': summaryClock,
        'remindersOn': remindersOn,
        'overdueOn': overdueOn,
        'summaryOn': summaryOn,
        'peers': peers.map((p) => p.toJson()).toList(),
        'firedNotices': firedNotices,
      };

  factory LocalSettings.fromJson(Map<String, dynamic> j) => LocalSettings(
        deviceId: j['deviceId'] as String,
        deviceName: j['deviceName'] as String,
        quietStart: (j['quietStart'] as num?)?.toInt() ?? 23 * 60,
        quietEnd: (j['quietEnd'] as num?)?.toInt() ?? 7 * 60,
        summaryClock: (j['summaryClock'] as num?)?.toInt() ?? 21 * 60 + 30,
        remindersOn: (j['remindersOn'] as bool?) ?? true,
        overdueOn: (j['overdueOn'] as bool?) ?? true,
        summaryOn: (j['summaryOn'] as bool?) ?? true,
        peers: [
          for (final p in (j['peers'] as List? ?? const []))
            Peer.fromJson(Map<String, dynamic>.from(p as Map)),
        ],
        firedNotices: [
          for (final f in (j['firedNotices'] as List? ?? const [])) f as String,
        ],
      );
}

class AppStore extends ChangeNotifier {
  AppStore._(this._dir, this.data, this.settings);

  final Directory _dir;
  SharedData data;
  LocalSettings settings;
  Future<void> _saving = Future.value();

  File get _dataFile => File('${_dir.path}/data.json');
  File get _localFile => File('${_dir.path}/local.json');

  String get deviceId => settings.deviceId;
  String get today => dayKey(DateTime.now());

  static Future<AppStore> open() async {
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    final dataFile = File('${dir.path}/data.json');
    final localFile = File('${dir.path}/local.json');

    LocalSettings settings;
    final local = await _readJson(localFile);
    if (local != null) {
      settings = LocalSettings.fromJson(local);
    } else {
      settings = LocalSettings(
        deviceId: _uuid.v4(),
        deviceName: Platform.isAndroid ? 'Celular' : 'PC',
      );
    }

    final raw = await _readJson(dataFile);
    final data = raw != null ? SharedData.fromJson(raw) : SharedData();
    final store = AppStore._(dir, data, settings);
    if (data.chores.isEmpty) {
      for (final c in defaultChores(store.today, settings.deviceId)) {
        data.chores[c.id] = c;
      }
    }
    await store._persist();
    return store;
  }

  static Future<Map<String, dynamic>?> _readJson(File f) async {
    try {
      if (!await f.exists()) return null;
      final txt = await f.readAsString();
      if (txt.trim().isEmpty) return null;
      return Map<String, dynamic>.from(jsonDecode(txt) as Map);
    } catch (e) {
      debugPrint('Falha ao ler ${f.path}: $e');
      return null;
    }
  }

  static Future<void> _writeJson(File f, Object json) async {
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(json), flush: true);
    await tmp.rename(f.path);
  }

  /// Grava (fundindo antes com o que estiver no disco).
  Future<void> _persist() {
    _saving = _saving.then((_) async {
      final disk = await _readJson(_dataFile);
      if (disk != null) data.merge(SharedData.fromJson(disk));
      await _writeJson(_dataFile, data.toJson());
      await _writeJson(_localFile, settings.toJson());
    }).catchError((Object e) {
      debugPrint('Falha ao gravar: $e');
    });
    return _saving;
  }

  Future<void> _commit() async {
    await _persist();
    notifyListeners();
  }

  /// Relê o disco (ex.: ao voltar para o app depois de marcar no widget).
  Future<void> reload() async {
    final disk = await _readJson(_dataFile);
    if (disk != null && data.merge(SharedData.fromJson(disk)) > 0) {
      notifyListeners();
    }
  }

  /// Pede para as telas se redesenharem (ex.: virada do dia).
  void refresh() => notifyListeners();

  int get _now => DateTime.now().millisecondsSinceEpoch;

  // ---------- Registros ----------

  Future<void> markDone(String choreId, {String? day}) =>
      _setEntry(choreId, day ?? today, EntryStatus.done, null);

  Future<void> skip(String choreId, String reason, {String? day}) =>
      _setEntry(choreId, day ?? today, EntryStatus.skipped, reason);

  Future<void> _setEntry(
      String choreId, String day, EntryStatus status, String? reason) async {
    _clearDay(choreId, day);
    // Ao marcar um dia passado, registra a hora do fim daquele dia lógico
    // para não distorcer o aprendizado de horário.
    final isToday = day == today;
    final at = isToday ? _now : timeInDay(day, 1439).millisecondsSinceEpoch;
    final e = Entry(
      id: _uuid.v4(),
      choreId: choreId,
      day: day,
      status: status,
      // Registros retroativos de "feita" ficam fora do aprendizado.
      reason: !isToday && status == EntryStatus.done ? retroReason : reason,
      at: at,
      updatedAt: _now,
      by: deviceId,
    );
    data.entries[e.id] = e;
    await _commit();
  }

  /// Desfaz (volta a pendente).
  Future<void> undo(String choreId, {String? day}) async {
    _clearDay(choreId, day ?? today);
    await _commit();
  }

  void _clearDay(String choreId, String day) {
    for (final e in data.entries.values) {
      if (!e.deleted && e.choreId == choreId && e.day == day) {
        e.deleted = true;
        e.updatedAt = _now;
        e.by = deviceId;
      }
    }
  }

  // ---------- Tarefas ----------

  Future<void> addChore(String name, String emoji, Period period) async {
    final order = data.chores.values.fold<int>(
            -1, (m, c) => c.order > m ? c.order : m) +
        1;
    final c = Chore(
      id: _uuid.v4(),
      name: name,
      emoji: emoji,
      period: period,
      order: order,
      createdDay: today,
      updatedAt: _now,
      by: deviceId,
    );
    data.chores[c.id] = c;
    await _commit();
  }

  Future<void> updateChore(Chore c,
      {String? name, String? emoji, Period? period}) async {
    if (name != null) c.name = name;
    if (emoji != null) c.emoji = emoji;
    if (period != null) c.period = period;
    c.updatedAt = _now;
    c.by = deviceId;
    await _commit();
  }

  Future<void> archiveChore(Chore c) async {
    c.archivedDay = today;
    c.updatedAt = _now;
    c.by = deviceId;
    await _commit();
  }

  Future<void> reorder(List<Chore> ordered) async {
    for (var i = 0; i < ordered.length; i++) {
      final c = ordered[i];
      if (c.order != i) {
        c.order = i;
        c.updatedAt = _now;
        c.by = deviceId;
      }
    }
    await _commit();
  }

  // ---------- Sincronização ----------

  /// Funde dados vindos de outro aparelho.
  Future<int> mergeRemote(SharedData remote) async {
    final changed = data.merge(remote);
    if (changed > 0) {
      await _commit();
    }
    return changed;
  }

  Peer? peer(String id) {
    for (final p in settings.peers) {
      if (p.id == id) return p;
    }
    return null;
  }

  Future<void> upsertPeer(Peer p) async {
    settings.peers.removeWhere((x) => x.id == p.id);
    settings.peers.add(p);
    await _commit();
  }

  Future<void> removePeer(String id) async {
    settings.peers.removeWhere((x) => x.id == id);
    await _commit();
  }

  /// Atualiza dados do par sem notificar a interface a cada sync.
  Future<void> touchPeer(Peer p) => _persist();

  // ---------- Configurações ----------

  Future<void> updateSettings(void Function(LocalSettings s) fn) async {
    fn(settings);
    await _commit();
  }

  Future<void> markNoticeFired(String key) async {
    settings.firedNotices.add(key);
    // Guarda só os avisos dos últimos 2 dias.
    final keep = {today, addDays(today, -1)};
    settings.firedNotices =
        settings.firedNotices.where((k) => keep.contains(k.split(':').first)).toList();
    await _persist();
  }
}
