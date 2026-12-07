import 'dart:io';

import 'package:flutter/material.dart';

import '../core/day.dart';
import '../main.dart';
import '../platform/linux_shell.dart';
import 'chores_page.dart';
import 'pair_page.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.services});

  final Services services;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _autostart = Platform.isLinux && autostartEnabled();

  @override
  Widget build(BuildContext context) {
    final s = widget.services;
    return Scaffold(
      appBar: AppBar(title: const Text('Configurações')),
      body: ListenableBuilder(
        listenable: Listenable.merge([s.store, s.sync]),
        builder: (context, _) {
          final st = s.store.settings;
          return ListView(
            children: [
              _section(context, 'Tarefas'),
              ListTile(
                leading: const Icon(Icons.checklist),
                title: const Text('Editar tarefas'),
                subtitle: Text('${s.store.data.currentChores.length} tarefas diárias'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => ChoresPage(services: s)),
                ),
              ),
              _section(context, 'Lembretes'),
              SwitchListTile(
                secondary: const Icon(Icons.notifications_outlined),
                title: const Text('Lembrar no meu horário'),
                subtitle: const Text(
                    'Aprende quando você costuma fazer cada tarefa'),
                value: st.remindersOn,
                onChanged: (v) =>
                    s.store.updateSettings((x) => x.remindersOn = v),
              ),
              SwitchListTile(
                secondary: const Icon(Icons.alarm),
                title: const Text('Avisar tarefas atrasadas'),
                value: st.overdueOn,
                onChanged: (v) => s.store.updateSettings((x) => x.overdueOn = v),
              ),
              SwitchListTile(
                secondary: const Icon(Icons.summarize_outlined),
                title: const Text('Resumo do fim do dia'),
                value: st.summaryOn,
                onChanged: (v) => s.store.updateSettings((x) => x.summaryOn = v),
              ),
              ListTile(
                leading: const SizedBox(),
                title: const Text('Horário do resumo'),
                trailing: Text(hhmmFromClock(st.summaryClock)),
                enabled: st.summaryOn,
                onTap: () => _pickTime(st.summaryClock,
                    (m) => s.store.updateSettings((x) => x.summaryClock = m)),
              ),
              ListTile(
                leading: const Icon(Icons.bedtime_outlined),
                title: const Text('Silêncio (sem notificações)'),
                subtitle: Text(
                    'Das ${hhmmFromClock(st.quietStart)} às ${hhmmFromClock(st.quietEnd)}'),
                onTap: () async {
                  await _pickTime(st.quietStart,
                      (m) => s.store.updateSettings((x) => x.quietStart = m),
                      help: 'Início do silêncio');
                  if (!mounted) return;
                  await _pickTime(st.quietEnd,
                      (m) => s.store.updateSettings((x) => x.quietEnd = m),
                      help: 'Fim do silêncio');
                },
              ),
              ListTile(
                leading: const Icon(Icons.campaign_outlined),
                title: const Text('Testar notificação'),
                onTap: () async {
                  await s.notifier.requestPermission();
                  await s.notifier.showNow(
                      'Tudo certo! 💪', 'É assim que vou te lembrar das tarefas.');
                },
              ),
              if (Platform.isLinux)
                SwitchListTile(
                  secondary: const Icon(Icons.power_settings_new),
                  title: const Text('Abrir junto com o computador'),
                  subtitle: const Text('Inicia escondido, só na bandeja'),
                  value: _autostart,
                  onChanged: (v) async {
                    await setAutostart(v);
                    setState(() => _autostart = v);
                  },
                ),
              _section(context, 'Aparelhos (sincronização na rede de casa)'),
              ListTile(
                leading: const Icon(Icons.badge_outlined),
                title: const Text('Nome deste aparelho'),
                subtitle: Text(st.deviceName),
                onTap: _renameDevice,
              ),
              for (final p in st.peers)
                ListTile(
                  leading: Icon(p.name.toLowerCase().contains('pc')
                      ? Icons.computer
                      : Icons.smartphone),
                  title: Text(p.name),
                  subtitle: Text(p.lastSync == null
                      ? 'Ainda não sincronizou'
                      : 'Última sincronização: ${dateTimeLabel(DateTime.fromMillisecondsSinceEpoch(p.lastSync!))}'),
                  trailing: IconButton(
                    tooltip: 'Desparear',
                    icon: const Icon(Icons.link_off),
                    onPressed: () => _unpair(p.id, p.name),
                  ),
                ),
              ListTile(
                leading: const Icon(Icons.qr_code),
                title: const Text('Parear novo aparelho'),
                subtitle: const Text('PC mostra o QR code, celular escaneia'),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => PairPage(services: s)),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.sync),
                title: const Text('Sincronizar agora'),
                subtitle: Text(s.sync.status),
                onTap: () => s.sync.syncNow(),
              ),
              const SizedBox(height: 24),
            ],
          );
        },
      ),
    );
  }

  Widget _section(BuildContext context, String t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(t,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(color: Theme.of(context).colorScheme.primary)),
      );

  Future<void> _pickTime(int clock, void Function(int) onPick,
      {String? help}) async {
    final t = await showTimePicker(
      context: context,
      helpText: help,
      initialTime: TimeOfDay(hour: clock ~/ 60, minute: clock % 60),
    );
    if (t != null) onPick(t.hour * 60 + t.minute);
  }

  Future<void> _renameDevice() async {
    final s = widget.services;
    final ctrl = TextEditingController(text: s.store.settings.deviceName);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Nome deste aparelho'),
        content: TextField(controller: ctrl, autofocus: true),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(context, ctrl.text.trim()),
              child: const Text('Salvar')),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) {
      await s.store.updateSettings((x) => x.deviceName = name);
    }
  }

  Future<void> _unpair(String id, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Desparear $name?'),
        content: const Text(
            'Os dados que já estão aqui continuam. Só deixa de sincronizar.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Desparear')),
        ],
      ),
    );
    if (ok == true) await widget.services.store.removePeer(id);
  }
}
