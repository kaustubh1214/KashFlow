import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

/// Soft colour behind the glass. Plain gradients, so it costs almost nothing.
class GlassBackground extends StatelessWidget {
  const GlassBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFEAF4FF), Color(0xFFF4FBF8), Color(0xFFFFF6EF)],
      ),
    ),
    child: Stack(
      fit: StackFit.expand,
      children: [
        const Positioned(
          top: -120,
          right: -90,
          child: _Glow(size: 360, color: Color(0xFF7CC4FF)),
        ),
        const Positioned(
          top: 180,
          left: -140,
          child: _Glow(size: 340, color: Color(0xFF7FE3C0)),
        ),
        const Positioned(
          bottom: -120,
          right: -80,
          child: _Glow(size: 340, color: Color(0xFFFFC9A3)),
        ),
        child,
      ],
    ),
  );
}

class _Glow extends StatelessWidget {
  const _Glow({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color.withValues(alpha: 0.55), color.withValues(alpha: 0)],
        ),
      ),
    ),
  );
}

/// A frosted panel. Real blur is slow on budget phones, so [blur] is only on
/// for a few fixed panels. Panels in a long list keep the look without it.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = 28,
    this.blur = false,
  });

  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final bool blur;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    final panel = Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: shape,
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: blur ? 0.72 : 0.82),
            Colors.white.withValues(alpha: blur ? 0.48 : 0.62),
          ],
        ),
      ),
      child: child,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: const [
          BoxShadow(
            color: Color(0x141B4B8A),
            blurRadius: 28,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: blur
            ? BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: panel,
              )
            : panel,
      ),
    );
  }
}

/// [ms] milliseconds, or none when the phone is set to reduce animations.
Duration motion(BuildContext context, int ms) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : Duration(milliseconds: ms);

/// Fades and lifts its child into place once. Later items start a little
/// later. Shows at once when the phone is set to reduce animations.
class Reveal extends StatelessWidget {
  const Reveal({super.key, required this.child, this.order = 0});

  final Widget child;
  final int order;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final delay = 60 * order.clamp(0, 8);
    final total = 420 + delay;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(delay / total, 1, curve: Curves.easeOutCubic),
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 18 * (1 - t)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
