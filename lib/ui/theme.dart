import 'package:material_ui/material_ui.dart';

abstract final class KashColors {
  static const ink = Color(0xFF16243B);
  static const muted = Color(0xFF55637A);
  static const green = Color(0xFF07805F);
  static const greenBright = Color(0xFF12B886);
  static const blue = Color(0xFF2F6BFF);
  static const coral = Color(0xFFC93A4B);
  static const amber = Color(0xFF9A5B00);
}

/// Always bright, also when the phone is in dark mode.
ThemeData kashTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: KashColors.green,
    primary: KashColors.green,
    onSurface: KashColors.ink,
  );
  final base = ThemeData(colorScheme: scheme);
  return base.copyWith(
    scaffoldBackgroundColor: const Color(0xFFF3F8FF),
    textTheme: base.textTheme.apply(
      bodyColor: KashColors.ink,
      displayColor: KashColors.ink,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 54),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(64, 48),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
  );
}

IconData categoryIcon(String category) => switch (category) {
  'Food' => Icons.restaurant_rounded,
  'Groceries' => Icons.local_grocery_store_rounded,
  'Travel' => Icons.directions_car_rounded,
  'Shopping' => Icons.shopping_bag_rounded,
  'Bills' => Icons.receipt_long_rounded,
  'Rent' => Icons.home_rounded,
  'Health' => Icons.favorite_rounded,
  'Entertainment' => Icons.movie_rounded,
  'Education' => Icons.school_rounded,
  _ => Icons.payments_rounded,
};

Color categoryColor(String category) => switch (category) {
  'Food' => const Color(0xFFE8590C),
  'Groceries' => const Color(0xFF2B8A3E),
  'Travel' => const Color(0xFF1C6FE0),
  'Shopping' => const Color(0xFFC2255C),
  'Bills' => const Color(0xFF7048E8),
  'Rent' => const Color(0xFF0B7285),
  'Health' => const Color(0xFFD6336C),
  'Entertainment' => const Color(0xFF9C36B5),
  'Education' => const Color(0xFF3B5BDB),
  _ => const Color(0xFF55637A),
};
