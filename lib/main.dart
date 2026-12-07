import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:home_widget/home_widget.dart';

import 'app/store.dart';
import 'platform/background.dart';
import 'platform/home_widget_bridge.dart';
import 'platform/linux_shell.dart';
import 'platform/notifications.dart';
import 'sync/sync_service.dart';
import 'ui/home_page.dart';

/// Tudo que as telas precisam acessar.
class Services {
  Services(this.store, this.sync, this.notifier, this.shell);

  final AppStore store;
  final SyncService sync;
  final Notifier notifier;
  final LinuxShell? shell;

  Timer? _debounce;
  Timer? _dayTimer;
  late String _day = store.today;

  void start() {
    store.addListener(_onChanged);
    notifier.onResponse = (choreId, day, done) {
      if (done && choreId != null) {
        store.markDone(choreId, day: day);
      } else {
        shell?.showWindow();
      }
    };
    // Virada do dia (04:00): atualiza a tela, o widget e os avisos.
    _dayTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (store.today != _day) {
        _day = store.today;
        _refreshOutputs();
        store.refresh();
      }
    });
    _refreshOutputs();
  }

  void _onChanged() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), () {
      _refreshOutputs();
      sync.scheduleSync();
    });
  }

  void _refreshOutputs() {
    unawaited(notifier.reschedule(store));
    unawaited(updateHomeWidget(store));
  }

  /// Android: ao voltar para o app.
  Future<void> onResume() async {
    await store.reload();
    await sync.start(announceEvery: const Duration(seconds: 15));
    _refreshOutputs();
  }

  /// Android: ao sair do app (o sistema suspende a rede em segundo plano).
  Future<void> onPause() => sync.stop();

  void dispose() {
    _dayTimer?.cancel();
    _debounce?.cancel();
  }
}

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await AppStore.open();
  final sync = SyncService(store);
  final notifier = Notifier();
  try {
    await notifier.init();
  } catch (e) {
    debugPrint('notificações: $e');
  }

  LinuxShell? shell;
  if (Platform.isLinux) {
    shell = LinuxShell(store);
    await shell.init(startHidden: args.contains('--hidden'));
    notifier.startLinuxTicker(store);
  }
  if (Platform.isAndroid) {
    await HomeWidget.registerInteractivityCallback(homeWidgetCallback);
  }

  final services = Services(store, sync, notifier, shell)..start();
  await sync.start(
    announceEvery: Duration(seconds: Platform.isAndroid ? 15 : 30),
  );
  runApp(TarefasApp(services: services));

  if (Platform.isAndroid) {
    unawaited(notifier.requestPermission());
  }
}

class TarefasApp extends StatefulWidget {
  const TarefasApp({super.key, required this.services});

  final Services services;

  @override
  State<TarefasApp> createState() => _TarefasAppState();
}

class _TarefasAppState extends State<TarefasApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.services.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!Platform.isAndroid) return;
    if (state == AppLifecycleState.resumed) {
      widget.services.onResume();
    } else if (state == AppLifecycleState.paused) {
      widget.services.onPause();
    }
  }

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF2E9E8F);
    return MaterialApp(
      title: 'Tarefas de Casa',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme:
            ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark),
        useMaterial3: true,
      ),
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: HomePage(services: widget.services),
    );
  }
}
