import 'dart:ui' show PathMetric, lerpDouble;

import 'package:material_ui/material_ui.dart';

import 'flow.dart';
import 'theme.dart';

/// The opening: the flow pours in, the K draws itself, and the name opens out
/// from narrow to wide. The flow then turns into the first screen's curve.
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
    duration: const Duration(milliseconds: 1700),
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

  double _part(double from, double to) => Interval(
    from,
    to,
    curve: Curves.easeInOutCubic,
  ).transform(_controller.value);

  @override
  Widget build(BuildContext context) => CalmPage(
    shift: 0,
    child: Align(
      alignment: const Alignment(0, -0.38),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final name = _part(0.35, 0.8);
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CustomPaint(
                size: const Size.square(84),
                painter: KMark(drawn: _part(0, 0.6)),
              ),
              const SizedBox(height: 18),
              Opacity(
                opacity: name,
                child: Text(
                  'KashFlow',
                  style: type(
                    44,
                    weight: 650,
                    width: lerpDouble(75, 116, name)!,
                    color: KashColors.ink,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

/// The logo: a K whose arms are money coming in and flowing on.
class KMark extends CustomPainter {
  const KMark({this.drawn = 1, this.color = KashColors.peacock});

  final double drawn;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 48);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    final stem = Path()
      ..moveTo(10, 6)
      ..lineTo(10, 42);
    final into = Path()
      ..moveTo(39, 6)
      ..cubicTo(39, 18, 28, 24, 13, 24);
    final onward = Path()
      ..moveTo(13, 24)
      ..cubicTo(28, 24, 39, 30, 39, 42);
    _draw(canvas, onward, pen..color = color, 0.55, 1);
    _draw(canvas, into, pen..color = KashColors.marigold, 0.25, 0.7);
    _draw(canvas, stem, pen..color = color, 0, 0.4);
  }

  void _draw(Canvas canvas, Path path, Paint pen, double from, double to) {
    final part = ((drawn - from) / (to - from)).clamp(0.0, 1.0);
    if (part == 0) return;
    for (final PathMetric metric in path.computeMetrics()) {
      canvas.drawPath(metric.extractPath(0, metric.length * part), pen);
    }
  }

  @override
  bool shouldRepaint(KMark old) => old.drawn != drawn || old.color != color;
}
