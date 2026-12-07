// A API "legacy" dos plugins é a mais simples e estável para este uso.
// ignore_for_file: deprecated_member_use

/// Linux: ícone na bandeja do sistema com as pendências no menu (dá para
/// marcar direto por ali), janela que esconde em vez de fechar e início
/// automático junto com o computador.
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:tray_manager/legacy.dart';
import 'package:window_manager/legacy.dart';

import '../app/store.dart';
import '../core/messages.dart';

class LinuxShell with WindowListener {
  LinuxShell(this.store);

  final AppStore store;

  Future<void> init({required bool startHidden}) async {
    await windowManager.ensureInitialized();
    await windowManager.setPreventClose(true);
    windowManager.addListener(this);
    try {
      await trayManager.setIcon('assets/tray.png');
    } catch (e) {
      debugPrint('bandeja: $e');
    }
    await _refresh();
    store.addListener(_refresh);
    if (startHidden) {
      await windowManager.hide();
    } else {
      await showWindow();
    }
  }

  Future<void> showWindow() async {
    await windowManager.show();
    await windowManager.focus();
  }

  @override
  void onWindowClose() {
    // Fechar a janela só esconde: o app continua na bandeja lembrando você.
    windowManager.hide();
  }

  Future<void> _refresh() async {
    final day = store.today;
    final chores = store.data.choresOn(day);
    final entries = store.data.entriesOn(day);
    final pending = chores.where((c) => !entries.containsKey(c.id)).toList();
    final done = chores.length - pending.length;
    try {
      await trayManager.setToolTip(pending.isEmpty
          ? 'Tarefas de Casa: dia 100%! 🏆'
          : 'Tarefas de Casa: ${pending.length} pendente${pending.length == 1 ? '' : 's'}');
      await trayManager.setContextMenu(Menu(items: [
        MenuItem(
          label: progressHeadline(done, chores.length, pending.length),
          disabled: true,
        ),
        MenuItem(label: '$done de ${chores.length} feitas hoje', disabled: true),
        MenuItem.separator(),
        for (final c in pending)
          MenuItem(
            label: '✓  ${c.emoji} ${c.name}',
            onClick: (_) => store.markDone(c.id),
          ),
        if (pending.isNotEmpty) MenuItem.separator(),
        MenuItem(label: 'Abrir Tarefas de Casa', onClick: (_) => showWindow()),
        MenuItem(label: 'Sair', onClick: (_) => _quit()),
      ]));
    } catch (e) {
      debugPrint('bandeja menu: $e');
    }
  }

  Future<void> _quit() async {
    await trayManager.destroy();
    await windowManager.setPreventClose(false);
    await windowManager.destroy();
    exit(0);
  }
}

/// Início automático junto com a sessão (padrão XDG).
File _autostartFile() {
  final home = Platform.environment['HOME'] ?? '';
  final base = Platform.environment['XDG_CONFIG_HOME'] ?? '$home/.config';
  return File('$base/autostart/tarefas-casa.desktop');
}

bool autostartEnabled() => _autostartFile().existsSync();

Future<void> setAutostart(bool on) async {
  final f = _autostartFile();
  if (!on) {
    if (await f.exists()) await f.delete();
    return;
  }
  // Se rodando de um AppImage, aponta para ele (o caminho interno muda).
  final exe = Platform.environment['APPIMAGE'] ?? Platform.resolvedExecutable;
  await f.parent.create(recursive: true);
  await f.writeAsString('''[Desktop Entry]
Type=Application
Name=Tarefas de Casa
Comment=Lembrete e registro das tarefas de casa
Exec="$exe" --hidden
Icon=tarefas-casa
X-GNOME-Autostart-enabled=true
''');
}
