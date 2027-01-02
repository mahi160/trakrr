import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import 'diagnostics.dart';
import 'motion.dart';

/// The colours the app can be tinted with. White reads on [color]; [text] is
/// it lightened, to stay readable as small text. None is a status colour.
enum Accent {
  magenta('Magenta', Color(0xFFD6248A), Color(0xFFEE5FAE)),
  violet('Violet', Color(0xFF7650E0), Color(0xFFAC93FA)),
  blue('Blue', Color(0xFF2F62D9), Color(0xFF7FA6FF)),
  teal('Teal', Color(0xFF0C7F76), Color(0xFF35C8BA)),
  red('Red', Color(0xFFD12F45), Color(0xFFFF7384));

  const Accent(this.label, this.color, this.text);

  final String label;
  final Color color;
  final Color text;
}

/// The chosen [Accent], kept between starts.
class AccentChoice extends ValueNotifier<Accent> {
  AccentChoice() : super(Accent.magenta);

  static const _storage = FlutterSecureStorage();
  static const _key = 'accent';

  Future<void> load() async {
    try {
      final saved = await _storage.read(key: _key);
      value = Accent.values.asNameMap()[saved] ?? value;
    } catch (e) {
      diagnose('accent', e);
    }
  }

  Future<void> choose(Accent accent) async {
    value = accent;
    try {
      await _storage.write(key: _key, value: accent.name);
    } catch (e) {
      // Holds until the app is closed.
      diagnose('accent', e);
    }
  }
}

extension Accents on BuildContext {
  Color get accent => Theme.of(this).colorScheme.primary;
  Color get accentText => Theme.of(this).colorScheme.secondary;

  /// The greys of the app, each tinted with the accent.
  Color get background => Theme.of(this).scaffoldBackgroundColor;
  Color get surface => Theme.of(this).colorScheme.surfaceContainerHighest;
  Color get outline => Theme.of(this).colorScheme.outline;
}

const muted = Color(0xFF9B9A9F);

// What a status says: here, on its way, wanted.
const good = Color(0xFF45C486);
const busy = Color(0xFF5AA9FF);
const wanted = Color(0xFFF0A63A);

ThemeData buildTheme(Accent accent) {
  Color tinted(int grey, double amount) =>
      Color.alphaBlend(accent.color.withValues(alpha: amount), Color(grey));
  final background = tinted(0xFF141416, 0.045);
  final surface = tinted(0xFF1F1F22, 0.085);
  final outline = tinted(0xFF39393D, 0.17);
  final colors =
      ColorScheme.fromSeed(
        seedColor: accent.color,
        brightness: Brightness.dark,
      ).copyWith(
        primary: accent.color,
        secondary: accent.text,
        onPrimary: Colors.white,
        surface: background,
        onSurface: Colors.white,
        onSurfaceVariant: muted,
        surfaceContainerHighest: surface,
        outline: outline,
      );
  OutlineInputBorder border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(18),
    borderSide: BorderSide(color: color, width: 1.5),
  );
  return ThemeData(
    colorScheme: colors,
    fontFamily: 'SplineSans',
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
      enabledBorder: border(outline),
      focusedBorder: border(accent.color),
      border: border(outline),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 50),
        textStyle: const TextStyle(
          fontFamily: 'SplineSans',
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: surface,
      contentTextStyle: const TextStyle(
        fontFamily: 'SplineSans',
        color: Colors.white,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
    ),
  );
}
