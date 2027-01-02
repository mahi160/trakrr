import 'package:material_ui/material_ui.dart';

import 'data.dart';
import 'posters.dart';
import 'theme.dart';
import 'updater.dart';
import 'glass.dart';
import 'motion.dart';

export 'posters.dart';
export 'states.dart';

/// A day and time of day as the app words them. [at] is local.
String whenLabel(BuildContext context, DateTime at, DateTime now) =>
    '${dayLabel(dayOf(at), now)}, ${TimeOfDay.fromDateTime(at).format(context)}';

/// A poster to go on with: how far it is, its name and which part.
class ResumeCard extends StatelessWidget {
  const ResumeCard({
    super.key,
    required this.image,
    required this.title,
    required this.detail,
    required this.onTap,
    this.chip,
    this.chipIcon,
    this.progress,
  });

  final String? image;
  final String title;
  final String detail;
  final VoidCallback onTap;

  /// Who is watching, on the poster.
  final String? chip;
  final IconData? chipIcon;
  final double? progress;

  static const width = 122.0;

  /// The poster and two lines, which grow with the system font.
  static double heightFor(BuildContext context) {
    final text = MediaQuery.textScalerOf(context);
    return width * 1.5 + 14 + (text.scale(13) + text.scale(12)) * 1.55;
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Pressable(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: width * 1.5,
              width: width,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Artwork(
                      url: image,
                      title: title,
                      decorative: true,
                      named: false,
                      width: width,
                      radius: 0,
                    ),
                    if (chip != null)
                      Positioned(
                        left: 6,
                        right: 6,
                        bottom: 10,
                        child: Align(
                          alignment: Alignment.bottomLeft,
                          child: _Chip(chip!, chipIcon),
                        ),
                      ),
                    if (progress != null)
                      Positioned(
                        left: 8,
                        right: 8,
                        bottom: chip == null ? 8 : 2,
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 4,
                          backgroundColor: Colors.black54,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            Text(
              detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: muted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text, this.icon);

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 14), const SizedBox(width: 4)],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// Offers a newer version when GitHub has one.
class UpdateCard extends StatelessWidget {
  const UpdateCard(
    this.updater, {
    super.key,
    this.margin = const EdgeInsets.only(top: 8),
  });

  final Updater updater;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: updater,
      builder: (context, _) {
        final version = updater.available;
        if (version == null) return const SizedBox.shrink();
        final progress = updater.progress;
        return Container(
          margin: margin,
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          decoration: BoxDecoration(
            color: context.surface,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              Icon(Icons.system_update, color: context.accent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Version $version is available',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (progress != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: LinearProgressIndicator(value: progress),
                      ),
                    if (updater.error case final error?)
                      Text(error, style: const TextStyle(color: muted)),
                  ],
                ),
              ),
              if (progress == null)
                FilledButton(
                  onPressed: updater.install,
                  child: const Text('Update'),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// A rounded toggle. With an [icon], the label shows only while selected.
class Pill extends StatelessWidget {
  const Pill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.dense = false,
  });

  /// Narrower, where several have to share a line.
  final bool dense;

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final showLabel = icon == null || selected;
    final radius = BorderRadius.circular(22);
    return Semantics(
      button: true,
      selected: selected,
      label: showLabel ? null : label,
      child: Material(
        color: selected
            ? context.accent.withValues(alpha: 0.16)
            : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: selected
                ? context.accent.withValues(alpha: 0.7)
                : context.outline,
            width: 1.5,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Container(
            constraints: BoxConstraints(
              minWidth: dense ? 48 : 56,
              minHeight: 42,
            ),
            padding: EdgeInsets.symmetric(
              horizontal: dense ? 10 : 16,
              vertical: 4,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) Icon(icon, size: 20),
                if (icon != null && showLabel) const SizedBox(width: 8),
                if (showLabel)
                  Flexible(
                    child: Text(
                      label,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class KindBar extends StatelessWidget {
  const KindBar({
    super.key,
    required this.value,
    required this.onChanged,
    this.trailing,
  });

  final Kind value;
  final ValueChanged<Kind> onChanged;
  final Widget? trailing;

  static const _kinds = [
    (Kind.all, 'Everything', Icons.apps),
    (Kind.shows, 'Shows', Icons.tv),
    (Kind.movies, 'Movies', Icons.movie_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 8),
      child: Row(
        children: [
          Expanded(
            // Large fonts can make the pills wider than the screen.
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final (kind, label, icon) in _kinds)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Pill(
                        label: label,
                        icon: icon,
                        selected: kind == value,
                        onTap: () => onChanged(kind),
                      ),
                    ),
                ],
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// The parts of a page, each coming into place after the one above it.
List<Widget> staggered(List<Widget> parts) => [
  for (final (i, part) in parts.indexed) Enter(order: i, child: part),
];

class SectionHeader extends StatelessWidget {
  const SectionHeader(
    this.title, {
    super.key,
    this.subtitle,
    this.onTap,
    this.tight = false,
  });

  /// Less room round it, directly under the page's header.
  final bool tight;

  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: tight
            ? const EdgeInsets.fromLTRB(gutter, 2, gutter, 8)
            : const EdgeInsets.fromLTRB(gutter, 20, gutter, 12),
        child: Row(
          children: [
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: display,
                      fontSize: tight ? 22 : 26,
                      height: 1.1,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: const TextStyle(fontSize: 12, color: muted),
                    ),
                ],
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right),
            ],
          ],
        ),
      ),
    );
  }
}

/// The tabs, in glass floating over the page. Only the one chosen is named.
class NavBar extends StatelessWidget {
  const NavBar({super.key, required this.index, required this.onSelect});

  /// An index into [tabs].
  final int index;
  final ValueChanged<int> onSelect;

  static const tabs = [
    ('Home', Icons.home_outlined, Icons.home),
    ('Discover', Icons.explore_outlined, Icons.explore),
    ('Library', Icons.video_library_outlined, Icons.video_library),
    ('Search', Icons.search, Icons.search),
  ];

  static const _move = Duration(milliseconds: 380);
  static const _curve = Curves.easeInOutCubicEmphasized;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    minimum: const EdgeInsets.fromLTRB(20, 0, 20, 12),
    child: Glass(
      radius: BorderRadius.circular(34),
      child: Padding(
        padding: const EdgeInsets.all(6),
        // The bar has no room to grow as far as a page does.
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: SizedBox(
            height: 52,
            child: Stack(
              children: [
                // Slides from the tab left to the one chosen, which with its
                // name is as wide as two others.
                Positioned.fill(
                  child: AnimatedAlign(
                    duration: _move,
                    curve: _curve,
                    alignment: Alignment(2 * index / (tabs.length - 1) - 1, 0),
                    child: FractionallySizedBox(
                      widthFactor: 2 / (tabs.length + 1),
                      heightFactor: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(28),
                        ),
                      ),
                    ),
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, tab) in tabs.indexed)
                      // Shares of the bar, so a change of size is followed at
                      // once.
                      TweenAnimationBuilder<double>(
                        tween: Tween(end: i == index ? 2 : 1),
                        duration: _move,
                        curve: _curve,
                        child: _tab(context, i, tab),
                        builder: (_, share, child) => Expanded(
                          flex: (share * 1000).round(),
                          child: child!,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _tab(BuildContext context, int i, (String, IconData, IconData) tab) {
    final (label, icon, filled) = tab;
    final selected = i == index;
    // Brighter than [muted]: a light poster may be behind the glass.
    final color = selected ? context.accentText : Colors.white70;
    return Semantics(
      button: true,
      selected: selected,
      // Holding an icon says what it is, and so does a screen reader.
      child: Tooltip(
        message: label,
        child: InkWell(
          onTap: () => onSelect(i),
          borderRadius: BorderRadius.circular(28),
          // The sliding highlight answers the tap.
          splashFactory: NoSplash.splashFactory,
          highlightColor: Colors.transparent,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedScale(
                scale: selected ? 1.1 : 1,
                duration: _move,
                curve: Curves.easeOutBack,
                child: Icon(selected ? filled : icon, color: color),
              ),
              if (selected)
                Flexible(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: _move,
                    builder: (_, shown, child) =>
                        Opacity(opacity: shown, child: child),
                    child: Padding(
                      padding: const EdgeInsets.only(left: 7),
                      child: Text(
                        label,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.fade,
                        style: TextStyle(
                          color: color,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// An icon with its name under it: no action is left to guesswork.
class LabelledAction extends StatelessWidget {
  const LabelledAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.tooltip,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  /// Says more than [label] has room for.
  final String? tooltip;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = onPressed == null ? muted : color ?? Colors.white;
    final button = InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        width: 62,
        height: 52,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 22, color: tint),
            const SizedBox(height: 2),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    color: tint,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip, child: button);
  }
}

/// A way into another screen, saying what is there.
class ToolTile extends StatelessWidget {
  const ToolTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.alert = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  /// Something there needs a look.
  final bool alert;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(icon, size: 22, color: alert ? wanted : Colors.white70),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: alert ? wanted : muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tiles side by side, equally wide.
class ToolRow extends StatelessWidget {
  const ToolRow(this.tiles, {super.key});

  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 0),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, tile) in tiles.indexed) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(child: tile),
            ],
          ],
        ),
      ),
    );
  }
}

/// Asks before doing something that cannot be taken back.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String action,
  String? body,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: context.surface,
        // Title and buttons alone can fill a small screen with large text.
        scrollable: true,
        title: Text(title),
        content: body == null ? null : Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

/// Opens a page over the tabs.
Future<void> push(BuildContext context, Widget Function(BuildContext) page) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: page));

/// A sheet as tall as what is in it, scrolling when that is more than fits.
Future<T?> showOptions<T>(
  BuildContext context,
  List<Widget> Function(BuildContext) children,
) => showModalBottomSheet<T>(
  context: context,
  useSafeArea: true,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (context) => SafeArea(
    child: ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: 12),
      children: children(context),
    ),
  ),
);
