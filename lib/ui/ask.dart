import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../cloud/api.dart';
import '../cloud/assistant.dart';
import '../cloud/backup.dart';
import 'activity.dart' show KashChip;
import 'auth.dart';
import 'flow.dart';
import 'format.dart';
import 'glass.dart';
import 'icons.dart';
import 'theme.dart';

void openAsk(BuildContext context, Assistant assistant) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => AskScreen(assistant: assistant)),
    );

/// Questions about spending, answered by AI.
class AskScreen extends StatefulWidget {
  const AskScreen({super.key, required this.assistant});

  final Assistant assistant;

  @override
  State<AskScreen> createState() => _AskScreenState();
}

class _AskScreenState extends State<AskScreen> {
  final _question = TextEditingController();
  final _scroll = ScrollController();

  Assistant get _assistant => widget.assistant;
  AppState get _app => _assistant.app;
  Backup get _backup => _assistant.backup;

  @override
  void dispose() {
    _question.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _ask(String question) async {
    if (question.trim().isEmpty || _assistant.waiting) return;
    FocusScope.of(context).unfocus();
    _question.clear();
    final asked = _assistant.ask(question);
    _showLatest();
    await asked;
    _showLatest();
  }

  void _showLatest() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || !_scroll.hasClients) return;
    _scroll.animateTo(
      _scroll.position.maxScrollExtent,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
  });

  Future<void> _turnOn(AuthMode? login) async {
    if (login != null && !await openAuth(context, _backup, login)) return;
    await _app.setUseAi(true);
  }

  @override
  Widget build(BuildContext context) => CalmPage(
    shift: 0.8,
    child: ListenableBuilder(
      listenable: Listenable.merge([_app, _backup, _assistant]),
      builder: (context, _) {
        final safe = MediaQuery.paddingOf(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(16, safe.top + 12, 16, 10),
              child: Row(
                children: [
                  GlassButton(
                    icon: KashIcons.back,
                    label: 'Back',
                    onTap: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 14),
                  Text('Ask', style: type(28, weight: 600, width: 112)),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: EdgeInsets.fromLTRB(
                  16,
                  8,
                  16,
                  _assistant.ready ? 16 : safe.bottom + 24,
                ),
                children: _assistant.ready ? _conversation() : [_agree()],
              ),
            ),
            if (_assistant.ready) _input(safe.bottom),
          ],
        );
      },
    ),
  );

  /// Says what leaves the phone before anything does.
  Widget _agree() {
    Widget point(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 24, color: KashColors.peacock),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              text,
              style: type(16, color: KashColors.slate, height: 1.4),
            ),
          ),
        ],
      ),
    );
    return Glass(
      radius: 32,
      padding: const EdgeInsets.fromLTRB(22, 26, 22, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Ask about your spending',
            style: type(26, weight: 600, width: 108, height: 1.15),
          ),
          const SizedBox(height: 8),
          Text(
            'Type a question in your own language, and AI answers it from your '
            'payments.',
            style: type(17, height: 1.4),
          ),
          const SizedBox(height: 20),
          point(
            KashIcons.cloud,
            'Sent when you ask: your question, monthly totals, your budget, '
            'your largest payments and the shops you paid.',
          ),
          point(
            KashIcons.never,
            'Never sent: your SMS, bank, account numbers or email. Names in '
            'Rent and Other stay on this phone too, as they are often people.',
          ),
          point(
            KashIcons.eye,
            'Free AI models from other companies write the answers. They may '
            'keep what they receive, and they can be wrong.',
          ),
          const SizedBox(height: 8),
          if (_backup.signedIn)
            FilledButton(
              onPressed: () => _turnOn(null),
              child: const Text('Turn on AI answers'),
            )
          else ...[
            FilledButton(
              onPressed: () => _turnOn(AuthMode.signUp),
              child: const Text('Create account and turn on'),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => _turnOn(AuthMode.logIn),
              child: const Text('Log in and turn on'),
            ),
          ],
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  List<Widget> _conversation() {
    final now = DateTime.now();
    final last = DateTime(now.year, now.month - 1);
    final unsorted = _assistant.unsortedNames.length;
    return [
      if (_assistant.turns.isEmpty) ...[
        for (final question in [
          'Where did most of my money go this month?',
          if (_app.spentIn(last) > 0)
            'How does ${monthName(now)} compare with ${monthName(last)}?',
          'Where could I spend less?',
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Pressable(
              onTap: () => _ask(question),
              child: Glass(
                radius: 22,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 15,
                ),
                child: Text(question, style: type(17, weight: 550)),
              ),
            ),
          ),
        if (unsorted > 0) _sortCard(unsorted),
      ],
      for (final turn in _assistant.turns) _turn(turn),
    ];
  }

  Widget _sortCard(int count) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Glass(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Sort out Other', style: type(20, weight: 600)),
          const SizedBox(height: 4),
          Text(
            'KashFlow could not place ${count == 1 ? 'one name' : '$count names'}'
            ' you paid. AI can suggest a category for the shops.',
            style: type(15.5, color: KashColors.slate, height: 1.4),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => showGlassSheet<void>(
                context,
                _SortSheet(assistant: _assistant),
              ),
              icon: const Icon(KashIcons.sort, size: 21),
              label: const Text('Suggest categories'),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _turn(Turn turn) => Padding(
    padding: const EdgeInsets.only(bottom: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
          child: Text(
            turn.question,
            style: type(19, weight: 600, height: 1.3),
          ),
        ),
        Glass(
          padding: const EdgeInsets.fromLTRB(20, 17, 20, 17),
          child: AnimatedSize(
            duration: motion(context, 320),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: turn.waiting
                ? const _Thinking(label: 'Looking through your payments')
                : turn.answer != null
                ? SelectableText(
                    turn.answer!,
                    style: type(17, weight: 450, height: 1.5),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        turn.problem!,
                        style: type(16, color: KashColors.amber, height: 1.4),
                      ),
                      const SizedBox(height: 4),
                      TextButton(
                        onPressed: () => _ask(turn.question),
                        child: const Text('Ask again'),
                      ),
                    ],
                  ),
          ),
        ),
      ],
    ),
  );

  Widget _input(double safeBottom) => Padding(
    padding: EdgeInsets.fromLTRB(16, 6, 16, math.max(safeBottom, 8) + 8),
    child: Glass(
      floating: true,
      radius: 32,
      clear: 0.7,
      padding: const EdgeInsets.fromLTRB(20, 7, 7, 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: _question,
              maxLength: 300,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.send,
              onSubmitted: _ask,
              style: type(17, height: 1.35),
              decoration: InputDecoration(
                hintText: 'Your question',
                hintStyle: type(17, color: KashColors.slate, height: 1.35),
                counterText: '',
                filled: false,
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 13),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Opacity(
            opacity: _assistant.waiting ? 0.4 : 1,
            child: Pressable(
              label: 'Ask',
              onTap: _assistant.waiting ? null : () => _ask(_question.text),
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  color: KashColors.peacock,
                  shape: BoxShape.circle,
                ),
                child: SizedBox.square(
                  dimension: 48,
                  child: Icon(KashIcons.send, color: Colors.white, size: 23),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// A small stream that keeps flowing while an answer is on its way.
class _Thinking extends StatefulWidget {
  const _Thinking({required this.label});

  final String label;

  @override
  State<_Thinking> createState() => _ThinkingState();
}

class _ThinkingState extends State<_Thinking>
    with SingleTickerProviderStateMixin {
  late final _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _time.stop();
    } else if (!_time.isAnimating) {
      _time.repeat();
    }
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Row(
      children: [
        CustomPaint(size: const Size(44, 22), painter: _StreamPainter(_time)),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            widget.label,
            style: type(16, color: KashColors.slate, height: 1.3),
          ),
        ),
      ],
    ),
  );
}

class _StreamPainter extends CustomPainter {
  _StreamPainter(this.time) : super(repaint: time);

  final Animation<double> time;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (i, color) in [KashColors.aqua, KashColors.peacock].indexed) {
      final path = Path();
      for (var x = 0.0; x <= size.width; x += 2) {
        final angle =
            (x / size.width - time.value) * 2 * math.pi - i * math.pi / 3;
        // Flat at both ends, so the line grows out of nothing.
        final swell = math.sin(x / size.width * math.pi);
        final y = size.height / 2 + math.sin(angle) * swell * 8;
        x == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_StreamPainter old) => old.time != time;
}

/// First the user picks which names may be sent, then which suggestions to
/// keep. Nothing changes until they save.
class _SortSheet extends StatefulWidget {
  const _SortSheet({required this.assistant});

  final Assistant assistant;

  @override
  State<_SortSheet> createState() => _SortSheetState();
}

class _SortSheetState extends State<_SortSheet> {
  late final _names = widget.assistant.unsortedNames;
  Map<String, String>? _found;

  /// Names left out of the step the user is at.
  final _left = <String>{};
  bool _loading = false;
  String? _problem;

  Future<void> _load() async {
    setState(() {
      _problem = null;
      _loading = true;
    });
    try {
      final found = await widget.assistant.suggest([
        for (final name in _names)
          if (!_left.contains(name)) name,
      ]);
      if (!mounted) return;
      setState(() {
        _found = found;
        _left.clear();
      });
    } on ApiError catch (e) {
      if (mounted) setState(() => _problem = e.message);
    }
    if (mounted) setState(() => _loading = false);
  }

  void _toggle(String name) => setState(() {
    if (!_left.remove(name)) _left.add(name);
  });

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    final chosen = {..._found!}
      ..removeWhere((name, _) => _left.contains(name));
    Navigator.pop(context);
    await widget.assistant.app.sortByName(chosen);
    toast(
      messenger,
      'Sorted ${chosen.length} ${chosen.length == 1 ? 'name' : 'names'}.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final found = _found;
    final count = (found?.length ?? 0) - _left.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          found == null ? 'Which names may AI see?' : 'Suggested categories',
          style: type(24, weight: 600, width: 108),
        ),
        const SizedBox(height: 10),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: _Thinking(label: 'Reading the names'),
          )
        else if (found == null) ...[
          Text(
            'Only shops help. Tap the people you know, so their names stay on '
            'this phone.',
            style: type(16, color: KashColors.slate, height: 1.4),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final name in _names)
                KashChip(
                  label: name,
                  selected: !_left.contains(name),
                  onTap: () => _toggle(name),
                ),
            ],
          ),
          if (_problem != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                _problem!,
                style: type(16, color: KashColors.amber, height: 1.4),
              ),
            ),
          const SizedBox(height: 22),
          FilledButton(
            onPressed: _left.length == _names.length ? null : _load,
            child: const Text('Send and get suggestions'),
          ),
        ] else if (found.isEmpty)
          Text(
            'The AI does not know any of these names. Open a payment to choose '
            'its category yourself. The next one to the same name follows.',
            style: type(16, height: 1.4),
          )
        else ...[
          Text(
            'Tap one to leave it in Other.',
            style: type(16, color: KashColors.slate),
          ),
          const SizedBox(height: 14),
          for (final e in found.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      e.key,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: type(17, weight: 550, height: 1.2),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Align(
                      alignment: Alignment.centerRight,
                      heightFactor: 1,
                      child: KashChip(
                        label: _left.contains(e.key) ? 'Other' : e.value,
                        icon: KashIcons.category(
                          _left.contains(e.key) ? 'Other' : e.value,
                        ),
                        selected: !_left.contains(e.key),
                        onTap: () => _toggle(e.key),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: count == 0 ? null : _save,
            child: Text(
              count == 1 ? 'Save one category' : 'Save $count categories',
            ),
          ),
        ],
        const SizedBox(height: 4),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(found?.isEmpty ?? false ? 'Close' : 'Cancel'),
        ),
      ],
    );
  }
}
