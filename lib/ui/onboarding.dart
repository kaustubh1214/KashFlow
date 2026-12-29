import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../cloud/backup.dart';
import 'auth.dart';
import 'flow.dart';
import 'glass.dart';
import 'icons.dart';
import 'theme.dart';

/// Explains, then asks, one thing at a time. Every step can be skipped.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.state,
    required this.backup,
  });

  final AppState state;
  final Backup backup;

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
    final messenger = ScaffoldMessenger.of(context);
    try {
      await work();
    } catch (_) {
      toast(messenger, 'That did not work. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _go(int step) => setState(() => _step = step);

  Future<void> _allowSms() => _run(() async {
    if (!await _state.requestSms()) {
      _smsRefused = true;
      return;
    }
    _smsRefused = false;
    _found = await _state.importSms();
    _step = 2;
  });

  Future<void> _finish() => _run(_state.finishOnboarding);

  Future<void> _account(AuthMode mode) async {
    if (await openAuth(context, widget.backup, mode)) await _finish();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _step == 0,
    onPopInvokedWithResult: (popped, _) {
      if (!popped && !_busy) _go(_step - 1);
    },
    child: CalmPage(
      shift: _step * 0.3,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, space) => SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: space.maxHeight - 32),
              child: AnimatedSwitcher(
                duration: motion(context, 460),
                switchInCurve: const Interval(
                  0.3,
                  1,
                  curve: Curves.easeOutCubic,
                ),
                switchOutCurve: const Interval(0.6, 1, curve: Curves.easeIn),
                child: KeyedSubtree(
                  key: ValueKey(_step),
                  child: switch (_step) {
                    0 => _welcome(),
                    1 => _sms(),
                    2 => _apps(),
                    _ => _keep(),
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _welcome() => _Panel(
    picture: const _FromMessage(),
    title: 'Stop typing your expenses',
    text: 'Pay by UPI, card or bank transfer as you always do. KashFlow reads '
        'the message your bank sends and writes the expense for you.',
    points: const [
      (KashIcons.shield, 'Messages are read on your phone and stay there.'),
      (
        KashIcons.eyeOff,
        'It can\'t move money, and never asks for your UPI PIN or bank '
            'password.',
      ),
    ],
    actions: [
      FilledButton(
        onPressed: () => _go(1),
        child: const Text('Set up tracking'),
      ),
      TextButton(
        onPressed: _busy ? null : _finish,
        child: const Text('Not now'),
      ),
    ],
  );

  Widget _sms() => _Panel(
    icon: KashIcons.message,
    title: 'Read your bank SMS',
    text: 'Your bank texts you when money moves. KashFlow uses those messages, '
        'and can add your last 3 months right away.',
    points: const [
      (
        KashIcons.check,
        'Only messages from businesses that mention an amount are used. OTPs '
            'and personal messages are never saved.',
      ),
    ],
    notice: _smsRefused
        ? 'Android did not allow SMS. Open App settings, tap the three dots, '
              'choose "Allow restricted settings" if you see it, then allow '
              'SMS under Permissions and come back.'
        : null,
    actions: [
      FilledButton(
        onPressed: _busy ? null : _allowSms,
        child: Text(_busy ? 'Reading messages' : 'Allow bank SMS'),
      ),
      if (_smsRefused)
        TextButton(
          onPressed: _state.source.openAppSettings,
          child: const Text('Open App settings'),
        ),
      TextButton(
        onPressed: _busy ? null : () => _go(2),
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
        icon: on ? KashIcons.check : KashIcons.bell,
        title: on ? 'UPI apps are connected' : 'Connect your UPI apps',
        text: on
            ? 'New payments from your UPI apps will appear by themselves.'
            : 'Payment notifications add names your bank leaves out, and catch '
                  'small payments your bank does not text about.',
        points: [
          if (found != null && found > 0)
            (
              KashIcons.download,
              'Added $found ${found == 1 ? 'payment' : 'payments'} from your '
                  'bank SMS.',
            ),
          if (!on)
            (
              KashIcons.shield,
              'Android shows a general warning. KashFlow only reads Google '
                  'Pay, PhonePe, Paytm, BHIM and other payment apps.',
            ),
        ],
        notice: !on && _openedAccess
            ? 'If the switch was greyed out, open App settings, tap the three '
                  'dots and choose "Allow restricted settings". Then try again.'
            : null,
        actions: [
          if (on)
            FilledButton(onPressed: () => _go(3), child: const Text('Continue'))
          else ...[
            FilledButton(
              onPressed: () => _run(() async {
                await _state.source.openNotificationAccess();
                _openedAccess = true;
              }),
              child: const Text('Open notification access'),
            ),
            if (_openedAccess)
              TextButton(
                onPressed: _state.source.openAppSettings,
                child: const Text('Open App settings'),
              ),
            TextButton(onPressed: () => _go(3), child: const Text('Skip')),
          ],
        ],
      );
    },
  );

  Widget _keep() => _Panel(
    icon: KashIcons.cloud,
    title: 'Keep a backup',
    text: 'With a free account, your payments come back when you change or lose '
        'your phone.',
    points: const [
      (
        KashIcons.shield,
        'Amounts, dates, names, bank and categories are backed up. The text of '
            'your SMS is not.',
      ),
    ],
    actions: [
      FilledButton(
        onPressed: _busy ? null : () => _account(AuthMode.signUp),
        child: const Text('Create account'),
      ),
      TextButton(
        onPressed: _busy ? null : () => _account(AuthMode.logIn),
        child: const Text('Log in'),
      ),
      TextButton(
        onPressed: _busy ? null : _finish,
        child: const Text('Use without an account'),
      ),
    ],
  );
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.title,
    required this.text,
    required this.points,
    required this.actions,
    this.icon,
    this.picture,
    this.notice,
  });

  final IconData? icon;
  final Widget? picture;
  final String title;
  final String text;
  final List<(IconData, String)> points;
  final List<Widget> actions;
  final String? notice;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (picture != null) ...[picture!, const SizedBox(height: 28)],
          Glass(
            radius: 34,
            padding: const EdgeInsets.fromLTRB(22, 26, 22, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (icon != null) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Icon(icon, size: 40, color: KashColors.peacock),
                  ),
                  const SizedBox(height: 16),
                ],
                Text(
                  title,
                  style: type(31, weight: 600, width: 108, height: 1.1),
                ),
                const SizedBox(height: 10),
                Text(text, style: type(17, weight: 450, height: 1.4)),
                const SizedBox(height: 16),
                for (final (icon, point) in points)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(icon, size: 22, color: KashColors.peacock),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            point,
                            style: type(
                              15.5,
                              color: KashColors.slate,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (notice != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      notice!,
                      style: type(15.5, color: KashColors.amber, height: 1.4),
                    ),
                  ),
                const SizedBox(height: 10),
                ...actions,
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// What the app does, shown once: a bank SMS arrives and becomes an expense.
class _FromMessage extends StatelessWidget {
  const _FromMessage();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: motion(context, 1500),
      builder: (context, t, _) {
        final message = const Interval(
          0,
          0.4,
          curve: Curves.easeOutCubic,
        ).transform(t);
        final expense = const Interval(
          0.5,
          1,
          curve: Curves.easeOutCubic,
        ).transform(t);
        return Column(
          children: [
            Opacity(
              opacity: message,
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: 0.8,
                  child: Glass(
                    radius: 22,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Text(
                      'Sent Rs.240.00 from HDFC Bank A/C *1001 to SWIGGY on '
                      '12/12/26. Not you? Call 18002586161',
                      style: type(14.5, color: KashColors.slate, height: 1.35),
                    ),
                  ),
                ),
              ),
            ),
            // Starts over the message and slides out from under it.
            Opacity(
              opacity: expense,
              child: Transform.translate(
                offset: Offset(0, -34 * (1 - expense) - 8),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FractionallySizedBox(
                    widthFactor: 0.8,
                    child: Glass(
                      radius: 22,
                      clear: 0.85,
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Icon(
                            KashIcons.category('Food'),
                            size: 25,
                            color: KashColors.peacock,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text('Swiggy', style: type(18, weight: 600)),
                          ),
                          Text('₹240', style: type(20, weight: 600)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}
