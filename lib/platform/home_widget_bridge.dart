/// Envia o resumo do dia para o widget da tela inicial (Android).
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../app/store.dart';
import '../core/day.dart';
import '../core/learning.dart';
import '../core/messages.dart';
import '../core/planner.dart';

/// Nome da classe Kotlin do widget (android/app/src/main/kotlin/...).
const androidWidgetName = 'TarefasWidgetProvider';

Future<void> updateHomeWidget(AppStore store) async {
  if (!Platform.isAndroid) return;
  try {
    final day = store.today;
    final data = store.data;
    final chores = data.choresOn(day);
    final entries = data.entriesOn(day);
    final pending = chores.where((c) => !entries.containsKey(c.id)).toList();
    final quiet = store.settings.quiet;
    pending.sort((a, b) => clockToLogical(timingFor(data, a, day, quiet).typicalClock)
        .compareTo(clockToLogical(timingFor(data, b, day, quiet).typicalClock)));
    final next = nextPending(data, day, quiet);
    final done = chores.length - pending.length;

    await HomeWidget.saveWidgetData<String>('day', day);
    await HomeWidget.saveWidgetData<String>(
        'headline', progressHeadline(done, chores.length, pending.length));
    await HomeWidget.saveWidgetData<String>('progress', '$done/${chores.length}');
    await HomeWidget.saveWidgetData<String>('done', '$done');
    await HomeWidget.saveWidgetData<String>('total', '${chores.length}');
    await HomeWidget.saveWidgetData<String>('next_id', next?.id ?? '');
    await HomeWidget.saveWidgetData<String>(
        'next_name', next == null ? '' : '${next.emoji} ${next.name}');
    await HomeWidget.saveWidgetData<String>(
      'others',
      pending
          .where((c) => c.id != next?.id)
          .take(6)
          .map((c) => '${c.emoji} ${c.name}')
          .join('\n'),
    );
    await HomeWidget.updateWidget(androidName: androidWidgetName);
  } catch (e) {
    debugPrint('widget: $e');
  }
}
