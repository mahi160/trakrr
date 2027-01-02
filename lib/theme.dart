import 'package:material_ui/material_ui.dart';

import 'motion.dart';

extension Accents on BuildContext {
  Color get accent => Theme.of(this).colorScheme.primary;
  Color get accentText => Theme.of(this).colorScheme.secondary;

  /// The greys of the app; a title page tints them after its poster.
  Color get background => Theme.of(this).scaffoldBackgroundColor;
  Color get surface => Theme.of(this).colorScheme.surfaceContainerHighest;
  Color get outline => Theme.of(this).colorScheme.outline;
}

const muted = Color(0xFF9B9A9F);

// What a status says: here, on its way, wanted.
const good = Color(0xFF45C486);
const busy = Color(0xFF5AA9FF);
const wanted = Color(0xFFF0A63A);

/// The page's margin, left and right.
const gutter = 20.0;

/// The face of names, dates and headings.
const display = 'BigShoulders';

/// The app's own colour. A title page takes its poster's instead.
const fuchsia = Color(0xFFD6248A);

/// Near black, for what has no artwork to colour it. [fuchsia] marks only what
/// is chosen, switched on or to be done next; the greys stay grey.
ThemeData buildTheme() => _theme(
  ColorScheme.fromSeed(
    seedColor: fuchsia,
    brightness: Brightness.dark,
  ).copyWith(
    primary: fuchsia,
    // Lightened, to stay readable as small text.
    secondary: const Color(0xFFEE5FAE),
    onPrimary: Colors.white,
    secondaryContainer: Color.alphaBlend(
      fuchsia.withValues(alpha: 0.22),
      const Color(0xFF1C1C1F),
    ),
    onSecondaryContainer: Colors.white,
    surface: const Color(0xFF0E0E10),
    onSurface: Colors.white,
    onSurfaceVariant: muted,
    surfaceContainerHighest: const Color(0xFF1C1C1F),
    outline: const Color(0xFF34343A),
  ),
);

ThemeData posterTheme(ColorScheme colors) => _theme(
  colors.copyWith(
    // Small text in colour reads as it is on these.
    secondary: colors.primary,
    surfaceContainerHighest: colors.surfaceContainerHigh,
    outline: colors.outlineVariant,
  ),
);

ThemeData _theme(ColorScheme colors) {
  const font = 'Figtree';
  final background = colors.surface;
  final surface = colors.surfaceContainerHighest;
  OutlineInputBorder border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(28),
    borderSide: BorderSide(color: color, width: 1.5),
  );
  return ThemeData(
    colorScheme: colors,
    fontFamily: font,
    scaffoldBackgroundColor: background,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: CoverTransition()},
    ),
    // Headers are glass: the bar itself paints nothing.
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: background,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      enabledBorder: border(colors.outline),
      focusedBorder: border(colors.primary),
      border: border(colors.outline),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 50),
        textStyle: const TextStyle(
          fontFamily: font,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: surface,
      contentTextStyle: const TextStyle(fontFamily: font, color: Colors.white),
    ),
    popupMenuTheme: PopupMenuThemeData(color: surface),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
    ),
  );
}
