/// Sincronização pela rede local, sem nuvem.
///
/// Como os aparelhos se encontram:
///  1. Cada aparelho anuncia "estou aqui" por broadcast UDP (porta 47822)
///     periodicamente e sempre que algo muda.
///  2. Quem ouve o anúncio de um aparelho PAREADO responde direto para ele
///     (unicast) e inicia a troca de dados por HTTP (porta 47821).
///  3. O último endereço conhecido de cada par é guardado e testado
///     diretamente, o que funciona mesmo se o roteador bloquear broadcast.
///
/// A troca é sempre completa e criptografada; a fusão é idempotente, então
/// sincronizar duas vezes não causa problema.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../app/store.dart';
import '../core/model.dart';
import 'crypto.dart' as crypto;

const int syncHttpPort = 47821;
const int syncUdpPort = 47822;
const String _appTag = 'tarefas-casa';

class SyncService extends ChangeNotifier {
  SyncService(this.store);

  final AppStore store;

  HttpServer? _server;
  RawDatagramSocket? _udp;
  Timer? _announceTimer;
  Timer? _debounce;
  bool _running = false;

  /// Pares com sincronização em andamento.
  final _busy = <String>{};

  /// Último momento em que tentamos cada par (evita repetição em rajada).
  final _lastAttempt = <String, DateTime>{};

  /// Segredo do pareamento em andamento (enquanto o QR está na tela).
  String? _pairingSecret;

  String status = 'Aguardando';
  DateTime? lastSyncAt;

  /// Notificado quando um novo aparelho termina o pareamento.
  final pairedEvents = StreamController<Peer>.broadcast();

  int get port => _server?.port ?? syncHttpPort;
  bool get running => _running;

  Future<void> start({Duration announceEvery = const Duration(seconds: 30)}) async {
    if (_running) return;
    _running = true;
    try {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, syncHttpPort,
          shared: false);
    } catch (_) {
      // Porta ocupada: usa qualquer uma (vai no anúncio e no QR).
      _server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    }
    _server!.listen(_handleHttp, onError: (Object e) => debugPrint('http: $e'));

    try {
      _udp = await RawDatagramSocket.bind(InternetAddress.anyIPv4, syncUdpPort,
          reuseAddress: true);
      _udp!.broadcastEnabled = true;
      _udp!.listen((ev) {
        if (ev == RawSocketEvent.read) {
          final d = _udp?.receive();
          if (d != null) _onDatagram(d);
        }
      });
    } catch (e) {
      debugPrint('udp: $e');
    }

