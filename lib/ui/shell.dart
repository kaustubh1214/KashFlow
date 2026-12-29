import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../cloud/assistant.dart';
import '../cloud/backup.dart';
import 'activity.dart';
import 'ask.dart';
import 'flow.dart';
import 'glass.dart';
import 'home.dart';
import 'icons.dart';
import 'insights.dart';
import 'theme.dart';
import 'tx_sheet.dart';

/// The three main screens and the glass dock that switches between them.
class Shell extends StatefulWidget {
  const Shell({super.key, required this.state, required this.backup});

  final AppState state;
  final Backup backup;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  final _filter = ActivityFilter();
  final _pages = PageStorageBucket();
  late final _assistant = Assistant(
    app: widget.state,
    backup: widget.backup,
  );
  int _tab = 0;
  late final FlowController _flow = FlowBackground.of(context);

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_showFlow);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _showFlow();
  }

  @override
  void dispose() {
    widget.state.removeListener(_showFlow);
    _flow.hide(this);
    _filter.dispose();
    _assistant.dispose();
    super.dispose();
  }

  void _showFlow() {
    final height = MediaQuery.sizeOf(context).height;
    _flow.show(this, switch (_tab) {
      0 => HomeScreen.flow(context, widget.state),
      1 => FlowScene.calm(top: height * 0.2, height: 110, shift: 0.45),
      _ => FlowScene.calm(top: height * 0.78, shift: 0.7, strength: 0.4),
    });
  }

  void _open(int tab) {
    if (tab == _tab) return;
    FocusScope.of(context).unfocus();
    setState(() => _tab = tab);
    _showFlow();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _tab == 0,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) _open(0);
    },
    child: Scaffold(
      backgroundColor: Colors.transparent,
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          Positioned.fill(
            child: PageStorage(
              bucket: _pages,
              child: AnimatedSwitcher(
                duration: motion(context, 360),
                switchInCurve: const Interval(0.3, 1, curve: Curves.easeOut),
                switchOutCurve: const Interval(0.6, 1, curve: Curves.easeOut),
                child: BackdropGroup(
                  key: ValueKey(_tab),
                  child: ListenableBuilder(
                    listenable: widget.state,
                    builder: (context, _) => switch (_tab) {
                      0 => HomeScreen(
                        state: widget.state,
                        assistant: _assistant,
                        onSeeAll: () {
                          _filter.reset();
                          _open(1);
                        },
                      ),
                      1 => ActivityScreen(state: widget.state, filter: _filter),
                      _ => InsightsScreen(
                        state: widget.state,
                        onAsk: () => openAsk(context, _assistant),
                        onCategory: (category, month) {
                          _filter.reset(category: category, month: month);
                          _open(1);
                        },
                      ),
                    },
                  ),
                ),
              ),
            ),
          ),
          // Lists fade out under the status bar and under the dock.
          _edge(top: true, height: MediaQuery.paddingOf(context).top + 14),
          _edge(top: false, height: dockSpace(context) - 6),
          if (MediaQuery.viewInsetsOf(context).bottom == 0)
            Positioned(
              left: 16,
              right: 16,
              bottom: MediaQuery.paddingOf(context).bottom + 12,
              child: _Dock(
                tab: _tab,
                onTab: _open,
                onAdd: () => showTxSheet(context, widget.state, null),
              ),
            ),
        ],
      ),
    ),
  );
}

Widget _edge({required bool top, required double height}) => Positioned(
  left: 0,
  right: 0,
  top: top ? 0 : null,
  bottom: top ? null : 0,
  height: height,
  child: IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: top ? Alignment.topCenter : Alignment.bottomCenter,
          end: top ? Alignment.bottomCenter : Alignment.topCenter,
          colors: [
            KashColors.mist.withValues(alpha: 0.96),
            KashColors.mist.withValues(alpha: top ? 0.8 : 0.7),
            KashColors.mist.withValues(alpha: 0),
          ],
          stops: const [0, 0.5, 1],
        ),
      ),
    ),
  ),
);

/// Space a list needs at its end, so the dock never covers the last row.
double dockSpace(BuildContext context) =>
    MediaQuery.paddingOf(context).bottom + _Dock.height + 32;

class _Dock extends StatelessWidget {
  const _Dock({required this.tab, required this.onTab, required this.onAdd});

  static const height = 66.0;

  static const _tabs = [
    (KashIcons.house, 'Home'),
    (KashIcons.list, 'Payments'),
    (KashIcons.chart, 'Insights'),
  ];

  final int tab;
  final ValueChanged<int> onTab;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: Row(
        children: [
          Expanded(
            child: Glass(
              floating: true,
              radius: height / 2,
              clear: 0.5,
              padding: const EdgeInsets.all(5),
              child: SizedBox(
                height: height - 10,
                child: Stack(
                  children: [
                    // The highlight slides to the chosen screen.
                    AnimatedAlign(
                      alignment: Alignment(tab - 1, 0),
                      duration: motion(context, 380),
                      curve: Curves.easeOutCubic,
                      child: FractionallySizedBox(
                        widthFactor: 1 / _tabs.length,
                        heightFactor: 1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(height / 2),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (final (i, (icon, label)) in _tabs.indexed)
                          Expanded(
                            child: Pressable(
                              onTap: () => onTab(i),
                              selected: i == tab,
                              child: _item(context, icon, label, i == tab),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Pressable(
            onTap: onAdd,
            label: 'Add a cash payment',
            child: Container(
              width: height,
              height: height,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: KashColors.peacock,
                boxShadow: [
                  BoxShadow(
                    color: KashColors.peacock.withValues(alpha: 0.35),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: const Icon(KashIcons.plus, size: 26, color: Colors.white),
            ),
          ),
        ],
      ),
    ),
  );

  static Widget _item(
    BuildContext context,
    IconData icon,
    String label,
    bool selected,
  ) {
    final color = selected ? KashColors.peacock : KashColors.slate;
    return SizedBox.expand(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 24, color: color),
          // Fixed size: the dock has no room to grow with the phone's font.
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.15,
            child: Text(
              label,
              maxLines: 1,
              style: type(
                13,
                weight: selected ? 600 : 500,
                color: color,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
