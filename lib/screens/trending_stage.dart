import 'package:material_ui/material_ui.dart';

import '../media.dart';
import '../motion.dart';
import '../poster_theme.dart';
import '../theme.dart';
import '../widgets.dart';
import 'details_widgets.dart';

/// Trending, one wide banner at a time: swipe for the next, tap to open it, or
/// add it from here.
class TrendingStage extends StatefulWidget {
  const TrendingStage({
    super.key,
    required this.items,
    required this.onOpen,
    required this.onShown,
  });

  /// How tall the banner is: the shape of the wide pictures, so none is cut.
  static double bannerHeight(Size screen) =>
      ((screen.width - gutter * 2) * 9 / 16).clamp(0, screen.height * 0.35);

  final List<Media> items;
  final void Function(Media) onOpen;

  /// Told of the picture in front, for the colours behind the page.
  final ValueChanged<String?> onShown;

  @override
  State<TrendingStage> createState() => _TrendingStageState();
}

class _TrendingStageState extends State<TrendingStage> {
  static const _gap = 12.0;

  PageController? _pages;
  double _screen = 0;
  int _page = 0;

  @override
  void dispose() {
    _pages?.dispose();
    super.dispose();
  }

  /// A page as wide as the banner and half the gap each side of it.
  PageController _controller(double screen) {
    if (_pages != null && screen == _screen) return _pages!;
    _screen = screen;
    final old = _pages;
    // Still attached until this build is through.
    WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
    return _pages = PageController(
      initialPage: _page,
      viewportFraction: (screen - gutter * 2 + _gap) / screen,
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final size = MediaQuery.sizeOf(context);
    final height = TrendingStage.bannerHeight(size);
    // The list can shrink, as when one is added or hidden.
    final page = _page.clamp(0, items.length - 1);
    final shown = items[page].fanart;
    // Not while building: it repaints what is behind this.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onShown(shown);
    });
    return SizedBox(
      // Room for the shadow.
      height: height + 12,
      child: Swipeable(
        items: items,
        child: PageView.builder(
          controller: _controller(size.width),
          clipBehavior: Clip.none,
          itemCount: items.length,
          onPageChanged: (i) => setState(() => _page = i),
          itemBuilder: (context, i) => Padding(
            padding: const EdgeInsets.fromLTRB(_gap / 2, 0, _gap / 2, 12),
            child: AnimatedScale(
              scale: i == page ? 1 : 0.92,
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOutCubic,
              child: TrendingBanner(
                media: items[i],
                onTap: () => widget.onOpen(items[i]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A title's wide picture with its name on it. One without is given its poster
/// blurred to colour, as the name is written either way.
class TrendingBanner extends StatelessWidget {
  const TrendingBanner({super.key, required this.media, required this.onTap});

  final Media media;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hold = PosterHold.of(context, media);
    final wide = media.wide;
    final rating = media.ratings.firstOrNull;
    const radius = BorderRadius.all(Radius.circular(22));
    const quiet = TextStyle(
      color: Colors.white70,
      fontSize: 13,
      fontWeight: FontWeight.w600,
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        Semantics(
          button: true,
          label: media.title,
          // No picture is handed over to fly: this one is the wrong shape.
          child: FlyingCard(
            onTap: onTap,
            onHold: hold,
            builder: (context, _) => DecoratedBox(
              decoration: const BoxDecoration(
                borderRadius: radius,
                boxShadow: [
                  BoxShadow(
                    color: Color(0x66000000),
                    blurRadius: 18,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: radius,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (wide != null)
                      Artwork(
                        url: wide,
                        title: media.title,
                        width: MediaQuery.sizeOf(context).width,
                        size: 'w1280',
                        radius: 0,
                        named: false,
                        decorative: true,
                      )
                    else if (media.poster case final poster?)
                      Backdrop(url: poster, height: double.infinity)
                    else
                      ColoredBox(color: context.surface),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: [0.35, 1],
                          colors: [Colors.transparent, Color(0xD9000000)],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 16,
                      // Clear of the button.
                      right: hold == null ? 16 : 80,
                      bottom: 12,
                      child: ExcludeSemantics(
                        // The banner does not grow with the text.
                        child: MediaQuery.withClampedTextScaling(
                          maxScaleFactor: 1.3,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                media.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: display,
                                  color: Colors.white,
                                  fontSize: 32,
                                  height: 1.1,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      media.kind,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: quiet,
                                    ),
                                  ),
                                  if (rating != null) ...[
                                    const SizedBox(width: 10),
                                    const Icon(
                                      Icons.star_rounded,
                                      size: 15,
                                      color: Colors.white70,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(rating.value, style: quiet),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (hold != null)
          Positioned(
            right: 12,
            bottom: 12,
            // In the colours of the picture it is on.
            child: PosterTheme(
              url: media.fanart,
              child: IconButton.filled(
                tooltip: 'Add ${media.title}',
                onPressed: hold,
                iconSize: 28,
                style: IconButton.styleFrom(fixedSize: const Size.square(52)),
                icon: const Icon(Icons.add),
              ),
            ),
          ),
      ],
    );
  }
}
