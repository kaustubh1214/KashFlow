import 'package:material_ui/material_ui.dart';

/// Peacock and marigold on a cool mist. Marigold is only for "now" and for
/// things that need the user.
abstract final class KashColors {
  static const mist = Color(0xFFEAF2F3);
  static const ink = Color(0xFF0A2A33);
  static const slate = Color(0xFF45616A);
  static const peacock = Color(0xFF006577);
  static const lagoon = Color(0xFF16A3A6);
  static const aqua = Color(0xFF8ADAD3);
  static const marigold = Color(0xFFF5A31A);
  static const amber = Color(0xFF7D4A00);
  static const brick = Color(0xFFAD2F27);
  static const line = Color(0x140A2A33);
}

/// Text in Anek Latin. [weight] is 400 to 700 and [width] 75 to 125: wide for
/// headlines, normal for everything else.
TextStyle type(
  double size, {
  double weight = 500,
  double width = 100,
  Color? color,
  double? height,
}) => TextStyle(
  fontFamily: 'Anek Latin',
  fontSize: size,
  height: height,
  color: color,
  fontWeight: weight >= 700
      ? FontWeight.w700
      : weight >= 600
      ? FontWeight.w600
      : weight >= 500
      ? FontWeight.w500
      : FontWeight.w400,
  fontVariations: [FontVariation('wght', weight), FontVariation('wdth', width)],
);

/// Always bright, also when the phone is in dark mode.
ThemeData kashTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: KashColors.peacock,
    primary: KashColors.peacock,
    onPrimary: Colors.white,
    onSurface: KashColors.ink,
    onSurfaceVariant: KashColors.slate,
    error: KashColors.brick,
    surface: KashColors.mist,
  );
  final base = ThemeData(colorScheme: scheme, fontFamily: 'Anek Latin');
  final field = OutlineInputBorder(
    borderRadius: BorderRadius.circular(18),
    borderSide: const BorderSide(color: KashColors.line),
  );
  return base.copyWith(
    scaffoldBackgroundColor: KashColors.mist,
    textTheme: base.textTheme
        .apply(bodyColor: KashColors.ink, displayColor: KashColors.ink)
        .copyWith(
          bodyMedium: type(16, weight: 450, color: KashColors.ink, height: 1.35),
        ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: _FlowTransitions()},
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 56),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        textStyle: type(17, weight: 600),
        shape: const StadiumBorder(),
        disabledBackgroundColor: KashColors.peacock.withValues(alpha: 0.4),
        disabledForegroundColor: Colors.white,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(64, 48),
        textStyle: type(16, weight: 600),
        shape: const StadiumBorder(),
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.75),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
      labelStyle: type(16, color: KashColors.slate),
      hintStyle: type(16, weight: 400, color: KashColors.slate),
      errorMaxLines: 3,
      enabledBorder: field,
      border: field,
      focusedBorder: field.copyWith(
        borderSide: const BorderSide(color: KashColors.peacock, width: 2),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: KashColors.ink,
      contentTextStyle: type(15, color: Colors.white, height: 1.3),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: KashColors.peacock,
      linearTrackColor: KashColors.line,
    ),
  );
}

/// The old page fades and drifts back while the new one comes forward. Both
/// are see-through, so the flow behind them never jumps.
class _FlowTransitions extends PageTransitionsBuilder {
  const _FlowTransitions();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 420);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final enter = CurvedAnimation(
      parent: animation,
      curve: const Interval(0.25, 1, curve: Curves.easeOutCubic),
      reverseCurve: const Interval(0.25, 1, curve: Curves.easeInCubic),
    );
    final leave = CurvedAnimation(
      parent: secondaryAnimation,
      curve: const Interval(0, 0.35, curve: Curves.easeOut),
    );
    return FadeTransition(
      opacity: ReverseAnimation(leave),
      child: FadeTransition(
        opacity: enter,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.95, end: 1).animate(enter),
          child: child,
        ),
      ),
    );
  }
}
