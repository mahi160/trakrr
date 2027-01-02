import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../diagnostics.dart';
import '../jellyfin.dart';
import '../media.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'downloads.dart';
import 'watching.dart';

/// What to do next with a title, as one large button, and when more of it is
/// out.
class NowCard extends StatefulWidget {
  const NowCard({
    super.key,
    required this.media,
    required this.services,
    required this.changes,
    required this.onAdd,
    required this.onDownload,
    this.item,
    this.trailer,
    this.downloads = const [],
    this.manage,
    this.stale,
  });

  final Media media;
  final Services services;
  final Changes changes;

  /// The title on Jellyfin, when it is there.
  final JellyItem? item;

  /// A YouTube video id.
  final String? trailer;

  /// From [Downloads].
  final List<Download> downloads;
  final Future<void> Function(Download)? manage;
  final String? stale;

  final VoidCallback onAdd;
  final VoidCallback onDownload;

  @override
  State<NowCard> createState() => _NowCardState();
}

class _NowCardState extends State<NowCard> with Polling {
  List<Playing> _playing = const [];

  /// A show's episodes on Jellyfin, in order, without specials.
  List<JellyItem>? _episodes;

  /// What the next episode to air is called.
  String? _airing;

  /// Reading the episodes failed, so nothing more is coming.
  bool _unread = false;

  Services get services => widget.services;
  Media get media => widget.media;

  @override
  Duration get every => const Duration(seconds: 10);

  @override
  void initState() {
    super.initState();
    _loadEpisodes();
    _loadAiring();
  }

  @override
  void didUpdateWidget(NowCard old) {
    super.didUpdateWidget(old);
    if (old.item?.id != widget.item?.id) {
      _episodes = null;
      _playing = const [];
      pollNow();
    }
    // A new object means the watch history was fetched again.
    if (!identical(old.item, widget.item)) _loadEpisodes();
    if (old.media.nextAiring != media.nextAiring) _loadAiring();
  }

  @override
  Future<void> poll() async {
    final item = widget.item;
    if (item == null) return;
    try {
      final playing = [
        for (final p in await services.nowPlaying())
          if ((item.isMovie ? p.item.id : p.item.seriesId) == item.id) p,
      ];
      if (!mounted) return;
      final keys = {for (final p in playing) p.key};
      final stopped = _playing.any((p) => !keys.contains(p.key));
      setState(() => _playing = playing);
      // Progress has changed once something stops.
      if (stopped) {
        services.history.expire();
        for (final resource in services.watching) {
          resource.load(force: true);
        }
      }
    } catch (e) {
      diagnose('now playing', e);
    }
  }

  Future<void> _loadEpisodes() async {
    final item = widget.item;
    if (item == null || item.isMovie) return;
    try {
      final found = await services.watchedEpisodes(item.id);
      final keys = found.keys.where((k) => k.$1 > 0).toList()
        ..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
      if (!mounted || item.id != widget.item?.id) return;
      setState(
        () => _episodes = [
          for (final key in keys)
            // Jellyfin can list episodes it has no file of.
            if (found[key]!.raw['LocationType'] != 'Virtual') found[key]!,
        ],
      );
    } catch (e) {
      // The page says what it can without this; the seasons say why.
      diagnose('next episode', e);
      if (mounted) setState(() => _unread = true);
    }
  }

  Future<void> _loadAiring() async {
    final at = media.nextAiring;
    if (media.isMovie || !media.inLibrary || at == null) return;
    try {
      for (final e in await services.episodes(media.id)) {
        final air = DateTime.tryParse(e['airDateUtc'] as String? ?? '');
        if (air == null || !air.isAtSameMomentAs(at)) continue;
        if (!mounted) return;
        setState(
          () => _airing = [
            'S${e['seasonNumber']} • E${e['episodeNumber']}',
            if (e['title'] case final String title) title,
          ].join(' - '),
        );
        return;
      }
    } catch (e) {
      diagnose('next airing', e);
    }
  }

  /// What was left half way, else what follows the last one watched.
  JellyItem? get _next {
    final episodes = _episodes;
    if (episodes == null) return null;
    final started = episodes.where((e) => !e.played && e.progress > 0).toList()
      ..sort(
        (a, b) => (b.lastPlayed ?? DateTime(0)).compareTo(
          a.lastPlayed ?? DateTime(0),
        ),
      );
    if (started.isNotEmpty) return started.first;
    final seen = episodes.lastIndexWhere((e) => e.played);
    return episodes.skip(seen + 1).where((e) => !e.played).firstOrNull ??
        episodes.where((e) => !e.played).firstOrNull;
  }

  static String _left(JellyItem item, double done) {
    final left = (item.runtime * (1 - done)).inMinutes;
    return left < 1 ? '' : '$left min left';
  }

  void _play(String id) => openInJellyfin(context, services, id);

