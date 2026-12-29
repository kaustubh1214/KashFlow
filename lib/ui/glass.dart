import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// [ms] milliseconds, or none when the phone is set to reduce animations.
Duration motion(BuildContext context, int ms) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : Duration(milliseconds: ms);

/// Blurs what is behind and makes its colours richer, like thick glass.
final _frost = ImageFilter.compose(
  outer: const ColorFilter.matrix([
    1.42, -0.36, -0.06, 0, 0, //
    -0.14, 1.21, -0.07, 0, 0, //
    -0.14, -0.36, 1.50, 0, 0, //
    0, 0, 0, 1, 0, //
  ]),
  inner: ImageFilter.blur(sigmaX: 22, sigmaY: 22, tileMode: TileMode.mirror),
);

/// A glass panel with a bright rim.
///
/// Panels under one [BackdropGroup] share a single blur, which keeps long
/// lists smooth. A [floating] panel blurs by itself, so it also shows the
/// panels that pass behind it.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = 26,
    this.floating = false,
    this.clear = 0.44,
  });

  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final bool floating;

  /// How white the glass is, from 0 to 1.
  final double clear;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    final panel = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: (clear + 0.2).clamp(0, 1)),
            Colors.white.withValues(alpha: clear),
          ],
        ),
      ),
      child: Padding(padding: padding, child: child),
    );
    return CustomPaint(
      foregroundPainter: _Rim(radius),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: shape,
          boxShadow: [
            BoxShadow(
              color: KashColors.ink.withValues(alpha: floating ? 0.16 : 0.07),
              blurRadius: floating ? 30 : 22,
              // Only outside, or the shadow would show through the glass.
              blurStyle: BlurStyle.outer,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: shape,
          child: floating
              ? BackdropFilter(filter: _frost, child: panel)
              : BackdropFilter.grouped(filter: _frost, child: panel),
        ),
      ),
    );
  }
}

/// Light catching the edge: bright at the top left, faint on the sides, and a
/// little again at the bottom right.
class _Rim extends CustomPainter {
  const _Rim(this.radius);

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        bounds.deflate(0.6),
        Radius.circular(radius - 0.6),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFFFFFFF),
            Color(0x66FFFFFF),
            Color(0x40FFFFFF),
            Color(0xCCFFFFFF),
          ],
          stops: [0, 0.35, 0.7, 1],
        ).createShader(bounds),
    );
  }

  @override
  bool shouldRepaint(_Rim old) => old.radius != radius;
}

/// Shrinks a little while a finger is on it.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.onTap,
    required this.child,
    this.label,
    this.selected,
  });

  final VoidCallback? onTap;
  final Widget child;

  /// Read out by screen readers, for buttons that only show an icon.
  final String? label;
  final bool? selected;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    enabled: widget.onTap != null,
    label: widget.label,
    selected: widget.selected,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onTapDown: widget.onTap == null ? null : (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      child: AnimatedScale(
        scale: _down ? 0.96 : 1,
        duration: motion(context, 140),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    ),
  );
}

/// A round glass button with one icon.
class GlassButton extends StatelessWidget {
  const GlassButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    label: label,
    child: Glass(
      radius: 24,
      padding: EdgeInsets.zero,
      child: SizedBox.square(
        dimension: 48,
        child: Icon(icon, size: 23, color: KashColors.ink),
      ),
    ),
  );
}

/// An amount at the end of a row. With very large text it shrinks instead of
/// pushing the name away.
class RowAmount extends StatelessWidget {
  const RowAmount(this.text, {super.key, required this.style, this.share = 0.4});

  final String text;
  final TextStyle style;

  /// The most it may take of the screen's width.
  final double share;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxWidth: MediaQuery.sizeOf(context).width * share,
    ),
    child: FittedBox(fit: BoxFit.scaleDown, child: Text(text, style: style)),
  );
}

/// Opens [child] on a glass sheet that floats just above the bottom edge.
Future<T?> showGlassSheet<T>(BuildContext context, Widget child) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      elevation: 0,
      backgroundColor: Colors.transparent,
      barrierColor: KashColors.ink.withValues(alpha: 0.32),
      sheetAnimationStyle: AnimationStyle(
        duration: motion(context, 420),
        reverseDuration: motion(context, 260),
        curve: Curves.easeOutCubic,
      ),
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(
          10,
          10,
          10,
          10 +
              MediaQuery.viewInsetsOf(context).bottom +
              MediaQuery.viewPaddingOf(context).bottom,
        ),
        child: Glass(
          floating: true,
          radius: 34,
          clear: 0.84,
          padding: EdgeInsets.zero,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 26, 22, 16),
            child: child,
          ),
        ),
      ),
    );

/// Asks before something that can't be undone. True only for a clear yes.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String text,
  required String yes,
  required String no,
}) async =>
    await showGlassSheet<bool>(
      context,
      Builder(
        builder: (context) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: type(24, weight: 600, width: 108)),
            const SizedBox(height: 10),
            Text(text, style: type(16, weight: 450, height: 1.4)),
            const SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: KashColors.brick,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: Text(yes),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(no),
            ),
          ],
        ),
      ),
    ) ??
    false;

void toast(ScaffoldMessengerState messenger, String text) => messenger
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));