    _announceTimer = Timer.periodic(announceEvery, (_) {
      announce();
      syncNow(quiet: true);
    });
    announce();
    unawaited(syncNow());
  }

  Future<void> stop() async {
    _running = false;
    _announceTimer?.cancel();
    _announceTimer = null;
    _udp?.close();
    _udp = null;
    await _server?.close(force: true);
    _server = null;
  }

  /// Agenda uma sincronização logo após mudanças locais.
  void scheduleSync() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () {
      announce();
      syncNow(quiet: true);
    });
  }

  // ---------------- Descoberta ----------------

  Map<String, dynamic> _hello({bool reply = false}) => {
        'app': _appTag,
        'v': 1,
        'id': store.deviceId,
        'port': port,
        'reply': reply,
      };

  Future<void> announce() async {
    final udp = _udp;
    if (udp == null) return;
    final msg = utf8.encode(jsonEncode(_hello()));
    final targets = <String>{'255.255.255.255', ...await _broadcastAddresses()};
    for (final t in targets) {
      try {
        udp.send(msg, InternetAddress(t), syncUdpPort);
      } catch (_) {}
    }
  }

  void _onDatagram(Datagram d) {
    Map<String, dynamic> m;
    try {
      m = Map<String, dynamic>.from(jsonDecode(utf8.decode(d.data)) as Map);
    } catch (_) {
      return;
    }
    if (m['app'] != _appTag) return;
    final id = m['id'] as String?;
    if (id == null || id == store.deviceId) return;
    final peer = store.peer(id);
    if (peer == null) return; // não pareado: ignora
    final host = d.address.address;
    final port = (m['port'] as num?)?.toInt() ?? syncHttpPort;
    peer.host = host;
    peer.port = port;

    if (m['reply'] != true) {
      // Responde direto, para o outro lado nos achar mesmo sem receber
      // broadcast (alguns celulares filtram broadcast).
      try {
        _udp?.send(utf8.encode(jsonEncode(_hello(reply: true))), d.address,
            syncUdpPort);
      } catch (_) {}
    }
    _maybeSync(peer, host, port);
  }

  void _maybeSync(Peer p, String host, int port) {
    final last = _lastAttempt[p.id];
    if (last != null &&
        DateTime.now().difference(last) < const Duration(seconds: 10)) {
      return;
    }
    unawaited(_syncWith(p, [host], port));
  }

  // ---------------- Sincronização ----------------

  Future<void> syncNow({bool quiet = false}) async {
    if (store.settings.peers.isEmpty) {
      _setStatus('Nenhum aparelho pareado');
      return;
    }
    if (!quiet) _setStatus('Procurando aparelhos…');
    final futures = <Future<bool>>[];
    for (final p in List.of(store.settings.peers)) {
      if (p.host != null) {
        futures.add(_syncWith(p, [p.host!], p.port ?? syncHttpPort));
      }
    }
    final results = await Future.wait(futures);
    if (!results.contains(true) && !quiet) {
      _setStatus('Nenhum aparelho encontrado na rede agora');
    }
  }

  Future<bool> _syncWith(Peer p, List<String> hosts, int port) async {
    if (_busy.contains(p.id)) return false;
    _busy.add(p.id);
    _lastAttempt[p.id] = DateTime.now();
    try {
      for (final host in hosts) {
        try {
          final body = await crypto.seal(p.secret, {
            'from': store.deviceId,
            'name': store.settings.deviceName,
            'data': store.data.toJson(),
          });
          final res = await _post(host, port, '/sync', body);
          final reply = await crypto.open(p.secret, res);
          final remote = SharedData.fromJson(
              Map<String, dynamic>.from(reply['data'] as Map));
          final changed = await store.mergeRemote(remote);
          p.host = host;
          p.port = port;
          p.lastSync = DateTime.now().millisecondsSinceEpoch;
          if (reply['name'] is String) p.name = reply['name'] as String;
          await store.touchPeer(p);
          lastSyncAt = DateTime.now();
          _setStatus(changed > 0
              ? 'Sincronizado com ${p.name} ($changed novidades)'
              : 'Sincronizado com ${p.name}');
          return true;
        } catch (e) {
          debugPrint('sync $host: $e');
        }
      }
      return false;
    } finally {
      _busy.remove(p.id);
    }
  }

  Future<List<int>> _post(String host, int port, String path, List<int> body,
      {String? deviceHeader}) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 3);
    try {
      final req = await client.post(host, port, path);
      req.headers.set('X-Device', deviceHeader ?? store.deviceId);
      req.headers.contentType = ContentType.binary;
      req.contentLength = body.length;
      req.add(body);
      final res = await req.close().timeout(const Duration(seconds: 15));
      final bytes = await res
          .fold<List<int>>(<int>[], (a, b) => a..addAll(b))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) {
        throw HttpException('HTTP ${res.statusCode}');
      }
      return bytes;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _handleHttp(HttpRequest req) async {
    try {
      final body = await req.fold<List<int>>(<int>[], (a, b) => a..addAll(b));
      final from = req.headers.value('X-Device') ?? '';
      final remoteHost = req.connectionInfo?.remoteAddress.address;
      if (req.method == 'POST' && req.uri.path == '/sync') {
        final p = store.peer(from);
        if (p == null) {
          await _deny(req);
          return;
        }
        final msg = await crypto.open(p.secret, body);
        final remote =
            SharedData.fromJson(Map<String, dynamic>.from(msg['data'] as Map));
        final changed = await store.mergeRemote(remote);
        p.host = remoteHost ?? p.host;
        p.lastSync = DateTime.now().millisecondsSinceEpoch;
        if (msg['name'] is String) p.name = msg['name'] as String;
        await store.touchPeer(p);
        lastSyncAt = DateTime.now();
        _setStatus(changed > 0
            ? 'Sincronizado com ${p.name} ($changed novidades)'
            : 'Sincronizado com ${p.name}');
        final out = await crypto.seal(p.secret, {
          'name': store.settings.deviceName,
          'data': store.data.toJson(),
        });
        req.response
          ..statusCode = 200
          ..headers.contentType = ContentType.binary
          ..add(out);
        await req.response.close();
        return;
      }
      if (req.method == 'POST' && req.uri.path == '/pair') {
        final secret = _pairingSecret;
        if (secret == null) {
          await _deny(req);
          return;
        }
        final msg = await crypto.open(secret, body);
        final peer = Peer(
          id: msg['id'] as String,
          name: (msg['name'] as String?) ?? 'Aparelho',
          secret: secret,
          host: remoteHost,
          port: (msg['port'] as num?)?.toInt(),
        );
        await store.upsertPeer(peer);
        _pairingSecret = null;
        pairedEvents.add(peer);
        final out = await crypto.seal(secret, {
          'id': store.deviceId,
          'name': store.settings.deviceName,
        });
        req.response
          ..statusCode = 200
          ..add(out);
        await req.response.close();
        _setStatus('Pareado com ${peer.name}');
        return;
      }
      req.response.statusCode = 404;
      await req.response.close();
    } catch (e) {
      debugPrint('http handler: $e');
      await _deny(req);
    }
  }

  Future<void> _deny(HttpRequest req) async {
    try {
      req.response.statusCode = 403;
      await req.response.close();
    } catch (_) {}
  }

  // ---------------- Pareamento ----------------

  /// Gera o link do QR code. Válido até [cancelPairing] ou até alguém parear.
  Future<String> beginPairing() async {
    _pairingSecret = crypto.newSecret();
    final ips = await localIPv4s();
    return Uri(
      scheme: 'tarefascasa',
      host: 'pair',
      queryParameters: {
        'id': store.deviceId,
        'n': store.settings.deviceName,
        'h': ips.join(','),
        'p': '$port',
        's': _pairingSecret!,
      },
    ).toString();
  }

  void cancelPairing() => _pairingSecret = null;

  /// Lado que escaneou o QR code.
  Future<Peer> pairWithLink(String link) async {
    final uri = Uri.parse(link.trim());
    if (uri.scheme != 'tarefascasa' || uri.host != 'pair') {
      throw const FormatException('Este QR code não é do Tarefas de Casa');
    }
    final q = uri.queryParameters;
    final secret = q['s']!;
    final id = q['id']!;
    final port = int.tryParse(q['p'] ?? '') ?? syncHttpPort;
    final hosts = (q['h'] ?? '').split(',').where((h) => h.isNotEmpty).toList();
    if (id == store.deviceId) {
      throw const FormatException('Este é o QR code deste mesmo aparelho');
    }
    Object? lastError;
    for (final host in hosts) {
      try {
        final body = await crypto.seal(secret, {
          'id': store.deviceId,
          'name': store.settings.deviceName,
          'port': this.port,
        });
        final res = await _post(host, port, '/pair', body);
        final reply = await crypto.open(secret, res);
        final peer = Peer(
          id: reply['id'] as String,
          name: (reply['name'] as String?) ?? q['n'] ?? 'Aparelho',
          secret: secret,
          host: host,
          port: port,
        );
        await store.upsertPeer(peer);
        _lastAttempt.remove(peer.id);
        await _syncWith(peer, [host], port);
        return peer;
      } catch (e) {
        lastError = e;
      }
    }
    throw Exception(
        'Não consegui falar com o outro aparelho. Os dois estão na mesma rede Wi-Fi? ($lastError)');
  }

  void _setStatus(String s) {
    status = s;
    notifyListeners();
  }

  @override
  void dispose() {
    stop();
    pairedEvents.close();
    super.dispose();
  }
}

