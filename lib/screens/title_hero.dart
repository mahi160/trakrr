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
    final rating = media.ratings.firstOrNull;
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
                        if (rating != null)
                          Semantics(
                            label: '${rating.source} ${rating.value}',
                            excludeSemantics: true,
                            child: Row(
                              children: [
                                Icon(
                                  Icons.star_rounded,
                                  size: 18,
                                  color: colors.primary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  rating.value,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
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
