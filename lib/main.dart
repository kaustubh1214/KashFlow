import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'capture/capture_source.dart';
import 'capture/parser.dart';
import 'cloud/api.dart';
import 'cloud/backup.dart';
import 'data/tx_store.dart';
import 'ui/flow.dart';
import 'ui/glass.dart';
import 'ui/onboarding.dart';
import 'ui/shell.dart';
import 'ui/splash.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final (name, file) in [
      ('Anek Latin', 'AnekLatin-OFL'),
      ('Phosphor Icons', 'Phosphor-LICENSE'),
    ]) {
      yield LicenseEntryWithLineBreaks([
        name,
      ], await rootBundle.loadString('assets/fonts/$file.txt'));
    }
  });
  final state = AppState(
    store: SqfliteTxStore(),
    source: AndroidCaptureSource(),
    loadParser: () async => MessageParser(
      jsonDecode(await rootBundle.loadString('assets/rules/rules.json'))
          as Map<String, dynamic>,
    ),
  );
  runApp(
    KashFlowApp(
      state: state,
      backup: Backup(app: state, api: HttpApi()),
    ),
  );
}

class KashFlowApp extends StatelessWidget {
  const KashFlowApp({super.key, required this.state, required this.backup});

  final AppState state;
  final Backup backup;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'KashFlow',
    debugShowCheckedModeBanner: false,
    theme: kashTheme(),
    // Dark system icons, so they stay visible on the bright background.
    builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: FlowBackground(child: child!),
    ),
    home: _Root(state: state, backup: backup),
  );
}

class _Root extends StatefulWidget {
  const _Root({required this.state, required this.backup});

  final AppState state;
  final Backup backup;

  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  late final AppLifecycleListener _lifecycle;
  bool _ready = false;
  bool _splashDone = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    // Coming back from Android settings, or after paying in another app.
    _lifecycle = AppLifecycleListener(
      onResume: () async {
        if (!_ready) return;
        await widget.state.refresh();
        await widget.backup.run();
      },
    );
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      await widget.state.start();
      await widget.backup.start();
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.state,
    builder: (context, _) => AnimatedSwitcher(
      duration: motion(context, 700),
      switchInCurve: const Interval(0.4, 1, curve: Curves.easeOut),
      switchOutCurve: const Interval(0.5, 1, curve: Curves.easeOut),
      child: _failed
          ? const _StartError()
          : !_ready || !_splashDone
          ? SplashScreen(onDone: () => setState(() => _splashDone = true))
          : widget.state.showOnboarding
          ? OnboardingScreen(state: widget.state, backup: widget.backup)
          : Shell(state: widget.state, backup: widget.backup),
    ),
  );
}

class _StartError extends StatelessWidget {
  const _StartError();

  @override
  Widget build(BuildContext context) => CalmPage(
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Glass(
          child: Text(
            'KashFlow could not open its saved data. Close the app and open it '
            'again. Your payments have not been deleted.',
            style: type(17, height: 1.4),
          ),
        ),
      ),
    ),
  );
}
