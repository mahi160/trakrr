import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../diagnostics.dart';
import '../jellyfin.dart';
import '../media.dart';
import '../theme.dart';
import '../widgets.dart';
import 'watching.dart';

/// The first thing to know about a title: whether it is playing, what there is
/// to watch, and when more of it is out.
class NowCard extends StatefulWidget {
  const NowCard({
    super.key,
    required this.media,
    required this.services,
    required this.changes,
    required this.onMark,
    this.item,
  });

  final Media media;
  final Services services;
  final Changes changes;

  /// The title on Jellyfin, when it is there.
  final JellyItem? item;

  /// Marks the whole title watched or not.
  final void Function(JellyItem item, bool played) onMark;

  @override
  State<NowCard> createState() => _NowCardState();
}

class _NowCardState extends State<NowCard> with Polling {
  List<Playing> _playing = const [];

  /// A show's episodes on Jellyfin, in order, without specials.
  List<JellyItem>? _episodes;

  /// What the next episode to air is called.
  String? _airing;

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

  /// A label with what goes with it at the far end.
  Widget _heading(String label, String aside, {Color? color}) => Row(
    children: [
      Expanded(
        child: Text(
          label,
          style: TextStyle(
            color: color ?? context.accentText,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      if (aside.isNotEmpty)
        Flexible(
          child: Text(
            aside,
            textAlign: TextAlign.end,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: muted, fontSize: 12),
          ),
        ),
    ],
  );

  static const _name = TextStyle(fontSize: 16, fontWeight: FontWeight.w700);

  Widget _bar(double value) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: LinearProgressIndicator(
      value: value,
      minHeight: 4,
      backgroundColor: outline,
      borderRadius: BorderRadius.circular(2),
    ),
  );

  List<Widget> _nowPlaying(Playing p) => [
    _heading(p.paused ? 'Paused' : 'Playing now', p.who),
    const SizedBox(height: 6),
    Text(p.item.isEpisode ? p.item.detail : media.title, style: _name),
    _bar(p.progress),
    if (_left(p.item, p.progress) case final left when left.isNotEmpty)
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(left, style: const TextStyle(color: muted, fontSize: 12)),
      ),
    const SizedBox(height: 2),
  ];

  List<Widget> _watch(JellyItem item) {
    final next = item.isMovie ? item : _next;
    final episodes = _episodes;
    final progress = next?.progress ?? 0;
    final finished = item.isMovie
        ? item.played
        : episodes != null && next == null && episodes.isNotEmpty;
    final unwatched = item.isMovie ? 0 : item.unplayed;
    final label = finished || item.played
        ? 'Watched'
        : progress > 0
        ? 'Continue watching'
        : item.isMovie
        ? 'Ready to watch'
        : 'Up next';
    final aside = progress > 0 && !item.played
        ? _left(next!, progress)
        : unwatched > 0
        ? '$unwatched unwatched'
        : item.isMovie && item.played && item.lastPlayed != null
        ? dayLabel(dayOf(item.lastPlayed!), services.now())
        : '';
    return [
      _heading(label, aside),
      if (!item.isMovie && next != null && !item.played) ...[
        const SizedBox(height: 6),
        Text(next.detail, style: _name),
      ],
      if (progress > 0 && !item.played) _bar(progress),
      const SizedBox(height: 10),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          TextButton(
            onPressed: widget.changes.busy
                ? null
                : () => widget.onMark(item, !item.played),
            child: Text(item.played ? 'Mark unwatched' : 'Mark watched'),
          ),
          FilledButton.icon(
            onPressed: () => openInJellyfin(
              context,
              services,
              item.played ? item.id : (next ?? item).id,
            ),
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(progress > 0 && !item.played ? 'Resume' : 'Play'),
          ),
        ],
      ),
    ];
  }

  /// When more is out: the day at one end, the time or how far off at the other.
  List<Widget> _coming() {
    final now = services.now();
    final String label, name, day, aside;
    if (media.nextAiring case final at? when at.isAfter(now)) {
      label = 'Next episode';
      name = _airing ?? '';
      day = dayLabel(dayOf(at), now);
      aside = TimeOfDay.fromDateTime(at).format(context);
    } else if (media.isMovie && !media.downloaded) {
      final next = media.nextRelease(dayOf(now));
      if (next == null) return const [];
      // Counted in UTC, where every day is as long as the next.
      final away = DateTime.utc(
        next.day.year,
        next.day.month,
        next.day.day,
      ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
      label = next.kind;
      name = '';
      day = dayLabel(next.day, now);
      aside = away > 1 ? 'in $away days' : '';
    } else {
      return const [];
    }
    return [
      _heading(label, name, color: muted),
      const SizedBox(height: 4),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 12,
        children: [
          Text(day, style: _name),
          if (aside.isNotEmpty) Text(aside, style: _name),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final now = [
      for (final p in _playing) _nowPlaying(p),
      if (_playing.isEmpty)
        if (widget.item case final item?) _watch(item),
    ];
    final coming = _coming();
    final parts = [...now, if (coming.isNotEmpty) coming];
    return parts.isEmpty
        ? const SizedBox.shrink()
        : Container(
            margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, part) in parts.indexed) ...[
                  if (i > 0) const Divider(height: 24, color: outline),
                  ...part,
                ],
              ],
            ),
          );
  }
}
