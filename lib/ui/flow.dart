import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'glass.dart';
import 'theme.dart';

/// One shape of the flow behind the app. On the home screen it is the real
/// curve of this month's spending. Elsewhere it is a calm wave.
@immutable
class FlowScene {
  const FlowScene({
    required this.points,
    required this.top,
    required this.height,
    this.now = 1,
    this.dot = 0,
    this.limit = 1,
    this.limitOpacity = 0,
    this.strength = 1,
  });

  /// A slow wave. [top] and [height] are distances on the screen.
  factory FlowScene.calm({
    required double top,
    double height = 90,
    double strength = 0.55,
    double shift = 0,
  }) => FlowScene(
    points: [
      for (var i = 0; i < samples; i++)
        0.5 + 0.5 * math.sin((i / (samples - 1) * 1.25 + shift) * 2 * math.pi),
    ],
    top: top,
    height: height,
    strength: strength,
  );

  static const samples = 33;

  /// Heights from 0 (bottom) to 1 (top), evenly spaced from left to right.
  final List<double> points;
  final double top;
  final double height;

  /// How far across today is. The line fades after it.
  final double now;

  /// Size of the marker at [now], from 0 to 1.
  final double dot;

  /// Height of the budget line, from 0 to 1.
  final double limit;
  final double limitOpacity;
  final double strength;

  static FlowScene lerp(FlowScene a, FlowScene b, double t) => FlowScene(
    points: [
      for (var i = 0; i < samples; i++) lerpDouble(a.points[i], b.points[i], t)!,
    ],
    top: lerpDouble(a.top, b.top, t)!,
    height: lerpDouble(a.height, b.height, t)!,
    now: lerpDouble(a.now, b.now, t)!,
    dot: lerpDouble(a.dot, b.dot, t)!,
    limit: lerpDouble(a.limit, b.limit, t)!,
    limitOpacity: lerpDouble(a.limitOpacity, b.limitOpacity, t)!,
    strength: lerpDouble(a.strength, b.strength, t)!,
  );

  @override
  bool operator ==(Object other) =>
      other is FlowScene &&
      listEquals(other.points, points) &&
      other.top == top &&
      other.height == height &&
      other.now == now &&
      other.dot == dot &&
      other.limit == limit &&
      other.limitOpacity == limitOpacity &&
      other.strength == strength;

  @override
  int get hashCode => Object.hash(Object.hashAll(points), top, height, now);
}

/// Which scene to show. The page opened last decides, and the one before it
/// takes over again when it closes.
class FlowController extends ChangeNotifier {
  final _scenes = <Object, FlowScene>{};
  bool _disposed = false;

  FlowScene? get current => _scenes.values.lastOrNull;

  void show(Object owner, FlowScene scene) {
    if (_scenes[owner] == scene) return;
    _scenes[owner] = scene;
    _tell();
  }

  void hide(Object owner) {
    if (_scenes.remove(owner) != null) _tell();
  }

  /// Later, because pages call this while the screen is being built.
  void _tell() => scheduleMicrotask(() {
    if (!_disposed) notifyListeners();
  });

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Paints the flow behind every page, so it carries on when pages change.
class FlowBackground extends StatefulWidget {
  const FlowBackground({super.key, required this.child});

  final Widget child;

  static FlowController of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_FlowScope>()!.controller;

  @override
  State<FlowBackground> createState() => _FlowBackgroundState();
}

class _FlowScope extends InheritedWidget {
  const _FlowScope({required this.controller, required super.child});

  final FlowController controller;

  @override
  bool updateShouldNotify(_FlowScope old) => controller != old.controller;
}

class _FlowBackgroundState extends State<FlowBackground>
    with TickerProviderStateMixin {
  final _controller = FlowController();

  /// The flow rises from the bottom once, when the app opens.
  late final _pour = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  late final _change = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
    value: 1,
  );
  FlowScene? _from;
  FlowScene? _to;

  FlowScene? get _scene {
    final from = _from;
    final to = _to;
    if (from == null || to == null) return to;
    return FlowScene.lerp(
      from,
      to,
      Curves.easeInOutCubic.transform(_change.value),
    );
  }

  @override
  void initState() {
    super.initState();
    _controller.addListener(_next);
  }

  void _next() {
    final next = _controller.current;
    if (next == null || next == _to) return;
    final still = MediaQuery.disableAnimationsOf(context);
    _from = _scene;
    _to = next;
    if (still) {
      _pour.value = 1;
      _change.value = 0; // A different value, so the new scene is painted.
      _change.value = 1;
    } else {
      if (_from == null) _pour.forward();
      _change.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _pour.dispose();
    _change.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _FlowScope(
    controller: _controller,
    child: Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            painter: _FlowPainter(
              scene: () => _scene,
              pour: _pour,
              repaint: Listenable.merge([_pour, _change]),
            ),
          ),
        ),
        widget.child,
      ],
    ),
  );
}

class _FlowPainter extends CustomPainter {
  _FlowPainter({required this.scene, required this.pour, super.repaint});

  final FlowScene? Function() scene;
  final Animation<double> pour;