Future<List<String>> localIPv4s() async {
  final out = <String>[];
  try {
    final ifs = await NetworkInterface.list(
        type: InternetAddressType.IPv4, includeLoopback: false);
    // Wi-Fi/ethernet primeiro; interfaces virtuais (docker, vpn) por último.
    ifs.sort((a, b) => _ifScore(a.name).compareTo(_ifScore(b.name)));
    for (final i in ifs) {
      for (final a in i.addresses) {
        if (!a.isLoopback && !a.isLinkLocal) out.add(a.address);
      }
    }
  } catch (_) {}
  return out;
}

int _ifScore(String name) {
  final n = name.toLowerCase();
  if (n.startsWith('wl') || n.startsWith('wlan') || n.startsWith('en') ||
      n.startsWith('eth')) {
    return 0;
  }
  if (n.startsWith('docker') || n.startsWith('br-') || n.startsWith('veth') ||
      n.startsWith('tun') || n.startsWith('tailscale') || n.startsWith('virbr')) {
    return 2;
  }
  return 1;
}

/// Endereços de broadcast das redes locais (assume /24, o comum em casa).
Future<List<String>> _broadcastAddresses() async {
  final ips = await localIPv4s();
  return [
    for (final ip in ips)
      '${ip.substring(0, ip.lastIndexOf('.'))}.255',
  ];
}
