/// Ações que rodam sem o app aberto (botão do widget e da notificação).
library;

import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../app/store.dart';
import 'home_widget_bridge.dart';
import 'notifications.dart';

Future<void> _markDoneInBackground(String choreId, String? day) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  final store = await AppStore.open();
  await store.markDone(choreId, day: day);
  await updateHomeWidget(store);
  try {
    final n = Notifier();
    await n.init(background: true);
    await n.reschedule(store);
  } catch (e) {
    debugPrint('reagendar em segundo plano: $e');
  }
}

/// Botão "✓" do widget da tela inicial.
@pragma('vm:entry-point')
Future<void> homeWidgetCallback(Uri? uri) async {
  if (uri == null || uri.host != 'done') return;
  final id = uri.queryParameters['id'];
  if (id == null) return;
  await _markDoneInBackground(id, uri.queryParameters['day']);
}

/// Botão "Feito" da notificação, com o app fechado.
@pragma('vm:entry-point')
void notificationBackgroundHandler(NotificationResponse r) {
  final p = parsePayload(r.payload);
  if (r.actionId == doneActionId && p != null) {
    _markDoneInBackground(p.$1, p.$2);
  }
}
