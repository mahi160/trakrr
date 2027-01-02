import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'diagnostics.dart';
import 'posters.dart';
import 'theme.dart';

/// Colours [child] after a poster, blending in once they are known.
class PosterTheme extends StatefulWidget {
  const PosterTheme({
    super.key,
    required this.url,
    this.under,
    required this.child,
  });

  final String? url;

  /// The same picture, already on the screen.
  final ImageProvider? under;
  final Widget child;

  @override
  State<PosterTheme> createState() => _PosterThemeState();
}

class _PosterThemeState extends State<PosterTheme> {
  /// Worked out once for each picture.
  static final _found = <String, ColorScheme>{};

  /// Until then, no colour at all rather than one that is about to change.
  static final _plain = ColorScheme.fromSeed(
    seedColor: const Color(0xFF808080),
    brightness: Brightness.dark,
    dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
  );

  ColorScheme? _colors;
  ImageStream? _stream;
  late final _listener = ImageStreamListener(
    (image, _) {
      image.dispose();
      final provider = _provider;
      final url = widget.url;
      _stop();
      if (provider != null && url != null) unawaited(_read(provider, url));
    },
    // Without a picture the page keeps to grey.
    onError: (_, _) => _stop(),
  );
  ImageProvider? _provider;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _look();
  }

  @override
  void didUpdateWidget(PosterTheme old) {
    super.didUpdateWidget(old);
    if (old.url == widget.url) return;
    _stop();
    _look();
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  void _stop() {
    _stream?.removeListener(_listener);
    _stream = null;
  }

  void _look() {
    final url = widget.url;
    final known = _found[url];
    // The last colours stay until the next are read.
    if (known != null) _colors = known;
    if (url == null || known != null || _stream != null) return;
    _provider =
        widget.under ??
        Artwork(url: url, title: '', width: 60).provider(context);
    // Waited for here: reading colours gives up on a slow picture.
    _stream = _provider!.resolve(ImageConfiguration.empty)
      ..addListener(_listener);
  }

  Future<void> _read(ImageProvider provider, String url) async {
    try {
      final colors = await ColorScheme.fromImageProvider(
        provider: provider,
        brightness: Brightness.dark,
      );
      _found[url] = colors;
      if (mounted && url == widget.url) setState(() => _colors = colors);
    } catch (e) {
      diagnose('poster colours', e);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedTheme(
    data: posterTheme(_colors ?? _plain),
    duration: const Duration(milliseconds: 400),
    child: widget.child,
  );
}