  /// What something is, with how it stands at the far end.
  Widget _caption(String text, String aside) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
        if (aside.isNotEmpty)
          Flexible(
            child: Text(
              aside,
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: muted, fontSize: 13),
            ),
          ),
      ],
    ),
  );

  /// The one thing to do, what goes under it, and the download it stands for.
  ({_Main? main, List<Widget> below, Download? shown}) _main() {
    if (!media.inLibrary) {
      final queued = services.queue.of(media);
      return (
        main: queued != null && queued.error == null
            ? _Main(
                Icons.close,
                'Cancel add',
                () => report(context, () => services.queue.remove(queued)),
                quiet: true,
              )
            : _Main(
                Icons.add_rounded,
                'Add to library',
                widget.changes.busy ? null : widget.onAdd,
              ),
        below: const [],
        shown: null,
      );
    }
    final item = widget.item;
    if (_playing.firstOrNull case final first?) {
      return (
        main: _Main(
          first.paused ? Icons.pause_rounded : Icons.play_arrow_rounded,
          first.paused ? 'Paused' : 'Playing now',
          () => _play(first.item.id),
          fill: first.progress,
        ),
        below: [
          for (final p in _playing)
            _caption(
              p.item.isEpisode ? p.item.detail : p.who,
              [
                if (p.item.isEpisode) p.who,
                _left(p.item, p.progress),
              ].where((part) => part.isNotEmpty).join(' • '),
            ),
        ],
        shown: null,
      );
    }
    if (item != null) {
      final next = !item.isMovie
          ? _next
          : !item.played || item.progress > 0
          ? item
          : null;
      if (next != null) {
        final progress = next.progress;
        final verb = progress > 0 ? 'Resume' : 'Play';
        final left = progress > 0 ? _left(next, progress) : '';
        final name = item.isMovie ? '' : next.name;
        return (
          main: _Main(
            Icons.play_arrow_rounded,
            item.isMovie || next.season == null || next.number == null
                ? verb
                : '$verb S${next.season} • E${next.number}',
            () => _play(next.id),
            fill: progress > 0 ? progress : null,
          ),
          below: [if (name.isNotEmpty || left.isNotEmpty) _caption(name, left)],
          shown: null,
        );
      }
      // Not known yet: better than offering something else for a moment.
      if (!item.isMovie && _episodes == null && !_unread) {
        return (
          main: const _Main(Icons.play_arrow_rounded, 'Play', null),
          below: const [],
          shown: null,
        );
      }
    }
    if (widget.downloads case [final only] when !only.stuck) {
      final manage = widget.manage;
      return (
        main: _Main(
          Icons.downloading_rounded,
          '${only.state} • ${(only.done * 100).round()}%',
          manage == null ? null : () => manage(only),
          fill: only.done,
        ),
        below: [
          if ([
                only.detail,
                if (only.raw['timeleft'] case final String time)
                  ?timeLeft(time),
              ].where((part) => part.isNotEmpty).join(' • ')
              case final line when line.isNotEmpty)
            _caption(line, ''),
        ],
        shown: only,
      );
    }
    if (widget.downloads.isEmpty && media.wantsDownload) {
      return (
        main: _Main(
          Icons.download_rounded,
          'Download',
          widget.changes.busy ? null : widget.onDownload,
          tooltip: 'Search for downloads',
        ),
        below: const [],
        shown: null,
      );
    }
    return (main: null, below: const [], shown: null);
  }

  /// What is wrong or worth knowing, only when something is.
  Widget? _notice() {
    if (!media.inLibrary) {
      final status = Marked.of(context).statusOf(media);
      return status == null ? null : StatusLabel(status, size: 13);
    }
    // A missing title says so with its reason, further down.
    final idle =
        !media.monitored &&
        !media.wantsDownload &&
        (media.isMovie ? !media.downloaded : media.releaseStatus != 'Ended');
    if (!idle) return null;
    return Row(
      children: [
        const Expanded(
          child: StatusLabel((
            label: 'Not monitored, so nothing will download',
            tone: Tone.wanted,
          ), size: 13),
        ),
        TextButton(
          onPressed: widget.changes.busy
              ? null
              : () => widget.changes.run(
                  () => services.setMonitored(media, true),
                  done: 'Monitored',
                ),
          child: const Text('Monitor'),
        ),
      ],
    );
  }

  /// When more is out, or since when it has been: the day large, and the time
  /// or how far off at the other end.
  Widget? _when() {
    final now = services.now();
    final String label, name, day, aside;
    if (media.nextAiring case final at? when at.isAfter(now)) {
      label = 'Next episode';
      name = _airing ?? '';
      day = dayLabel(dayOf(at), now);
      aside = TimeOfDay.fromDateTime(at).format(context);
    } else if (media.isMovie && !media.downloaded) {
      final today = dayOf(now);
      final last = media.lastRelease(today);
      final next = last?.kind == 'Out at home since'
          ? null
          : media.nextRelease(today);
      if (next != null) {
        // Counted in UTC, where every day is as long as the next.
        final away = DateTime.utc(
          next.day.year,
          next.day.month,
          next.day.day,
        ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
        label = next.kind;
        day = dayLabel(next.day, now);
        aside = away > 1 ? 'in $away days' : '';
      } else if (last != null) {
        label = last.kind;
        day = dateLabel(last.day);
        aside = '';
      } else {
        return null;
      }
      name = '';
    } else {
      return null;
    }
    const big = TextStyle(
      fontFamily: display,
      fontSize: 34,
      height: 1.15,
      fontWeight: FontWeight.w800,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              label,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                name,
                textAlign: TextAlign.end,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: muted, fontSize: 13),
              ),
            ),
          ],
        ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          children: [
            Text(day, style: big),
            if (aside.isNotEmpty)
              Text(aside, style: big.copyWith(color: context.accentText)),
          ],
        ),
      ],
    );
  }

  Widget _trailerLink(String id, {required bool wide}) {
    void open() =>
        openLink(context, Uri.https('www.youtube.com', '/watch', {'v': id}));
    if (wide) {
      return _button(
        _Main(Icons.smart_display_outlined, 'Trailer', open, quiet: true),
      );
    }
    return IconButton(
      tooltip: 'Trailer',
      onPressed: open,
      style: IconButton.styleFrom(
        fixedSize: const Size.square(60),
        backgroundColor: context.surface,
      ),
      icon: const Icon(Icons.smart_display_outlined),
    );
  }

  /// The large button, filled as far as [_Main.fill].
  Widget _button(_Main main) {
    final colors = Theme.of(context).colorScheme;
    final fill = main.fill;
    final button = FilledButton(
      onPressed: main.onPressed,
      clipBehavior: Clip.antiAlias,
      style:
          FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(60),
            padding: const EdgeInsets.symmetric(horizontal: 18),
            backgroundColor: main.quiet
                ? colors.surfaceContainerHighest
                : fill != null
                ? Color.alphaBlend(
                    colors.primary.withValues(alpha: 0.6),
                    colors.surface,
                  )
                : colors.primary,
            foregroundColor: main.quiet ? colors.onSurface : colors.onPrimary,
          ).copyWith(
            backgroundBuilder: fill == null
                ? null
                : (_, states, child) => Stack(
                    fit: StackFit.passthrough,
                    alignment: Alignment.center,
                    children: [
                      if (!states.contains(WidgetState.disabled))
                        Positioned.fill(
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: fill),
                            duration: const Duration(milliseconds: 700),
                            curve: Curves.easeOutCubic,
                            builder: (_, value, _) => FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: value,
                              child: ColoredBox(color: colors.primary),
                            ),
                          ),
                        ),
                      ?child,
                    ],
                  ),
          ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: Row(
          key: ValueKey(main.icon),
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(main.icon, size: 26),
            const SizedBox(width: 8),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(main.label, style: const TextStyle(fontSize: 17)),
              ),
            ),
          ],
        ),
      ),
    );
    final tooltip = main.tooltip;
    return tooltip == null ? button : Tooltip(message: tooltip, child: button);
  }

  @override
  Widget build(BuildContext context) {
    final (:main, :below, :shown) = _main();
    final trailer = widget.trailer;
    final notice = _notice();
    final when = _when();
    // One download with nothing wrong is all said by the button.
    final listed = [
      for (final d in widget.downloads)
        if (d.key != shown?.key) d,
    ];
    const side = EdgeInsets.symmetric(horizontal: 20);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (main != null || trailer != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Row(
              children: [
                Expanded(
                  child: main == null
                      ? _trailerLink(trailer!, wide: true)
                      : _button(main),
                ),
                if (main != null && trailer != null) ...[
                  const SizedBox(width: 10),
                  _trailerLink(trailer, wide: false),
                ],
              ],
            ),
          ),
        for (final line in below) Padding(padding: side, child: line),
        if (notice != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: notice,
          ),
        if (listed.isNotEmpty) ...[
          const SectionHeader('Downloading'),
          for (final d in listed)
            DownloadCard(
              d,
              removing: widget.changes.item == (d.isMovie, d.key),
              onTap: widget.manage == null ? null : () => widget.manage!(d),
            ),
        ],
        if (widget.stale case final stale?)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Text(
              stale,
              style: const TextStyle(color: wanted, fontSize: 12),
            ),
          ),
        if (when != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
            child: when,
          ),
      ],
    );
  }
}

/// What the large button does.
class _Main {
  const _Main(
    this.icon,
    this.label,
    this.onPressed, {
    this.fill,
    this.quiet = false,
    this.tooltip,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  /// How far through, 0 to 1.
  final double? fill;

  /// Not something to press on with.
  final bool quiet;
  final String? tooltip;
}
