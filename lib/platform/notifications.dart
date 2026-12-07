/// Notificações.
///  - Android: os avisos de hoje e amanhã são agendados no sistema e
///    reagendados a cada mudança (marcou como feita = aviso cancelado).
///  - Linux: o app fica aberto na bandeja e um timer verifica a cada 30 s.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../app/store.dart';
import '../core/day.dart';
import '../core/planner.dart';
import 'background.dart';

const doneActionId = 'done';

String _payload(String choreId, String day) => '$choreId|$day';

(String, String?)? parsePayload(String? p) {
  if (p == null || p.isEmpty) return null;
  final parts = p.split('|');
  return (parts[0], parts.length > 1 ? parts[1] : null);
}

class Notifier {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  Timer? _linuxTimer;

  /// Chamado quando a pessoa toca na notificação ou no botão "Feito" com o
  /// app aberto.
  void Function(String? choreId, String? day, bool done)? onResponse;

  Future<void> init({bool background = false}) async {
    if (_ready) return;
    if (Platform.isAndroid) {
      tzdata.initializeTimeZones();
      try {
        final info = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(info.identifier));
      } catch (_) {
        tz.setLocalLocation(tz.getLocation('America/Sao_Paulo'));
      }
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        linux: LinuxInitializationSettings(defaultActionName: 'Abrir'),
      ),
      onDidReceiveNotificationResponse: background ? null : _onResponse,
      onDidReceiveBackgroundNotificationResponse:
          Platform.isAndroid ? notificationBackgroundHandler : null,
    );
    _ready = true;
  }

  Future<void> requestPermission() async {
    if (!Platform.isAndroid) return;
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  void _onResponse(NotificationResponse r) {
    final p = parsePayload(r.payload);
    onResponse?.call(p?.$1, p?.$2, r.actionId == doneActionId);
  }

  NotificationDetails _details(Notice n, String day) {
    final single = n.choreId != null;
    return NotificationDetails(
      android: AndroidNotificationDetails(
        'tarefas_${n.kind.name}',
        switch (n.kind) {
          NoticeKind.reminder => 'Lembretes',
          NoticeKind.overdue => 'Tarefas atrasadas',
          NoticeKind.summary => 'Resumo do dia',
        },
        channelDescription: 'Avisos das tarefas de casa',
        importance: Importance.high,
        priority: Priority.high,
        styleInformation: BigTextStyleInformation(n.body),
        actions: single
            ? const [
                AndroidNotificationAction(doneActionId, '✓ Feito',
                    cancelNotification: true),
              ]
            : null,
      ),
      linux: const LinuxNotificationDetails(),
    );
  }

  int _idFor(Notice n) => n.key.hashCode & 0x7fffffff;

  /// Android: refaz todos os agendamentos de hoje e amanhã.
  Future<void> reschedule(AppStore store) async {
    if (!Platform.isAndroid) return;
    await init(background: true);
    await _plugin.cancelAllPendingNotifications();
    final now = DateTime.now();
    final today = store.today;
    for (final day in [today, addDays(today, 1)]) {
      for (final n in planDay(store.data, day, store.settings.plan)) {
        if (!n.when.isAfter(now.add(const Duration(seconds: 30)))) continue;
        try {
          await _plugin.zonedSchedule(
            id: _idFor(n),
            scheduledDate: tz.TZDateTime.from(n.when, tz.local),
            notificationDetails: _details(n, day),
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            title: n.title,
            body: n.body,
            payload: n.choreId == null ? null : _payload(n.choreId!, day),
          );
        } catch (e) {
          debugPrint('agendar ${n.key}: $e');
        }
      }
    }
  }

  /// Linux: verifica periodicamente o que deve disparar agora.
  void startLinuxTicker(AppStore store) {
    _linuxTimer?.cancel();
    _linuxTimer =
        Timer.periodic(const Duration(seconds: 30), (_) => _tick(store));
    _tick(store);
  }

  Future<void> _tick(AppStore store) async {
    final now = DateTime.now();
    final day = store.today;
    for (final n in planDay(store.data, day, store.settings.plan)) {
      if (n.when.isAfter(now)) continue;
      // Só dispara avisos recentes (não despeja tudo ao ligar o PC à noite),
      // exceto o resumo do dia e atrasadas, que valem até o fim do silêncio.
      final age = now.difference(n.when);
      final maxAge = n.kind == NoticeKind.reminder
          ? const Duration(minutes: 20)
          : const Duration(hours: 3);
      if (age > maxAge) continue;
      if (store.settings.firedNotices.contains(n.key)) continue;
      if (store.settings.quiet.contains(now.hour * 60 + now.minute)) continue;
      await store.markNoticeFired(n.key);
      await _plugin.show(
        id: _idFor(n),
        title: n.title,
        body: n.body,
        notificationDetails: _details(n, day),
        payload: n.choreId == null ? null : _payload(n.choreId!, day),
      );
    }
  }

  /// Mostra um aviso imediato (ex.: teste nas configurações).
  Future<void> showNow(String title, String body) => _plugin.show(
        id: 1,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails('tarefas_teste', 'Teste'),
          linux: LinuxNotificationDetails(),
        ),
      );
}
