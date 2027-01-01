import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../jellyfin.dart';
import '../media.dart';
import '../models.dart';
import '../theme.dart';
import '../updater.dart';
import '../widgets.dart';
import 'activity.dart';
import 'calendar.dart';
import 'history.dart';
import 'waiting.dart';
import 'watching.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.services,
    required this.now,
    required this.onOpen,
    required this.updater,
    required this.active,
    required this.onSettings,
  });

  final Services services;
  final DateTime Function() now;
  final void Function(Media) onOpen;
  final Updater updater;
  final VoidCallback onSettings;

  /// Whether this tab is the one showing.
  final bool active;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  /// Releases shown here; the rest are a tap away.
  static const _soon = 4;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Outside the page, so settings stay in reach when no server answers.
        _header(),
        Expanded(
          child: Synced(
            resources: [
              ...widget.services.calendars,
              ...widget.services.libraries,
              ...widget.services.watching,
              ...widget.services.queues,
              ...widget.services.healths,
            ],
            builder: _content,
            // Kept on the phone, so shown though no server answers.
            local: [_update(), _waiting()],
          ),
        ),
      ],
    );
  }

  Widget _header() {
    final services = widget.services;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Trakrr',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
            ),
          ),
          if (services.jellyfin.configured)
            IconButton(
              tooltip: 'History',
              icon: const Icon(Icons.history),
              onPressed: () => push(
                context,
                (_) => HistoryScreen(services: services, onOpen: widget.onOpen),
              ),
            ),
          ListenableBuilder(
            listenable: Listenable.merge([
              ...services.queues,
              ...services.healths,
            ]),
            builder: (_, _) => _activity(),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: widget.onSettings,
          ),
        ],
      ),
    );
  }

  /// Counts what needs a look, or else what is downloading.
  Widget _activity() {
    final downloads = widget.services.downloads;
    final problems =
        widget.services.problems.length +
        downloads.where((d) => d.stuck).length;
    final downloading = downloads.where((d) => d.active).length;
    final count = problems > 0 ? problems : downloading;
    return IconButton(
      tooltip: 'Activity',
      onPressed: _openActivity,
      icon: Badge(
        isLabelVisible: count > 0,
        backgroundColor: problems > 0 ? wanted : accent,
        textColor: problems > 0 ? Colors.black : Colors.white,
        label: Text(
          '$count',
          semanticsLabel: problems > 0
              ? '$count ${count == 1 ? 'problem' : 'problems'}'
              : '$count downloading',
        ),
        child: const Icon(Icons.downloading),
      ),
    );
  }

  void _openActivity() => push(
    context,
    (_) => ActivityScreen(services: widget.services, onOpen: widget.onOpen),
  );

  /// One line about what will not sort itself out; nothing when all is well.
  Widget _attention() {
    final List<Download> stuck = [
      for (final d in widget.services.downloads)
        if (d.stuck) d,
    ];
    final problems = widget.services.problems;
    final count = stuck.length + problems.length;
    if (count == 0) return const SizedBox.shrink();
    final text = count > 1
        ? '$count things need attention'
        : stuck.isNotEmpty
        ? '${stuck.first.title} is stuck'
        : problems.first.message;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Material(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          dense: true,
          leading: const Icon(Icons.warning_amber_rounded, color: wanted),
          title: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis),
          trailing: const Icon(Icons.chevron_right),
          onTap: _openActivity,
        ),
      ),
    );
  }

  Widget _content(BuildContext context, List<String> errors) {
    final services = widget.services;
    final releases = services.releases;
    final recent = services.newest.take(20).toList();
    final jellyfin = services.jellyfin.configured;
    // What is half watched first, then the episodes that follow.
    final resume = [if (jellyfin) ...?services.resume.data];
    final started = {for (final item in resume) item.id};
    final List<JellyItem> watch = [
      ...resume,
      if (jellyfin)
        for (final item in services.nextUp.data ?? const <JellyItem>[])
          if (!started.contains(item.id)) item,
    ];
    // Wide enough to lead the page, with the next card showing beside it.
    final hero = (MediaQuery.sizeOf(context).width * 0.82).clamp(
      WideCard.width,
      360.0,
    );

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(
        bottom: MediaQuery.paddingOf(context).bottom + 16,
      ),
      children: [
        _update(),
        Errors(errors),
        _attention(),
        if (jellyfin) ...[
          NowPlaying(
            services: services,
            kind: Kind.all,
            active: widget.active,
            onOpen: widget.onOpen,
          ),
          WatchRail(
            title: 'Continue watching',
            count: watch.length,
            width: hero,
            card: (i) => WatchCard(
              services: services,
              item: watch[i],
              onOpen: widget.onOpen,
              width: hero,
              progress: watch[i].progress > 0 ? watch[i].progress : null,
            ),
          ),
        ],
        _waiting(),
        SectionHeader(
          'Coming up',
          onTap: () => push(
            context,
            (_) => CalendarScreen(
              services: services,
              kind: Kind.all,
              now: widget.now,
              onOpen: widget.onOpen,
            ),
          ),
        ),
        if (releases.isEmpty && services.calendars.every((c) => c.data != null))
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Nothing in the next 30 days.',
              style: TextStyle(color: muted),
            ),
          ),
        for (final release in releases.take(_soon)) _release(context, release),
        if (recent.isNotEmpty) ...[
          const SectionHeader('Recently added'),
          PosterRail(items: recent, onOpen: widget.onOpen, plain: true),
        ],
      ],
    );
  }

  /// When first: it is what the list is read for.
  Widget _release(BuildContext context, Release release) {
    final when = switch (release.at) {
      final at? => whenLabel(context, at, widget.now()),
      null => dayLabel(release.day, widget.now()),
    };
    return InkWell(
      onTap: () => widget.onOpen(release.media),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          children: [
            SizedBox(
              width: 44,
              height: 66,
              child: Artwork(
                url: release.media.poster,
                title: release.media.title,
                decorative: true,
                width: 44,
                radius: 8,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    release.media.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Wrap(
                    spacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        when,
                        style: const TextStyle(
                          color: accentText,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (release.downloaded)
                        const StatusLabel((
                          label: 'Downloaded',
                          tone: Tone.good,
                        )),
                    ],
                  ),
                  Text(
                    release.detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: muted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _waiting() => WaitingSection(
    services: widget.services,
    kind: Kind.all,
    onOpen: widget.onOpen,
  );

  Widget _update() => UpdateCard(
    widget.updater,
    margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
  );
}
