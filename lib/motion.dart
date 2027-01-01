import 'package:material_ui/material_ui.dart';

import 'media.dart';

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

/// Which picture was last tapped, for the title page to grow it from.
Object? _tapped;

/// The tapped picture's tag, once: a page opened any other way has none.
Object? takeFlight() {
  final tag = _tapped;
  _tapped = null;
  return tag;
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
    Widget Function(Widget art) picture,
  )
  builder;

  @override
  State<FlyingCard> createState() => _FlyingCardState();
}

class _FlyingCardState extends State<FlyingCard> {
  final _tag = UniqueKey();

  @override
  Widget build(BuildContext context) => Pressable(
    onHold: widget.onHold,
    onTap: () {
      _tapped = _tag;
      widget.onTap();
    },
    child: widget.builder(context, (art) => Flight(tag: _tag, child: art)),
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

/// Fades its child in again whenever [value] changes, keeping its state.
class FadeOnChange extends StatefulWidget {
  const FadeOnChange({super.key, required this.value, required this.child});

  final Object value;
  final Widget child;

  @override
  State<FadeOnChange> createState() => _FadeOnChangeState();
}

class _FadeOnChangeState extends State<FadeOnChange>
    with SingleTickerProviderStateMixin {
  late final _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: 1,
  );
  late final _opacity = CurvedAnimation(parent: _fade, curve: Curves.easeOut);

  @override
  void didUpdateWidget(FadeOnChange old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value) _fade.forward(from: 0);
  }

  @override
  void dispose() {
    _opacity.dispose();
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: _opacity, child: widget.child);
}
