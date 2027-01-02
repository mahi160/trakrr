import 'package:material_ui/material_ui.dart';

import 'media.dart';
import 'posters.dart';

/// Tappable, and dips while it is pressed.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.onTap,
    required this.child,
    this.onHold,
  });

  final VoidCallback onTap;
  final VoidCallback? onHold;
  final Widget child;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: _down ? 0.95 : 1,
    duration: const Duration(milliseconds: 120),
    curve: Curves.easeOut,
    child: InkWell(
      onTap: widget.onTap,
      onLongPress: widget.onHold,
      onHighlightChanged: (down) => setState(() => _down = down),
      borderRadius: BorderRadius.circular(12),
      child: widget.child,
    ),
  );
}

/// What holding a poster does. Above the navigator, so every page has it.
class PosterHold extends InheritedWidget {
  const PosterHold({super.key, required this.handler, required super.child});

  final ValueNotifier<void Function(Media)?> handler;

  /// For a title not in the library; null when nothing would happen.
  static VoidCallback? of(BuildContext context, Media media) {
    final handler = context
        .getInheritedWidgetOfExactType<PosterHold>()
        ?.handler;
    if (handler?.value == null || media.inLibrary) return null;
    return () => handler!.value?.call(media);
  }

  @override
  bool updateShouldNotify(PosterHold old) => handler != old.handler;
}

/// The picture that was tapped: where it flies from, and what it shows.
typedef Tapped = ({
  Object? tag,
  String? url,
  ImageProvider? image,
  // The row it was in, when the title page can be swiped through it.
  List<Media>? among,
});

/// A row whose titles can be swiped through on the title page.
class Swipeable extends StatelessWidget {
  const Swipeable({super.key, required this.items, required this.child});

  final List<Media> items;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

Tapped? _tapped;

/// The tapped picture, once: a page opened any other way has none.
Tapped? takeFlight() {
  final tapped = _tapped;
  _tapped = null;
  return tapped;
}

/// A poster that grows into its title page. Each has a tag of its own, as one
/// title can be on a page twice.
class FlyingCard extends StatefulWidget {
  const FlyingCard({
    super.key,
    required this.onTap,
    required this.builder,
    this.onHold,
  });

  final VoidCallback onTap;
  final VoidCallback? onHold;

  /// [picture] wraps what flies.
  final Widget Function(
    BuildContext context,
    Widget Function(Artwork art) picture,
  )
  builder;

  @override
  State<FlyingCard> createState() => _FlyingCardState();
}

class _FlyingCardState extends State<FlyingCard> {
  final _tag = UniqueKey();
  Artwork? _art;

  @override
  Widget build(BuildContext context) => Pressable(
    onHold: widget.onHold,
    onTap: () {
      _tapped = (
        tag: _tag,
        url: _art?.url,
        image: _art?.provider(context),
        among: context.findAncestorWidgetOfExactType<Swipeable>()?.items,
      );
      widget.onTap();
    },
    child: widget.builder(context, (art) {
      _art = art;
      return Flight(tag: _tag, child: art);
    }),
  );
}

/// One end of a poster's flight.
class Flight extends StatelessWidget {
  const Flight({super.key, required this.tag, required this.child});

  final Object? tag;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tag = this.tag;
    if (tag == null) return child;
    return Hero(
      tag: tag,
      // The small picture flies both ways: the large one may still be loading.
      flightShuttleBuilder: (_, _, direction, from, to) =>
          ((direction == HeroFlightDirection.push ? from : to).widget as Hero)
              .child,
      child: child,
    );
  }
}

/// A page fades in over the one before it, which stays as it is until covered:
/// nothing blinks, and a flying poster is all that moves.
class CoverTransition extends PageTransitionsBuilder {
  const CoverTransition();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 260);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => FadeTransition(
    opacity: animation.drive(CurveTween(curve: Curves.easeOut)),
    child: child,
  );
}

/// Makes room for what arrives late, rather than jumping.
class Grows extends StatelessWidget {
  const Grows({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSize(
    duration: const Duration(milliseconds: 220),
    curve: Curves.easeOutCubic,
    alignment: Alignment.topCenter,
    child: SizedBox(width: double.infinity, child: child),
  );
}
