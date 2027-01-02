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

/// A page fades and slides up over the one before it, which stays as it is
/// until covered: nothing blinks.
class CoverTransition extends PageTransitionsBuilder {
  const CoverTransition();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 360);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => FadeTransition(
    opacity: animation.drive(
      CurveTween(curve: const Interval(0, 0.7, curve: Curves.easeOut)),
    ),
    child: SlideTransition(
      position: animation.drive(
        Tween(
          begin: const Offset(0, 0.06),
          end: Offset.zero,
        ).chain(CurveTween(curve: Curves.easeOutCubic)),
      ),
      child: child,
    ),
  );
}

/// What brings the parts of a page into place: one for each tab, and otherwise
/// the opening of the page itself.
class Entrance extends InheritedWidget {
  const Entrance({super.key, required this.animation, required super.child});

  final Animation<double> animation;

  static Animation<double>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Entrance>()?.animation ??
      ModalRoute.of(context)?.animation;

  @override
  bool updateShouldNotify(Entrance old) => animation != old.animation;
}

/// An [Entrance] of its own, played when it first appears.
class Arrival extends StatefulWidget {
  const Arrival({super.key, required this.child});

  final Widget child;

  @override
  State<Arrival> createState() => _ArrivalState();
}

class _ArrivalState extends State<Arrival> with SingleTickerProviderStateMixin {
  late final _arriving = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
  )..forward();

  @override
  void dispose() {
    _arriving.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Entrance(animation: _arriving, child: widget.child);
}

/// Comes into place after what is before it, as its page is shown. What is
/// built later, by scrolling to it, is simply there.
class Enter extends StatelessWidget {
  const Enter({
    super.key,
    this.order = 0,
    this.from = const Offset(0, 28),
    required this.child,
  });

  /// Its turn; the further down a page, the later.
  final int order;

  /// How far away it starts.
  final Offset from;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final animation = Entrance.of(context);
    if (animation == null || MediaQuery.disableAnimationsOf(context)) {
      return child;
    }
    final start = order.clamp(0, 6) * 0.07;
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(
          ((animation.value - start) / 0.55).clamp(0.0, 1.0),
        );
        return Opacity(
          opacity: t,
          child: Transform.translate(offset: from * (1 - t), child: child),
        );
      },
    );
  }
}

/// The tabs, all kept as they were left. Going to another, the old one fades
/// away and the new one comes in from its side, part by part.
class TabStack extends StatefulWidget {
  const TabStack({super.key, required this.index, required this.children});

  final int index;

  /// In the order they stand, left to right.
  final List<Widget> children;

  @override
  State<TabStack> createState() => _TabStackState();
}

class _TabStackState extends State<TabStack>
    with SingleTickerProviderStateMixin {
  late final _move = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..forward();
  int? _from;

  @override
  void didUpdateWidget(TabStack old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    _from = old.index;
    _move.forward(from: 0);
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: _move,
      builder: (context, _) {
        final from = _from;
        return Stack(
          fit: StackFit.expand,
          children: [
            for (final (i, child) in widget.children.indexed)
              _tab(
                i,
                child,
                leaving: !still && i == from && _move.value < 0.18,
                side: from == null || still ? 0 : (widget.index - from).sign,
              ),
          ],
        );
      },
    );
  }

  Widget _tab(int i, Widget child, {required bool leaving, required int side}) {
    final current = i == widget.index;
    // The first tab of all only comes in part by part.
    final entering = current && _from != null;
    double at(double begin, double end, Curve curve) =>
        Interval(begin, end, curve: curve).transform(_move.value);
    return Offstage(
      key: ValueKey(i),
      offstage: !current && !leaving,
      child: TickerMode(
        enabled: current,
        child: ExcludeFocus(
          excluding: !current,
          child: IgnorePointer(
            ignoring: !current,
            child: Opacity(
              opacity: leaving
                  ? 1 - at(0, 0.18, Curves.easeIn)
                  : entering
                  ? at(0.1, 0.4, Curves.easeOut)
                  : 1,
              child: Transform.translate(
                offset: Offset(
                  entering
                      ? side * 48 * (1 - at(0.1, 0.65, Curves.easeOutCubic))
                      : 0,
                  0,
                ),
                child: Entrance(
                  animation: current ? _move : kAlwaysCompleteAnimation,
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Comes up into place as its page opens.
class Rises extends StatelessWidget {
  const Rises({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 420),
    curve: Curves.easeOutCubic,
    child: child,
    builder: (_, t, child) => Opacity(
      opacity: t,
      child: Transform.translate(offset: Offset(0, 18 * (1 - t)), child: child),
    ),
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
