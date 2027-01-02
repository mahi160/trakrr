import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Frosted glass for what floats over a page: what is behind shows through,
/// blurred. Solid for those who ask the phone for more contrast.
class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.radius, this.frost = 1});

  final Widget child;

  /// Rounded, with an edge all round; without it a bar, edged underneath.
  final BorderRadius? radius;

  /// 0 for clear, as over artwork at the top of a page, to 1.
  final double frost;

  @override
  Widget build(BuildContext context) {
    final solid = MediaQuery.highContrastOf(context);
    final amount = solid ? 1.0 : frost;
    // Light catching the edge is what makes it read as glass.
    final edge = BorderSide(
      color: Colors.white.withValues(alpha: 0.14 * amount),
    );
    return ClipRRect(
      borderRadius: radius ?? BorderRadius.zero,
      child: BackdropFilter(
        enabled: !solid && amount > 0,
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: DecoratedBox(
          // Lighter at the top, as a pane catching the light would be.
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                for (final sheen in const [0.09, 0.0])
                  Color.lerp(
                    radius == null ? context.background : context.surface,
                    Colors.white,
                    solid ? 0 : sheen,
                  )!.withValues(alpha: (solid ? 1 : 0.62) * amount),
              ],
            ),
            borderRadius: radius,
            border: radius == null
                ? Border(bottom: edge)
                : Border.fromBorderSide(edge),
          ),
          // Ripples are drawn on the glass, not hidden under it.
          child: Material(type: MaterialType.transparency, child: child),
        ),
      ),
    );
  }
}

/// A page with no artwork to take a colour from: a little of the app's own falls
/// on its header.
class LitScaffold extends StatelessWidget {
  const LitScaffold({
    super.key,
    this.appBar,
    required this.body,
    this.bottomNavigationBar,
    this.extendBodyBehindAppBar = false,
  });

  final PreferredSizeWidget? appBar;
  final Widget body;
  final Widget? bottomNavigationBar;
  final bool extendBodyBehindAppBar;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.background,
    child: Glow(
      strength: 0.13,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBodyBehindAppBar: extendBodyBehindAppBar,
        appBar: appBar,
        body: body,
        bottomNavigationBar: bottomNavigationBar,
      ),
    ),
  );
}

/// A soft light of the app's colour, from [from].
class Glow extends StatelessWidget {
  const Glow({
    super.key,
    required this.child,
    this.from = const Alignment(0.7, -1.15),
    required this.strength,
  });

  final Widget child;
  final AlignmentGeometry from;
  final double strength;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: RadialGradient(
        center: from,
        radius: 1.3,
        colors: [
          context.accent.withValues(alpha: strength),
          context.accent.withValues(alpha: 0),
        ],
      ),
    ),
    child: child,
  );
}

/// The header of every page: its name and what can be done from it. A page
/// under it sets `extendBodyBehindAppBar` and pads itself with [pagePadding].
class GlassBar extends StatelessWidget implements PreferredSizeWidget {
  const GlassBar(
    this.title, {
    super.key,
    this.subtitle,
    this.actions = const [],
    this.bottom,
    this.onBack,
    this.frost = 1,
    this.titled = false,
  });

  static const height = 64.0;

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final PreferredSizeWidget? bottom;

  /// Shows a back button where there is no page to pop.
  final VoidCallback? onBack;

  /// See [Glass.frost]. The title comes in with it, unless [titled].
  final double frost;
  final bool titled;

  @override
  Size get preferredSize =>
      Size.fromHeight(height + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final back = onBack != null || Navigator.canPop(context);
    return AppBar(
      toolbarHeight: height,
      titleSpacing: back ? 4 : gutter,
      leading: back
          ? BackButton(
              onPressed: onBack,
              // Over clear glass the artwork may be anything.
              style: frost < 1
                  ? const ButtonStyle(
                      backgroundColor: WidgetStatePropertyAll(Colors.black45),
                    )
                  : null,
            )
          : null,
      automaticallyImplyLeading: false,
      flexibleSpace: Glass(frost: frost, child: const SizedBox.expand()),
      title: frost == 0 && !titled
          ? null
          : Opacity(
              opacity: titled ? 1 : frost,
              // A bar has one line's height, whatever the system font.
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: display,
                        fontSize: back ? 26 : 34,
                        height: 1.1,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (subtitle case final subtitle?)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: muted),
                      ),
                  ],
                ),
              ),
            ),
      actions: [...actions, const SizedBox(width: 4)],
      bottom: bottom,
    );
  }
}

/// Keeps a scrolled list clear of the bars it passes under.
EdgeInsets pagePadding(BuildContext context) {
  final bars = MediaQuery.paddingOf(context);
  return EdgeInsets.only(top: bars.top, bottom: bars.bottom + 16);
}
