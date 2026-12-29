import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../cloud/api.dart';
import '../cloud/assistant.dart';
import '../cloud/backup.dart';
import 'ask.dart';
import 'auth.dart';
import 'budget_sheet.dart';
import 'flow.dart';
import 'format.dart';
import 'glass.dart';
import 'icons.dart';
import 'theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.assistant});

  final Assistant assistant;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _importing = false;

  AppState get _state => widget.assistant.app;
  Backup get _backup => widget.assistant.backup;

  Future<void> _import() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _importing = true);
    String text;
    try {
      if (!_state.status.sms && !await _state.requestSms()) {
        text = 'Allow SMS in App settings to import older payments.';
      } else {
        final found = await _state.importSms();
        text = found <= 0
            ? 'No new payments found.'
            : 'Added $found ${found == 1 ? 'payment' : 'payments'}.';
      }
    } on PlatformException {
      text = 'Your SMS could not be read. Try again.';
    }
    if (mounted) setState(() => _importing = false);
    toast(messenger, text);
  }

  Future<void> _deletePayments() async {
    final signedIn = _backup.signedIn;
    final sure = await confirm(
      context,
      title: 'Delete all payments?',
      text: signedIn
          ? 'Every payment is erased from this phone and from your backup. '
                'This can\'t be undone. Your SMS and UPI apps are not touched.'
          : 'Every payment is erased from this phone. This can\'t be undone. '
                'Your SMS and UPI apps are not touched.',
      yes: 'Delete all payments',
      no: 'Keep them',
    );
    if (sure) await _state.deleteEverything(alsoFromBackup: signedIn);
  }

  Future<void> _logOut() async {
    final sure = await confirm(
      context,
      title: 'Log out?',
      text: 'Payments stay on this phone and in your backup. New ones are no '
          'longer backed up until you log in again.',
      yes: 'Log out',
      no: 'Stay logged in',
    );
    if (sure) await _backup.logOut();
  }

  @override
  Widget build(BuildContext context) => CalmPage(
    shift: 0.55,
    child: ListenableBuilder(
      listenable: Listenable.merge([_state, _backup]),
      builder: (context, _) {
        final safe = MediaQuery.paddingOf(context);
        return ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            safe.top + 12,
            16,
            safe.bottom + 28,
          ),
          children: [
            Row(
              children: [
                GlassButton(
                  icon: KashIcons.back,
                  label: 'Back',
                  onTap: () => Navigator.pop(context),
                ),
                const SizedBox(width: 14),
                Text('Settings', style: type(28, weight: 600, width: 112)),
              ],
            ),
            const SizedBox(height: 18),
            _backup.signedIn ? _account() : _noAccount(),
            const SizedBox(height: 14),
            _Section(
              title: 'Tracking',
              children: [
                _Item(
                  icon: KashIcons.message,
                  title: 'Bank SMS',
                  value: _state.status.sms ? 'On' : 'Off',
                  attention: !_state.status.sms,
                  onTap: () async {
                    if (_state.status.sms || !await _state.requestSms()) {
                      await _state.source.openAppSettings();
                    }
                  },
                ),
                _Item(
                  icon: KashIcons.bell,
                  title: 'UPI app notifications',
                  value: _state.status.notifications ? 'On' : 'Off',
                  attention: !_state.status.notifications,
                  onTap: _state.source.openNotificationAccess,
                ),
                _Item(
                  icon: KashIcons.download,
                  title: _importing
                      ? 'Reading messages'
                      : 'Import last 3 months',
                  onTap: _importing ? null : _import,
                ),
                _Item(
                  icon: KashIcons.target,
                  title: 'Monthly budget',
                  value: _state.budgetPaise == null
                      ? 'Not set'
                      : formatRupees(_state.budgetPaise!),
                  onTap: () => showBudgetSheet(context, _state),
                ),
                _Item(
                  icon: KashIcons.chat,
                  title: 'AI answers',
                  value: _state.useAi ? 'On' : 'Off',
                  onTap: () => _state.useAi
                      ? _state.setUseAi(false)
                      : openAsk(context, widget.assistant),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _Section(
              title: 'Privacy',
              text: 'Your messages are read on this phone, and their text never '
                  'leaves it. It is erased after 30 days. OTPs and personal '
                  'messages are not saved at all. AI answers get your totals '
                  'and the names you paid, only while they are on. KashFlow '
                  'can\'t move money, and never asks for a UPI PIN or bank '
                  'password.',
              children: [
                _Item(
                  icon: KashIcons.document,
                  title: 'Open-source licences',
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: 'KashFlow',
                  ),
                ),
                _Item(
                  icon: KashIcons.trash,
                  title: 'Delete all payments',
                  danger: true,
                  onTap: _deletePayments,
                ),
                if (_backup.signedIn)
                  _Item(
                    icon: KashIcons.trash,
                    title: 'Delete my account',
                    danger: true,
                    onTap: () => showGlassSheet<void>(
                      context,
                      _DeleteAccount(backup: _backup),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    ),
  );

  Widget _noAccount() => Glass(
    radius: 32,
    padding: const EdgeInsets.fromLTRB(20, 22, 20, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _backup.email == null ? 'Keep a backup' : 'Log in again',
          style: type(22, weight: 600, width: 106),
        ),
        const SizedBox(height: 6),
        Text(
          _backup.email == null
              ? 'Your payments are only on this phone. With a free account you '
                    'get them back on a new one.'
              : 'Your login has ended, so new payments are not backed up. '
                    'Nothing on this phone was lost.',
          style: type(16, color: KashColors.slate, height: 1.4),
        ),
        const SizedBox(height: 18),
        if (_backup.email == null) ...[
          FilledButton(
            onPressed: () => openAuth(context, _backup, AuthMode.signUp),
            child: const Text('Create account'),
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => openAuth(context, _backup, AuthMode.logIn),
            child: const Text('Log in'),
          ),
        ] else
          FilledButton(
            onPressed: () => openAuth(context, _backup, AuthMode.logIn),
            child: const Text('Log in'),
          ),
      ],
    ),
  );

  Widget _account() {
    final last = _backup.lastBackup;
    final now = DateTime.now();
    final (status, attention) = _backup.working
        ? ('Backing up', false)
        : _backup.problem != null
        ? (_backup.problem!, true)
        : last == null
        ? ('Not backed up yet', false)
        : ('Backed up ${dayLabel(last, now).toLowerCase()}, '
              '${timeLabel(last)}', false);
    return _Section(
      title: 'Backup',
      text: _backup.email,
      children: [
        _Item(
          icon: attention ? KashIcons.cloudOff : KashIcons.cloud,
          title: status,
          attention: attention,
          onTap: null,
        ),
        if (_backup.recoveryCode != null)
          _Item(
            icon: KashIcons.key,
            title: 'Save your recovery code',
            attention: true,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => RecoveryCodeScreen(backup: _backup),
              ),
            ),
          ),
        _Item(
          icon: KashIcons.transfer,
          title: 'Back up now',
          onTap: _backup.working ? null : _backup.run,
        ),
        _Item(icon: KashIcons.signOut, title: 'Log out', onTap: _logOut),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children, this.text});

  final String title;
  final String? text;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Glass(
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: type(20, weight: 600)),
        if (text != null)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 6),
            child: Text(
              text!,
              style: type(15.5, color: KashColors.slate, height: 1.4),
            ),
          ),
        for (final (i, child) in children.indexed) ...[
          if (i > 0)
            const Divider(
              height: 1,
              thickness: 1,
              indent: 38,
              color: KashColors.line,
            ),
          child,
        ],
      ],
    ),
  );
}

