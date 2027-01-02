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
import 'trending_stage.dart';
import 'details_widgets.dart';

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
  /// How far the page has been scrolled, and the trending poster in front.
  final _scroll = ValueNotifier(0.0);
  final _shown = ValueNotifier<String?>(null);

  @override
  void dispose() {
    _scroll.dispose();
    _shown.dispose();
    super.dispose();
  }

  bool _scrolled(ScrollNotification scroll) {
    if (scroll.depth == 0 && scroll.metrics.axis == Axis.vertical) {
      _scroll.value = scroll.metrics.pixels;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    // The header is outside the page, so settings stay in reach when no server
    // answers.
    return LitScaffold(
      extendBodyBehindAppBar: true,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(GlassBar.height),
        child: ValueListenableBuilder(
          valueListenable: _scroll,
          builder: (context, scrolled, _) => GlassBar(
            'Trakrr',
            actions: widget.actions,
            // Clear over the trending colours until the page moves under it.
            frost: (scrolled / 40).clamp(0, 1),
            titled: true,
          ),
        ),
      ),
      body: Stack(
        children: [
          _backdrop(context),
          NotificationListener<ScrollNotification>(
            onNotification: _scrolled,
            child: Synced(
              resources: [
                if (widget.services.radarr.configured)
                  widget.services.discovery,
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
          ),
        ],
      ),
    );
  }

  /// The colours of the poster in front, behind the whole page and moving with
  /// it, so nothing is washed over and there is no edge.
  Widget _backdrop(BuildContext context) {
    final height =
        MediaQuery.paddingOf(context).top +
        GlassBar.height +
        TrendingStage.bannerHeight(MediaQuery.sizeOf(context)) +
        110;
    return ValueListenableBuilder(
      valueListenable: _scroll,
      // Built once, whatever is scrolled.
      child: ValueListenableBuilder(
        valueListenable: _shown,
        builder: (context, shown, _) => AnimatedSwitcher(
          duration: const Duration(milliseconds: 500),
          child: switch (shown) {
            final String url => Backdrop(
              key: ValueKey(url),
              url: url,
              height: height,
            ),
            null => const SizedBox.shrink(),
          },
        ),
      ),
      builder: (context, scrolled, child) =>
          Transform.translate(offset: Offset(0, -scrolled), child: child),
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
    final recent = services.arrivals();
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
      children: staggered([
        _update(),
        Errors(errors),
        _waiting(),
        // Finding something new leads, then what is coming, then watching.
        if (trending.isNotEmpty) ...[
          SectionHeader('Trending', onTap: widget.onDiscover, tight: true),
          TrendingStage(
            items: trending,
            onOpen: widget.onOpen,
            onShown: (url) => _shown.value = url,
          ),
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
            padding: EdgeInsets.symmetric(horizontal: gutter),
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
              padding: const EdgeInsets.symmetric(horizontal: gutter),
              itemCount: coming.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, i) => Enter(
                order: i + 2,
                from: const Offset(48, 0),
                child: _ComingCard(
                  coming[i],
                  now: widget.now(),
                  onTap: () => widget.onOpen(coming[i].media),
                ),
              ),
            ),
          ),
        if (recent.isNotEmpty) ...[
          const SectionHeader('Recently added'),
          _arrivals(recent),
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
      ]),
    );
  }

  /// What Jellyfin has that neither server knows of opens in Jellyfin.
  Widget _arrivals(List<({Media? media, JellyItem? item})> recent) {
    const width = 122.0;
    final services = widget.services;
    return SizedBox(
      height: PosterRail.heightFor(context, width, plain: true),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: gutter),
        itemCount: recent.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          final (:media, :item) = recent[i];
          if (media != null) {
            return PosterCard(
              media: media,
              width: width,
              library: true,
              plain: true,
              onTap: () => widget.onOpen(media),
            );
          }
          return Align(
            alignment: Alignment.topCenter,
            child: Semantics(
              button: true,
              label: item!.title,
              child: Pressable(
                onTap: () => openInJellyfin(context, services, item.id),
                child: SizedBox(
                  width: width,
                  height: width * 1.5,
                  child: Artwork(
                    url:
                        '${services.jellyfin.base}/Items/'
                        '${item.seriesId ?? item.id}/Images/Primary'
                        '?fillWidth=360&quality=90',
                    title: item.title,
                    width: width,
                    decorative: true,
                  ),
                ),
              ),
            ),
          );
        },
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
    margin: const EdgeInsets.fromLTRB(gutter, 8, gutter, 0),
  );
}

/// A poster with when it is out under it.
class _ComingCard extends StatelessWidget {
  const _ComingCard(this.release, {required this.now, required this.onTap});

  static const _width = 122.0;

  /// The poster and two lines, which grow with the system font.
  static double heightFor(BuildContext context) {
    final text = MediaQuery.textScalerOf(context);
    return _width * 1.5 + 12 + (text.scale(20) + text.scale(12)) * 1.4;
  }

  final Release release;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final at = release.at;
    const when = TextStyle(
      fontFamily: display,
      fontSize: 20,
      height: 1.2,
      fontWeight: FontWeight.w800,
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
              // The day at one end, the time at the other; shrunk to fit.
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: _width),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(dayLabel(release.day, now), style: when),
                      if (at != null)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Text(
                            TimeOfDay.fromDateTime(at).format(context),
                            style: const TextStyle(color: muted, fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                ),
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
      ),
    );
  }
}
