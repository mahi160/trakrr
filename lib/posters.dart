import 'package:material_ui/material_ui.dart';

import 'images.dart';
import 'marks.dart';
import 'media.dart';
import 'theme.dart';
import 'motion.dart';

/// [Marks] for every poster below it.
class Marked extends InheritedNotifier<ValueNotifier<Marks>> {
  const Marked({super.key, required super.notifier, required super.child});

  static Marks of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Marked>()?.notifier?.value ??
      Marks.empty;
}

/// A rounded remote image that falls back to the title. TMDB originals are
/// huge, so ask for a size close to what is drawn and decode no larger.
class Artwork extends StatelessWidget {
  const Artwork({
    super.key,
    required this.url,
    required this.title,
    required this.width,
    this.size = 'w342',
    this.radius = 14,
    this.decorative = false,
    this.under,
    this.named = true,
  });

  final String? url;

  /// Already on the screen somewhere, so shown while this one loads.
  final ImageProvider? under;
  final String title;
  final double width;
  final String size;
  final double radius;

  /// The title is written beside it, so it is not read out twice.
  final bool decorative;

  /// Writes the title where there is no picture; not when it is already below.
  final bool named;

  /// What draws this picture; null without a [url].
  ImageProvider? provider(BuildContext context) {
    final url = this.url;
    if (url == null) return null;
    final images = Images.of(context);
    return ResizeImage(
      CachedImage(
        url.replaceFirst('/t/p/original/', '/t/p/$size/'),
        images.store,
        images.client,
      ),
      width: (width * MediaQuery.devicePixelRatioOf(context)).round(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: context.surface,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: named
              ? Text(
                  title,
                  textAlign: TextAlign.center,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: muted,
                    fontWeight: FontWeight.w600,
                  ),
                )
              : const Icon(Icons.image_outlined, color: muted),
        ),
      ),
    );
    final image = provider(context);
    final under = this.under;
    final below = under == null
        ? ColoredBox(color: context.surface)
        : Image(image: under, fit: BoxFit.cover, gaplessPlayback: true);
    final Widget child;
    if (image == null) {
      child = fallback;
    } else {
      child = Image(
        image: image,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        semanticLabel: title,
        errorBuilder: (_, _, _) => under == null ? fallback : below,
        frameBuilder: (_, picture, frame, cached) => cached
            ? picture
            : Stack(
                fit: StackFit.expand,
                children: [
                  below,
                  AnimatedOpacity(
                    opacity: frame == null ? 0 : 1,
                    duration: const Duration(milliseconds: 200),
                    child: picture,
                  ),
                ],
              ),
      );
    }
    return ExcludeSemantics(
      excluding: decorative,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: child,
      ),
    );
  }
}

Color toneColor(Tone tone) => switch (tone) {
  Tone.good => good,
  Tone.busy => busy,
  Tone.wanted => wanted,
  Tone.quiet => muted,
};

/// A coloured dot and the word for it, so nothing rests on an icon or colour.
class StatusLabel extends StatelessWidget {
  const StatusLabel(this.status, {super.key, this.size = 11});

  final Status status;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = toneColor(status.tone);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            status.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: size,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

/// Room under a poster for its two lines, which grow with the system font. A
/// [plain] one has only its status.
double _metaHeight(BuildContext context, {bool plain = false}) {
  final text = MediaQuery.textScalerOf(context);
  return 14 + ((plain ? 0 : text.scale(13)) + text.scale(12)) * 1.55;
}

/// A whole poster, its name below, then where it stands or else its year.
class PosterCard extends StatelessWidget {
  const PosterCard({
    super.key,
    required this.media,
    required this.width,
    required this.onTap,
    this.library = false,
    this.plain = false,
  });

  final Media media;

  /// Among your own titles, so that one is fine goes without saying.
  final bool library;

  /// The poster and what is wrong with it, without the name.
  final bool plain;

  final double width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final marks = Marked.of(context);
    final seen = marks.watched.find(media);
    final found = marks.statusOf(media);
    final status = library && found?.tone == Tone.good ? null : found;
    return SizedBox(
      width: width,
      child: Semantics(
        button: true,
        label: media.title,
        child: FlyingCard(
          onTap: onTap,
          onHold: marks.copyOf(media) == null
              ? PosterHold.of(context, media)
              : null,
          builder: (context, picture) {
            final poster = SizedBox(
              width: width,
              height: width * 1.5,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  picture(
                    Artwork(
                      url: media.poster,
                      title: media.title,
                      width: width,
                      decorative: true,
                      named: plain,
                    ),
                  ),
                  // A film left half way; what is watched goes unmarked.
                  if (media.isMovie &&
                      !(seen?.played ?? false) &&
                      (seen?.progress ?? 0) > 0)
                    Positioned(
                      left: 8,
                      right: 8,
                      bottom: 8,
                      child: LinearProgressIndicator(
                        value: seen!.progress,
                        minHeight: 4,
                        backgroundColor: Colors.black54,
                      ),
                    ),
                ],
              ),
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                poster,
                const SizedBox(height: 8),
                // The card is read out by its name already.
                if (!plain)
                  ExcludeSemantics(
                    child: Text(
                      media.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                if (status != null)
                  StatusLabel(status)
                else if (!plain && !library)
                  Text(
                    media.meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: muted, fontSize: 12),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class PosterRail extends StatelessWidget {
  const PosterRail({
    super.key,
    required this.items,
    required this.onOpen,
    this.plain = false,
    this.width = 122,
    this.swipeable = false,
  });

  final double width;

  /// Whether the title page opened from here goes on to the next one.
  final bool swipeable;

  /// Your own titles, shown as posters alone unless something is wrong.
  final bool plain;

  final List<Media> items;
  final void Function(Media) onOpen;

  /// How tall a rail of posters [width] wide is.
  static double heightFor(
    BuildContext context,
    double width, {
    bool plain = false,
  }) => width * 1.5 + _metaHeight(context, plain: plain);

  @override
  Widget build(BuildContext context) {
    final rail = SizedBox(
      height: heightFor(context, width, plain: plain),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: gutter),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) => Enter(
          order: i + 1,
          from: const Offset(48, 0),
          child: PosterCard(
            media: items[i],
            width: width,
            library: plain,
            plain: plain,
            onTap: () => onOpen(items[i]),
          ),
        ),
      ),
    );
    return swipeable ? Swipeable(items: items, child: rail) : rail;
  }
}

/// Three-across poster grid, scrolling under the bars.
class PosterGrid extends StatelessWidget {
  const PosterGrid({
    super.key,
    required this.items,
    required this.onOpen,
    this.header,
    this.library = false,
  });

  /// Your own titles; see [PosterCard.library].
  final bool library;

  final List<Media> items;
  final void Function(Media) onOpen;

  /// Scrolls away with the grid.
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - gutter * 2 - 24) / 3;
        return CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverPadding(
              padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
            ),
            if (header != null) SliverToBoxAdapter(child: header),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                gutter,
                12,
                gutter,
                MediaQuery.paddingOf(context).bottom + 16,
              ),
              sliver: SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisExtent: width * 1.5 + _metaHeight(context),
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 16,
                ),
                itemCount: items.length,
                itemBuilder: (context, i) => Enter(
                  // Across and down, like a wave.
                  order: i % 3 + i ~/ 3,
                  child: PosterCard(
                    media: items[i],
                    width: width,
                    library: library,
                    onTap: () => onOpen(items[i]),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