class _Item extends StatelessWidget {
  const _Item({
    required this.icon,
    required this.title,
    required this.onTap,
    this.value,
    this.attention = false,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String? value;
  final bool attention;
  final bool danger;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = danger
        ? KashColors.brick
        : attention
        ? KashColors.amber
        : KashColors.ink;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 15),
      child: Row(
        children: [
          Icon(icon, size: 24, color: danger ? color : KashColors.peacock),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              title,
              style: type(
                17,
                height: 1.25,
                color: attention && value != null ? KashColors.ink : color,
              ),
            ),
          ),
          if (value != null)
            Text(
              value!,
              style: type(
                16,
                color: attention ? KashColors.amber : KashColors.slate,
              ),
            ),
        ],
      ),
    );
    return onTap == null ? row : Pressable(onTap: onTap, child: row);
  }
}

class _DeleteAccount extends StatefulWidget {
  const _DeleteAccount({required this.backup});

  final Backup backup;

  @override
  State<_DeleteAccount> createState() => _DeleteAccountState();
}

class _DeleteAccountState extends State<_DeleteAccount> {
  final _password = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_password.text.length < 8) {
      setState(() => _error = 'Enter your password to confirm');
      return;
    }
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    try {
      await widget.backup.deleteAccount(_password.text);
      navigator.pop();
    } on ApiError catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Delete your account?', style: type(24, weight: 600, width: 108)),
      const SizedBox(height: 10),
      Text(
        'Your login and your whole backup are erased. This can\'t be undone. '
        'Payments on this phone stay.',
        style: type(16, height: 1.4),
      ),
      const SizedBox(height: 20),
      TextField(
        controller: _password,
        obscureText: true,
        style: type(17),
        decoration: InputDecoration(labelText: 'Password', errorText: _error),
      ),
      const SizedBox(height: 20),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: KashColors.brick),
        onPressed: _busy ? null : _delete,
        child: Text(_busy ? 'Deleting account' : 'Delete my account'),
      ),
      const SizedBox(height: 4),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Keep it'),
      ),
    ],
  );
}
