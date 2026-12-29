import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../cloud/api.dart';
import '../cloud/backup.dart';
import 'flow.dart';
import 'glass.dart';
import 'icons.dart';
import 'splash.dart' show KMark;
import 'theme.dart';

enum AuthMode { signUp, logIn, reset }

/// Opens login, then the recovery code if there is a new one. True once the
/// user is logged in.
Future<bool> openAuth(
  BuildContext context,
  Backup backup,
  AuthMode mode,
) async {
  final navigator = Navigator.of(context);
  final done = await navigator.push<bool>(
    MaterialPageRoute(builder: (_) => AuthScreen(backup: backup, mode: mode)),
  );
  if (done != true) return false;
  if (backup.recoveryCode != null) {
    await navigator.push<void>(
      MaterialPageRoute(builder: (_) => RecoveryCodeScreen(backup: backup)),
    );
  }
  return true;
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.backup, required this.mode});

  final Backup backup;
  final AuthMode mode;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  static final _emailShape = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  late AuthMode _mode = widget.mode;
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  bool _hidden = true;
  bool _busy = false;
  String? _emailError;
  String? _codeError;
  String? _passwordError;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  void _switch(AuthMode mode) => setState(() {
    _mode = mode;
    _password.clear();
    _emailError = _codeError = _passwordError = _error = null;
  });

  Future<void> _submit() async {
    final email = _email.text.trim();
    final password = _password.text;
    setState(() {
      _error = null;
      _emailError = _emailShape.hasMatch(email)
          ? null
          : 'Enter your email address, like name@example.com';
      _codeError = _mode == AuthMode.reset && _code.text.trim().isEmpty
          ? 'Enter the recovery code you saved'
          : null;
      _passwordError = password.length >= 8
          ? null
          : _mode == AuthMode.logIn
          ? 'Your password has at least 8 characters'
          : 'Use at least 8 characters';
    });
    if (_emailError != null || _codeError != null || _passwordError != null) {
      return;
    }
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    try {
      await switch (_mode) {
        AuthMode.signUp => widget.backup.signUp(email, password),
        AuthMode.logIn => widget.backup.logIn(email, password),
        AuthMode.reset => widget.backup.resetPassword(
          email,
          _code.text,
          password,
        ),
      };
      TextInput.finishAutofillContext();
      navigator.pop(true);
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (title, text, action, busy) = switch (_mode) {
      AuthMode.signUp => (
        'Create your account',
        'Your payments are kept safe online, so a lost or new phone starts '
            'where you left off. The text of your SMS stays on this phone.',
        'Create account',
        'Creating account',
      ),
      AuthMode.logIn => (
        'Welcome back',
        'Payments from your backup are added to this phone, and payments on '
            'this phone are added to your backup.',
        'Log in',
        'Logging in',
      ),
      AuthMode.reset => (
        'Set a new password',
        'Use the recovery code you saved when you created your account. Every '
            'other phone is logged out.',
        'Set password',
        'Setting password',
      ),
    };
    return CalmPage(
      shift: 0.3 + _mode.index * 0.25,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: GlassButton(
                icon: KashIcons.back,
                label: 'Back',
                onTap: () => Navigator.pop(context),
              ),
            ),
            const SizedBox(height: 26),
            const Padding(
              padding: EdgeInsets.only(left: 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: CustomPaint(size: Size.square(44), painter: KMark()),
              ),
            ),
            const SizedBox(height: 18),
            Glass(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 14),
              radius: 32,
              child: AnimatedSize(
                duration: motion(context, 300),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        title,
                        style: type(28, weight: 600, width: 108, height: 1.15),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        text,
                        style: type(16, color: KashColors.slate, height: 1.4),
                      ),
                      const SizedBox(height: 22),
                      TextField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        autocorrect: false,
                        textInputAction: TextInputAction.next,
                        style: type(17),
                        decoration: InputDecoration(
                          labelText: 'Email',
                          errorText: _emailError,
                        ),
                      ),
                      if (_mode == AuthMode.reset) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _code,
                          autocorrect: false,
                          enableSuggestions: false,
                          textCapitalization: TextCapitalization.characters,
                          textInputAction: TextInputAction.next,
                          style: type(17),
                          decoration: InputDecoration(
                            labelText: 'Recovery code',
                            errorText: _codeError,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextField(
                        controller: _password,
                        obscureText: _hidden,
                        maxLength: 128,
                        autofillHints: [
                          _mode == AuthMode.logIn
                              ? AutofillHints.password
                              : AutofillHints.newPassword,
                        ],
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _busy ? null : _submit(),
                        style: type(17),
                        decoration: InputDecoration(
                          labelText: _mode == AuthMode.reset
                              ? 'New password'
                              : 'Password',
                          counterText: '',
                          errorText: _passwordError,
                          suffixIcon: IconButton(
                            tooltip: _hidden ? 'Show password' : 'Hide password',
                            icon: Icon(
                              _hidden ? KashIcons.eye : KashIcons.eyeOff,
                              size: 22,
                            ),
                            onPressed: () => setState(() => _hidden = !_hidden),
                          ),
                        ),
                      ),
                      if (_error case final error?)
                        Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              error,
                              style: type(
                                16,
                                weight: 550,
                                color: KashColors.brick,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: Text(_busy ? busy : action),
                      ),
                      const SizedBox(height: 4),
                      if (_mode == AuthMode.logIn)
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => _switch(AuthMode.reset),
                          child: const Text('I forgot my password'),
                        ),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => _switch(
                                _mode == AuthMode.signUp
                                    ? AuthMode.logIn
                                    : AuthMode.signUp,
                              ),
                        child: Text(
                          _mode == AuthMode.signUp
                              ? 'I already have an account'
                              : 'Create an account instead',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows the only way back into the account if the password is forgotten.
class RecoveryCodeScreen extends StatelessWidget {
  const RecoveryCodeScreen({super.key, required this.backup});

  final Backup backup;

  @override
  Widget build(BuildContext context) => CalmPage(
    shift: 0.9,
    child: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Glass(
            radius: 32,
            padding: const EdgeInsets.fromLTRB(20, 26, 20, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Save your recovery code',
                  style: type(28, weight: 600, width: 108, height: 1.15),
                ),
                const SizedBox(height: 8),
                Text(
                  'If you forget your password, this code is the only way back '
                  'into your account. Write it on paper or keep it in a '
                  'password manager. It is shown only until you confirm.',
                  style: type(16, color: KashColors.slate, height: 1.4),
                ),
                const SizedBox(height: 20),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.8),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 20,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SelectableText(
                        backup.recoveryCode ?? '',
                        style: type(25, weight: 600, width: 108),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    await Clipboard.setData(
                      ClipboardData(text: backup.recoveryCode ?? ''),
                    );
                    toast(messenger, 'Recovery code copied');
                  },
                  icon: const Icon(KashIcons.copy, size: 20),
                  label: const Text('Copy code'),
                ),
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: () async {
                    final navigator = Navigator.of(context);
                    navigator.pop();
                    await backup.savedRecoveryCode();
                  },
                  child: const Text('I saved it'),
                ),
                const SizedBox(height: 4),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Remind me later'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