  @override
  void paint(Canvas canvas, Size size) {
    final screen = Offset.zero & size;
    canvas.drawRect(
      screen,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF7FBFB), KashColors.mist, Color(0xFFDCEBED)],
        ).createShader(screen),
    );
    final s = scene();
    if (s == null) return;

    // How far a sheet still has to rise. The deeper ones arrive first.
    double below(double from) =>
        (size.height - s.top + 40) *
        (1 -
            Interval(
              from,
              from + 0.7,
              curve: Curves.easeOutCubic,
            ).transform(pour.value));

    // Three sheets of water, each a little deeper than the one above it.
    for (var sheet = 0; sheet < 3; sheet++) {
      final low = below(0.3 - sheet * 0.15);
      final edge = _edge(s, size.width, drop: sheet * s.height * 0.2 + low);
      final area = Path.from(edge)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
      final bounds = Rect.fromLTWH(
        0,
        s.top + sheet * 20 + low,
        size.width,
        s.height + 330,
      );
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              KashColors.lagoon.withValues(alpha: 0.34 * s.strength),
              KashColors.aqua.withValues(alpha: 0.26 * s.strength),
              KashColors.aqua.withValues(alpha: 0),
            ],
            stops: const [0, 0.5, 1],
          ).createShader(bounds),
      );
    }

    // The surface: full colour up to today, faint after it.
    final surface = _edge(s, size.width, drop: below(0.3));
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final today = size.width * s.now;
    canvas.drawPath(
      surface,
      line..color = KashColors.peacock.withValues(alpha: 0.18 * s.strength),
    );
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(0, 0, today, size.height))
      ..drawPath(
        surface,
        line
          ..shader = LinearGradient(
            colors: [
              KashColors.lagoon.withValues(alpha: 0.5 * s.strength),
              KashColors.peacock.withValues(alpha: s.strength),
            ],
          ).createShader(Rect.fromLTWH(0, 0, math.max(today, 1), 1)),
      )
      ..restore();

    if (s.limitOpacity > 0) _paintLimit(canvas, size, s);

    if (s.dot > 0) {
      final center = Offset(today, _heightAt(s, s.now));
      canvas
        ..drawCircle(center, 10 * s.dot, Paint()..color = Colors.white)
        ..drawCircle(
          center,
          6.5 * s.dot,
          Paint()..color = KashColors.marigold,
        );
    }
  }

  static void _paintLimit(Canvas canvas, Size size, FlowScene s) {
    final y = s.top + s.height * (1 - s.limit);
    final dash = Paint()
      ..color = KashColors.ink.withValues(alpha: 0.45 * s.limitOpacity)
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    for (var x = 20.0; x < size.width - 24; x += 9) {
      canvas.drawLine(Offset(x, y), Offset(x + 3, y), dash);
    }
    final label = TextPainter(
      text: TextSpan(
        text: 'Budget',
        style: type(
          14,
          color: KashColors.slate.withValues(alpha: s.limitOpacity),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label
      ..paint(canvas, Offset(20, y + 4))
      ..dispose();
  }

  static double _heightAt(FlowScene s, double x) {
    final at = x.clamp(0.0, 1.0) * (FlowScene.samples - 1);
    final i = math.min(at.floor(), FlowScene.samples - 2);
    final p = lerpDouble(s.points[i], s.points[i + 1], at - i)!;
    return s.top + s.height * (1 - p);
  }

  static Path _edge(FlowScene s, double width, {double drop = 0}) {
    const last = FlowScene.samples - 1;
    Offset at(int i) => Offset(
      width * i / last,
      s.top + s.height * (1 - s.points[i]) + drop,
    );
    final path = Path()..moveTo(at(0).dx, at(0).dy);
    // Halfway between two points the curve has no corner.
    for (var i = 1; i < last; i++) {
      final middle = Offset.lerp(at(i), at(i + 1), 0.5)!;
      path.quadraticBezierTo(at(i).dx, at(i).dy, middle.dx, middle.dy);
    }
    return path..lineTo(at(last).dx, at(last).dy);
  }

  @override
  bool shouldRepaint(_FlowPainter old) => false;
}

/// A page with the calm flow behind it.
class CalmPage extends StatefulWidget {
  const CalmPage({super.key, required this.child, this.shift = 0.3});

  final Widget child;

  /// Moves the wave sideways, so it travels when a page opens.
  final double shift;

  @override
  State<CalmPage> createState() => _CalmPageState();
}

class _CalmPageState extends State<CalmPage> {
  late final FlowController _flow = FlowBackground.of(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _show();
  }

  @override
  void didUpdateWidget(CalmPage old) {
    super.didUpdateWidget(old);
    _show();
  }

  void _show() => _flow.show(
    this,
    FlowScene.calm(
      top: MediaQuery.sizeOf(context).height * 0.42,
      height: 130,
      shift: widget.shift,
    ),
  );

  @override
  void dispose() {
    _flow.hide(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    body: BackdropGroup(child: widget.child),
  );
}

/// Counts up to [value] the first time, and from the old value after that.
class CountUp extends StatelessWidget {
  const CountUp({super.key, required this.value, required this.builder});

  final int value;
  final Widget Function(int value) builder;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: value.toDouble()),
    duration: motion(context, 900),
    curve: Curves.easeOutCubic,
    builder: (context, v, _) => builder(v.round()),
  );
}
