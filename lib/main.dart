import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'capture/capture_source.dart';
import 'capture/parser.dart';
import 'data/tx_store.dart';
import 'ui/glass.dart';
import 'ui/home.dart';
import 'ui/onboarding.dart';
import 'ui/splash.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    KashFlowApp(
      state: AppState(
        store: SqfliteTxStore(),
        source: AndroidCaptureSource(),
        loadParser: () async => MessageParser(
          jsonDecode(await rootBundle.loadString('assets/rules/rules.json'))
              as Map<String, dynamic>,
        ),
      ),
    ),
  );
}

class KashFlowApp extends StatelessWidget {
  const KashFlowApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'KashFlow',
    debugShowCheckedModeBanner: false,
    theme: kashTheme(),
    // Dark status bar icons, so they stay visible on the bright background.
    builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: child!,
    ),
    home: _Root(state: state),
  );
}

class _Root extends StatefulWidget {
  const _Root({required this.state});

  final AppState state;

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
      onResume: () {
        if (_ready) widget.state.refresh();
      },
    );
    _start();
  }

  Future<void> _start() async {
    try {
      await widget.state.start();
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
      duration: motion(context, 450),
      child: _failed
          ? const _StartError()
          : !_ready || !_splashDone
          ? SplashScreen(onDone: () => setState(() => _splashDone = true))
          : widget.state.showOnboarding
          ? OnboardingScreen(state: widget.state)
          : HomeScreen(state: widget.state),
    ),
  );
}

class _StartError extends StatelessWidget {
  const _StartError();

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: GlassBackground(
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Glass(
            child: Text(
              'KashFlow could not open its saved data. Close the app and open '
              'it again. Your payments have not been deleted.',
              style: TextStyle(fontSize: 16, height: 1.45),
            ),
          ),
        ),
      ),
    ),
  );
}
