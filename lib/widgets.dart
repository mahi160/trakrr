import 'package:material_ui/material_ui.dart';

import 'data.dart';
import 'media.dart';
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

/// A wide still with a label on it and two lines below.
class WideCard extends StatelessWidget {
  const WideCard({
    super.key,
    required this.image,
    required this.title,
    required this.detail,
    required this.onTap,
    this.chip,
    this.chipIcon,
    this.progress,
    this.status,
  });

  final String? image;
  final String title;
  final String detail;
  final VoidCallback onTap;
  final String? chip;
  final IconData? chipIcon;
  final double? progress;

  /// Said in a second label next to [chip].
  final Status? status;

  static const width = 230.0;

  /// The still plus two lines, which grow with the system font.
  static double heightFor(BuildContext context) {
    final text = MediaQuery.textScalerOf(context);
    return 138 + (text.scale(13) + text.scale(12)) * 1.85;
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
              height: 130,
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
                      width: width,
                      size: 'w780',
                      radius: 0,
                    ),
                    if (chip != null)
                      Positioned(
                        left: 8,
                        right: 8,
                        bottom: 10,
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _Chip(chip!, chipIcon),
                            if (status != null) _Chip.status(status!),
                          ],
                        ),
                      ),
                    if (progress != null)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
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
  const _Chip(this.text, this.icon) : status = null;
  const _Chip.status(this.status) : text = '', icon = null;

  final String text;
  final IconData? icon;
  final Status? status;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(14),
      ),
      child: status != null
          ? StatusLabel(status!, size: 12)
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 14),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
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
        color: selected ? context.accent : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: selected ? context.accent : context.outline,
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
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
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

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.subtitle, this.onTap});

  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
        child: Row(
          children: [
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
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

/// The tabs, each with its name, in glass floating over the page.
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
          child: Stack(
            children: [
              // Slides from the tab left to the one chosen.
              Positioned.fill(
                child: AnimatedAlign(
                  duration: const Duration(milliseconds: 380),
                  curve: Curves.easeInOutCubicEmphasized,
                  alignment: Alignment(2 * index / (tabs.length - 1) - 1, 0),
                  child: FractionallySizedBox(
                    widthFactor: 1 / tabs.length,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: context.accent,
                        borderRadius: BorderRadius.circular(28),
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  for (final (i, tab) in tabs.indexed)
                    Expanded(child: _tab(context, i, tab)),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _tab(BuildContext context, int i, (String, IconData, IconData) tab) {
    final (label, icon, filled) = tab;
    final selected = i == index;
    // Brighter than [muted]: a light poster may be behind the glass.
    final color = selected ? Colors.white : Colors.white70;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: () => onSelect(i),
        borderRadius: BorderRadius.circular(28),
        // The sliding highlight answers the tap.
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedScale(
                scale: selected ? 1.15 : 1,
                duration: const Duration(milliseconds: 380),
                curve: Curves.easeOutBack,
                child: Icon(selected ? filled : icon, color: color),
              ),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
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
              Icon(icon, size: 22, color: alert ? wanted : context.accentText),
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
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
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
