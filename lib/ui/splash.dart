import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'glass.dart';
import 'theme.dart';

/// The opening animation: a coin draws itself, a flow line runs through it,
/// then the name appears. Calls [onDone] once it has finished.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onDone();
      });
    } else {
      _controller.forward().whenComplete(() {
        if (mounted) widget.onDone();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _part(double from, double to) =>
      Interval(from, to, curve: Curves.easeOutCubic).transform(
        _controller.value,
      );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: GlassBackground(
      child: Center(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final name = _part(0.5, 0.85);
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Transform.scale(
                  scale: 0.86 + 0.14 * _part(0, 0.5),
                  child: Glass(
                    blur: true,
                    radius: 36,
                    padding: const EdgeInsets.all(22),
                    child: CustomPaint(
                      size: const Size.square(76),
                      painter: _CoinPainter(
                        ring: _part(0, 0.5),
                        flow: _part(0.25, 0.7),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Opacity(
                  opacity: name,
                  child: Transform.translate(
                    offset: Offset(0, 14 * (1 - name)),
                    child: const Column(
                      children: [
                        Text(
                          'KashFlow',
                          style: TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.8,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Your spending, written for you',
                          style: TextStyle(color: KashColors.muted),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _CoinPainter extends CustomPainter {
  const _CoinPainter({required this.ring, required this.flow});

  final double ring;
  final double flow;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = size.width * 0.1
      ..shader = const LinearGradient(
        colors: [KashColors.greenBright, KashColors.blue],
      ).createShader(bounds);

    canvas.drawArc(
      bounds.deflate(paint.strokeWidth / 2),
      -math.pi / 2,
      2 * math.pi * ring,
      false,
      paint,
    );

    // One smooth wave from left to right, inside the coin.
    if (flow <= 0) return;
    final left = size.width * 0.27;
    final width = size.width * 0.46;
    final path = Path();
    const steps = 40;
    for (var i = 0; i <= steps * flow; i++) {
      final x = i / steps;
      final point = Offset(
        left + width * x,
        size.height / 2 - math.sin(x * 2 * math.pi) * size.height * 0.13,
      );
      i == 0
          ? path.moveTo(point.dx, point.dy)
          : path.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_CoinPainter old) => old.ring != ring || old.flow != flow;
}
