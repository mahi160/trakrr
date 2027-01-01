import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../jellyfin.dart';
import '../media.dart';
import '../theme.dart';
import '../updater.dart';
import '../widgets.dart';
import 'calendar.dart';
import 'waiting.dart';
import 'watching.dart';
import '../glass.dart';
import '../motion.dart';
import '../skeleton.dart';
import 'tonight_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.services,
    required this.now,
    required this.onOpen,
    required this.updater,
    required this.active,
    required this.actions,
    required this.onDiscover,
  });

  final Services services;
  final DateTime Function() now;
  final void Function(Media) onOpen;
  final Updater updater;
  final List<Widget> actions;
  final VoidCallback onDiscover;

  /// Whether this tab is the one showing.
  final bool active;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  Widget build(BuildContext context) {
    // The header is outside the page, so settings stay in reach when no server
    // answers.
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: GlassBar(
        'Trakrr',
        actions: [
          if (widget.services.jellyfin.configured)
            IconButton(
              tooltip: 'Tonight',
              icon: const Icon(Icons.nightlight_outlined),
              onPressed: () => push(
                context,
                (_) => TonightScreen(
                  services: widget.services,
                  onOpen: widget.onOpen,
                ),
              ),
            ),
          ...widget.actions,
        ],
      ),
      body: Synced(
        resources: [
          if (widget.services.radarr.configured) widget.services.discovery,
          if (widget.services.hasShowLists) widget.services.trendingShows,
          ...widget.services.calendars,
          ...widget.services.libraries,
          ...widget.services.watching,
          ...widget.services.queues,
          ...widget.services.healths,
        ],
        builder: (context, errors) => ListenableBuilder(
          listenable: widget.services.hidden,
          builder: (context, _) => _content(context, errors),
        ),
        placeholder: const PosterSkeleton(),
        // Kept on the phone, so shown though no server answers.
        local: [_update(), _waiting()],
      ),
    );
  }

  Widget _content(BuildContext context, List<String> errors) {
    final services = widget.services;
    // Each title's next release that is not here yet. The rest, and what is
    // downloaded already, are on the Releases page.
    final seen = <Object>{};
    final coming = [
      for (final r in services.releases)
        if (!r.downloaded &&
            seen.add((r.media.isMovie, r.media.id, r.media.title)))
          r,
    ];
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
    // Something new to add, so what is already yours is left out.
    final marks = Marked.of(context);
    final trending = [
      for (final m in services.trending)
        if (marks.copyOf(m) == null) m,
    ];
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: pagePadding(context),
      children: [
        _update(),
        Errors(errors),
        _waiting(),
        // Finding something new leads, then what is coming, then watching.
        if (trending.isNotEmpty) ...[
          SectionHeader('Trending', onTap: widget.onDiscover),
          PosterRail(items: trending, onOpen: widget.onOpen, width: 148),
        ],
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
        if (coming.isEmpty && services.calendars.every((c) => c.data != null))
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Nothing new in the next 30 days.',
              style: TextStyle(color: muted),
            ),
          )
        else if (coming.isNotEmpty)
          SizedBox(
            height: _ComingCard.heightFor(context),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: coming.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, i) => _ComingCard(
                coming[i],
                now: widget.now(),
                onTap: () => widget.onOpen(coming[i].media),
              ),
            ),
          ),
        if (recent.isNotEmpty) ...[
          const SectionHeader('Recently added'),
          PosterRail(items: recent, onOpen: widget.onOpen, plain: true),
        ],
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
            card: (i) => WatchCard(
              services: services,
              item: watch[i],
              onOpen: widget.onOpen,
              progress: watch[i].progress > 0 ? watch[i].progress : null,
            ),
          ),
        ],
      ],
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

/// A poster with when it is out under it.
class _ComingCard extends StatelessWidget {
  const _ComingCard(this.release, {required this.now, required this.onTap});

  static const _width = 108.0;

  /// The poster and three lines, which grow with the system font.
  static double heightFor(BuildContext context) {
    final text = MediaQuery.textScalerOf(context);
    return _width * 1.5 + 8 + (text.scale(12) + text.scale(11) * 2) * 1.6;
  }

  final Release release;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final at = release.at;
    final when = TextStyle(
      color: context.accentText,
      fontSize: 12,
      fontWeight: FontWeight.w500,
    );
    return SizedBox(
      width: _width,
      child: Semantics(
        button: true,
        label: release.media.title,
        child: FlyingCard(
          onTap: onTap,
          builder: (context, picture) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: _width,
                height: _width * 1.5,
                child: picture(
                  Artwork(
                    url: release.media.poster,
                    title: release.media.title,
                    width: _width,
                    decorative: true,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              // Day and time apart: together they do not fit a poster.
              Text(
                dayLabel(release.day, now),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: when,
              ),
              if (at != null)
                Text(
                  TimeOfDay.fromDateTime(at).format(context),
                  maxLines: 1,
                  style: const TextStyle(color: muted, fontSize: 11),
                ),
              Text(
                release.detail,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: muted, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
