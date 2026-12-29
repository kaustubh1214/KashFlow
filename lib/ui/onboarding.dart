import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import 'glass.dart';
import 'theme.dart';

/// Explains, then asks, one permission at a time. Every step can be skipped.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.state});

  final AppState state;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _step = 0;
  bool _busy = false;
  bool _smsRefused = false;
  bool _openedAccess = false;
  int? _found;

  AppState get _state => widget.state;

  Future<void> _run(Future<void> Function() work) async {
    setState(() => _busy = true);
    try {
      await work();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('That did not work. Please try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _allowSms() => _run(() async {
    if (!await _state.requestSms()) {
      _smsRefused = true;
      return;
    }
    _smsRefused = false;
    _found = await _state.importSms();
    _step = 2;
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    body: GlassBackground(
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: AnimatedSwitcher(
              duration: motion(context, 380),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: KeyedSubtree(
                key: ValueKey(_step),
                child: switch (_step) {
                  0 => _welcome(),
                  1 => _sms(),
                  _ => _apps(),
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _welcome() => _Panel(
    icon: Icons.auto_awesome_rounded,
    title: 'Stop typing your expenses',
    text:
        'When you pay by UPI, card or bank transfer, KashFlow adds it for '
        'you. You choose what it may read.',
    points: const [
      'Messages are read on your phone. This version has no internet access.',
      'OTPs and personal messages are never saved.',
      'KashFlow can\'t move money, and never asks for your UPI PIN or bank '
          'password.',
    ],
    actions: [
      FilledButton(
        onPressed: () => setState(() => _step = 1),
        child: const Text('Turn on automatic tracking'),
      ),
      TextButton(
        onPressed: _busy ? null : () => _run(_state.finishOnboarding),
        child: const Text('Not now'),
      ),
    ],
  );

  Widget _sms() => _Panel(
    icon: Icons.sms_rounded,
    title: 'Read your bank SMS',
    text:
        'Your bank texts you when money moves. KashFlow uses those messages, '
        'and can add your last 3 months right away.',
    points: const ['Only messages from businesses that mention an amount.'],
    notice: _smsRefused
        ? 'Android did not allow SMS. Open App settings, tap the three dots, '
              'choose "Allow restricted settings" if you see it, then allow '
              'SMS under Permissions and come back.'
        : null,
    actions: [
      FilledButton(
        onPressed: _busy ? null : _allowSms,
        child: Text(_busy ? 'Reading messages…' : 'Allow bank SMS'),
      ),
      if (_smsRefused)
        TextButton(
          onPressed: _state.source.openAppSettings,
          child: const Text('Open App settings'),
        ),
      TextButton(
        onPressed: _busy ? null : () => setState(() => _step = 2),
        child: const Text('Skip SMS'),
      ),
    ],
  );

  Widget _apps() => ListenableBuilder(
    listenable: _state,
    builder: (context, _) {
      final on = _state.status.notifications;
      final found = _found;
      return _Panel(
        icon: on ? Icons.check_circle_rounded : Icons.notifications_rounded,
        title: on ? 'UPI apps are connected' : 'Connect your UPI apps',
        text: on
            ? 'New payments from your UPI apps will appear by themselves.'
            : 'Payment notifications add names your bank leaves out, and catch '
                  'small payments your bank does not text about.',
        points: [
          if (found != null && found > 0)
            'Added $found ${found == 1 ? 'payment' : 'payments'} from your '
                'bank SMS.',
          if (!on)
            'Android shows a general warning. KashFlow only reads Google Pay, '
                'PhonePe, Paytm, BHIM and other payment apps.',
        ],
        notice: !on && _openedAccess
            ? 'If the switch was greyed out, open App settings, tap the three '
                  'dots and choose "Allow restricted settings". Then try again.'
            : null,
        actions: [
          if (!on)
            FilledButton(
              onPressed: () async {
                await _state.source.openNotificationAccess();
                if (mounted) setState(() => _openedAccess = true);
              },
              child: const Text('Open notification access'),
            ),
          if (!on && _openedAccess)
            TextButton(
              onPressed: _state.source.openAppSettings,
              child: const Text('Open App settings'),
            ),
          on
              ? FilledButton(
                  onPressed: _busy ? null : () => _run(_state.finishOnboarding),
                  child: const Text('See my spending'),
                )
              : TextButton(
                  onPressed: _busy ? null : () => _run(_state.finishOnboarding),
                  child: const Text('Skip for now'),
                ),
        ],
      );
    },
  );
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.icon,
    required this.title,
    required this.text,
    required this.points,
    required this.actions,
    this.notice,
  });

  final IconData icon;
  final String title;
  final String text;
  final List<String> points;
  final List<Widget> actions;
  final String? notice;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 460),
    child: Glass(
      blur: true,
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Icon(icon, size: 44, color: KashColors.green),
          ),
          const SizedBox(height: 20),
          Text(
            title,
            style: const TextStyle(
              fontSize: 28,
              height: 1.15,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.6,
            ),
          ),
          const SizedBox(height: 12),
          Text(text, style: const TextStyle(fontSize: 16, height: 1.45)),
          const SizedBox(height: 16),
          for (final p in points)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2, right: 10),
                    child: Icon(
                      Icons.check_rounded,
                      size: 18,
                      color: KashColors.green,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      p,
                      style: const TextStyle(
                        height: 1.4,
                        color: KashColors.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (notice != null)
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 4),
              child: Text(
                notice!,
                style: const TextStyle(height: 1.4, color: KashColors.amber),
              ),
            ),
          const SizedBox(height: 14),
          ...actions,
        ],
      ),
    ),
  );
}
