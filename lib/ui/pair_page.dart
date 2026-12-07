import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../app/store.dart';
import '../main.dart';

/// Pareamento: um aparelho mostra o QR code (normalmente o PC), o outro
/// escaneia (o celular). Só precisa ser feito uma vez.
class PairPage extends StatelessWidget {
  const PairPage({super.key, required this.services});

  final Services services;

  @override
  Widget build(BuildContext context) {
    final canScan = Platform.isAndroid;
    return DefaultTabController(
      length: canScan ? 2 : 1,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Parear aparelho'),
          bottom: canScan
              ? const TabBar(tabs: [
                  Tab(icon: Icon(Icons.qr_code_scanner), text: 'Escanear'),
                  Tab(icon: Icon(Icons.qr_code), text: 'Mostrar QR'),
                ])
              : null,
        ),
        body: canScan
            ? TabBarView(children: [
                _ScanView(services: services),
                _ShowView(services: services),
              ])
            : _ShowView(services: services),
      ),
    );
  }
}

class _ShowView extends StatefulWidget {
  const _ShowView({required this.services});

  final Services services;

  @override
  State<_ShowView> createState() => _ShowViewState();
}

class _ShowViewState extends State<_ShowView> {
  String? _link;
  StreamSubscription<Peer>? _sub;

  @override
  void initState() {
    super.initState();
    final sync = widget.services.sync;
    sync.beginPairing().then((l) {
      if (mounted) setState(() => _link = l);
    });
    _sub = sync.pairedEvents.stream.listen((p) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Pareado com ${p.name}! 🎉')));
      Navigator.pop(context);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    widget.services.sync.cancelPairing();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final link = _link;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Text(
          'No celular, abra Tarefas de Casa → Configurações → Parear novo '
          'aparelho → Escanear, e aponte para este código. Os dois precisam '
          'estar na mesma rede Wi-Fi.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        if (link == null)
          const Center(child: CircularProgressIndicator())
        else ...[
          Center(
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.all(16),
              child: QrImageView(data: link, size: 260),
            ),
          ),
          const SizedBox(height: 16),
          TextButton.icon(
            icon: const Icon(Icons.copy),
            label: const Text('Copiar código (se a câmera não funcionar)'),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: link));
              ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Código copiado')));
            },
          ),
          const SizedBox(height: 8),
          const Center(
            child: Text('Aguardando o outro aparelho…',
                style: TextStyle(fontStyle: FontStyle.italic)),
          ),
        ],
      ],
    );
  }
}

class _ScanView extends StatefulWidget {
  const _ScanView({required this.services});

  final Services services;

  @override
  State<_ScanView> createState() => _ScanViewState();
}

class _ScanViewState extends State<_ScanView> {
  bool _working = false;
  String? _error;

  Future<void> _pair(String link) async {
    if (_working) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final peer = await widget.services.sync.pairWithLink(link);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Pareado com ${peer.name}! 🎉')));
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _paste() async {
    final ctrl = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Colar código de pareamento'),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: const InputDecoration(hintText: 'tarefascasa://pair?...'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(context, ctrl.text),
              child: const Text('Parear')),
        ],
      ),
    );
    if (text != null && text.trim().isNotEmpty) await _pair(text);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: _working
              ? const Center(child: CircularProgressIndicator())
              : MobileScanner(
                  onDetect: (capture) {
                    for (final b in capture.barcodes) {
                      final v = b.rawValue;
                      if (v != null && v.startsWith('tarefascasa://')) {
                        _pair(v);
                        break;
                      }
                    }
                  },
                ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(_error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextButton.icon(
            icon: const Icon(Icons.paste),
            label: const Text('Colar código em vez de escanear'),
            onPressed: _working ? null : _paste,
          ),
        ),
      ],
    );
  }
}
