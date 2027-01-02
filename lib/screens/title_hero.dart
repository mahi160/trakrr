import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../glass.dart';
import '../media.dart';
import '../motion.dart';
import '../theme.dart';
import '../widgets.dart';
import 'details_widgets.dart';

/// The top of a title page: the whole poster between the buttons, over its own
/// colours, and the name below. Nothing is cropped or laid over the picture,
/// so any poster will do.
class TitleHero extends StatelessWidget {
  const TitleHero({
    super.key,
    required this.media,
    required this.url,
    this.flight,
    this.children = const [],
  });

  final Media media;
  final String? url;
  final Tapped? flight;

  /// What follows the name.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    // The bar's height is in the padding, and the poster goes up beside it.
    final top = max(
      0.0,
      MediaQuery.paddingOf(context).top - GlassBar.height + 8,
    );
    // Clear of the buttons, and short enough to leave the rest in view.
    final width = min(size.width - 140, size.height * 0.3).clamp(100.0, 340.0);
    final colors = Theme.of(context).colorScheme;
    return Stack(
      children: [
        if (url case final url?)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Backdrop(
              url: url,
              under: flight?.image,
              height: top + width * 1.5 + 60,
            ),
          ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: top),
            Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x80000000),
                      blurRadius: 40,
                      offset: Offset(0, 18),
                    ),
                  ],
                ),
                child: SizedBox(
                  width: width,
                  height: width * 1.5,
                  child: Flight(
                    tag: flight?.tag,
                    child: Artwork(
                      url: url,
                      under: flight?.image,
                      title: media.title,
                      decorative: true,
                      width: width,
                      size: 'w780',
                      radius: 20,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Rises(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TitleName(media.title),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            media.kind,
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        for (final rating in media.headlineRatings)
                          Padding(
                            padding: const EdgeInsets.only(left: 14),
                            child: _Rating(rating.source, rating.value),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            ...children,
          ],
        ),
      ],
    );
  }
}

/// A title's name, large; smaller the longer it is.
class TitleName extends StatelessWidget {
  const TitleName(this.name, {super.key});

  final String name;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    // Already large.
    maxScaleFactor: 1.3,
    child: Text(
      name,
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontFamily: display,
        fontSize: switch (name.length) {
          <= 10 => 66,
          <= 24 => 52,
          _ => 40,
        },
        height: 1,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

class _Rating extends StatelessWidget {
  const _Rating(this.source, this.value);

  final String source;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tomato = source == 'Rotten';
    return Semantics(
      label: '${tomato ? 'Rotten Tomatoes' : source} $value',
      excludeSemantics: true,
      child: Row(
        children: [
          if (tomato)
            CustomPaint(
              size: const Size.square(16),
              // Below 60% is what Rotten Tomatoes calls rotten.
              painter: _Tomato(fresh: int.parse(value.split('%').first) >= 60),
            )
          else
            Icon(
              Icons.star_rounded,
              size: 18,
              color: Theme.of(context).colorScheme.primary,
            ),
          SizedBox(width: tomato ? 5 : 4),
          Text(
            value,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

/// A tomato, red when fresh and green when rotten.
class _Tomato extends CustomPainter {
  const _Tomato({required this.fresh});

  final bool fresh;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    canvas.drawOval(
      Rect.fromLTRB(w * 0.04, w * 0.2, w * 0.96, w),
      Paint()..color = Color(fresh ? 0xFFFA4B32 : 0xFF8A9A3A),
    );
    // Its leaves, and the stalk.
    final leaves = Path()
      ..moveTo(w * 0.5, w * 0.25)
      ..lineTo(w * 0.56, 0)
      ..lineTo(w * 0.62, w * 0.18)
      ..lineTo(w * 0.84, w * 0.17)
      ..lineTo(w * 0.66, w * 0.3)
      ..lineTo(w * 0.72, w * 0.46)
      ..lineTo(w * 0.5, w * 0.34)
      ..lineTo(w * 0.28, w * 0.46)
      ..lineTo(w * 0.34, w * 0.3)
      ..lineTo(w * 0.16, w * 0.17)
      ..lineTo(w * 0.42, w * 0.2)
      ..close();
    canvas.drawPath(leaves, Paint()..color = const Color(0xFF3FAE49));
  }

  @override
  bool shouldRepaint(_Tomato old) => old.fresh != fresh;
}
