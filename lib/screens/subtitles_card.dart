import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../bazarr.dart';
import '../data.dart';
import '../diagnostics.dart';
import '../glass.dart';
import '../media.dart';
import '../theme.dart';
import '../widgets.dart';

/// The subtitles a downloaded movie, or a show's episodes, are missing, with
/// what Bazarr can do about them. Nothing when none are.
class SubtitlesCard extends StatefulWidget {
  const SubtitlesCard({
    super.key,
    required this.media,
    required this.services,
    required this.changes,
    this.taken = 0,
  });

  final Media media;
  final Services services;
  final Changes changes;

  /// Counts the subtitles picked elsewhere on the page.
  final int taken;

  @override
  State<SubtitlesCard> createState() => _SubtitlesCardState();
}

/// An episode that lacks subtitles.
typedef _Lacking = ({int id, String what, List<Subtitle> missing});

class _SubtitlesCardState extends State<SubtitlesCard> {
  /// A movie's; null for a show, or while unknown.
  Subtitles? _movie;
  List<_Lacking>? _episodes;
  String? _error;
  bool _all = false;

  /// Looks again while Bazarr works through what was asked.
  Timer? _again;
  int _looks = 0;

  Media get media => widget.media;
  Bazarr get bazarr => widget.services.bazarr;

  @override
  void initState() {
    super.initState();
    _look();
  }

  @override
  void didUpdateWidget(SubtitlesCard old) {
    super.didUpdateWidget(old);
    if (old.taken != widget.taken) _watch();
  }

  @override
  void dispose() {
    _again?.cancel();
    super.dispose();
  }

  Future<void> _look() async {
    try {
      if (media.isMovie) {
        final found = await bazarr.movie(media.id);
        if (mounted) setState(() => _movie = found);
      } else {
        final subtitles = await bazarr.episodes(media.id);
        final names = await widget.services.episodes(media.id);
        names.sort((a, b) {
          final season = (a['seasonNumber'] as int).compareTo(
            b['seasonNumber'] as int,
          );
          return season != 0
              ? season
              : (a['episodeNumber'] as int).compareTo(
                  b['episodeNumber'] as int,
                );
        });
        final lacking = <_Lacking>[
          for (final e in names)
            if (subtitles[e['id']] case final s? when s.missing.isNotEmpty)
              (
                id: e['id'] as int,
                what: 'S${e['seasonNumber']} • E${e['episodeNumber']}',
                missing: s.missing,
              ),
        ];
        if (mounted) setState(() => _episodes = lacking);
      }
      if (mounted) setState(() => _error = null);
    } catch (e) {
      diagnose('subtitles', e);
      if (mounted) setState(() => _error = '$e');
    }
  }

  void _watch() {
    _again?.cancel();
    _looks = 0;
    _again = Timer.periodic(const Duration(seconds: 5), (timer) {
      if (++_looks >= 12) timer.cancel();
      _look();
    });
  }

  Future<void> _ask(Future<void> Function() search) async {
    final done = await widget.changes.run(search, done: 'Bazarr is searching');
    if (done && mounted) _watch();
  }

  Future<void> _choose({int? episode, String? what}) async {
    final taken = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => SubtitleOffersScreen(
          media: media,
          bazarr: bazarr,
          episode: episode,
          what: what,
        ),
      ),
    );
    if ((taken ?? false) && mounted) _watch();
  }

  Widget _button(String label, VoidCallback onPressed, {bool main = false}) {
    final act = widget.changes.busy ? null : onPressed;
    return main
        ? FilledButton.tonal(onPressed: act, child: Text(label))
        : TextButton(onPressed: act, child: Text(label));
  }

  List<Widget> _ofMovie(Subtitles subtitles) => [
    Text(
      subtitles.here.isEmpty
          ? 'None yet.'
          : {for (final s in subtitles.here) s.label}.join(', '),
      style: const TextStyle(height: 1.4),
    ),
    Text(
      'Missing: ${subtitles.missing.map((s) => s.label).join(', ')}',
      style: const TextStyle(color: wanted),
    ),
    const SizedBox(height: 8),
    Wrap(
      spacing: 8,
      children: [
        _button(
          'Find missing',
          () => _ask(() => bazarr.findForMovie(media.id)),
          main: true,
        ),
        _button('Choose one', _choose),
      ],
    ),
  ];

  List<Widget> _ofShow(List<_Lacking> lacking) {
    const few = 4;
    return [
      Text(
        lacking.length == 1
            ? '1 episode is missing subtitles.'
            : '${lacking.length} episodes are missing subtitles.',
        style: const TextStyle(color: wanted),
      ),
      for (final e in _all ? lacking : lacking.take(few))
        Row(
          children: [
            Expanded(
              child: Text(
                '${e.what}  ${e.missing.map((s) => s.label).join(', ')}',
              ),
            ),
            IconButton(
              tooltip: 'Find for ${e.what}',
              icon: const Icon(Icons.search),
              onPressed: widget.changes.busy
                  ? null
                  : () => _ask(() async {
                      for (final language in e.missing) {
                        await bazarr.findForEpisode(media.id, e.id, language);
                      }
                    }),
            ),
            IconButton(
              tooltip: 'Choose for ${e.what}',
              icon: const Icon(Icons.format_list_bulleted),
              onPressed: () => _choose(episode: e.id, what: e.what),
            ),
          ],
        ),
      const SizedBox(height: 4),
      Wrap(
        spacing: 8,
        children: [
          _button(
            'Find all missing',
            () => _ask(() => bazarr.findForShow(media.id)),
            main: true,
          ),
          if (lacking.length > few)
            _button(
              _all ? 'Show fewer' : 'Show all',
              () => setState(() => _all = !_all),
            ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final rows = [
      if (_movie case final movie? when movie.missing.isNotEmpty)
        ..._ofMovie(movie),
      if (_episodes case final episodes? when episodes.isNotEmpty)
        ..._ofShow(episodes),
      if (_error case final error?)
        Text(error, style: const TextStyle(color: muted)),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(gutter, 12, gutter, 0),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: context.surface,
        borderRadius: BorderRadius.circular(24),
      ),
      child: ListenableBuilder(
        listenable: widget.changes,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Subtitles',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            ...rows,
          ],
        ),
      ),
    );
  }
}

/// What the providers have, to pick by hand. Pops true once one is taken.
class SubtitleOffersScreen extends StatefulWidget {
  const SubtitleOffersScreen({
    super.key,
    required this.media,
    required this.bazarr,
    this.episode,
    this.what,
  });

  final Media media;
  final Bazarr bazarr;
  final int? episode;
  final String? what;

  @override
  State<SubtitleOffersScreen> createState() => _SubtitleOffersScreenState();
}

class _SubtitleOffersScreenState extends State<SubtitleOffersScreen> {
  final _changes = Changes();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _changes.messenger = ScaffoldMessenger.of(context);
  }

  @override
  void dispose() {
    _changes.dispose();
    super.dispose();
  }

  Future<void> _take(SubtitleOffer offer) async {
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context);
    final movie = widget.media.isMovie;
    final taken = await _changes.run(
      () => widget.bazarr.take(
        offer,
        movie: movie ? widget.media.id : null,
        series: movie ? null : widget.media.id,
        episode: widget.episode,
      ),
      done: 'Bazarr is downloading it',
      item: offer,
    );
    if (taken && (route?.isCurrent ?? false)) navigator.pop(true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    extendBodyBehindAppBar: true,
    appBar: GlassBar(
      'Choose a subtitle',
      subtitle: [widget.media.title, ?widget.what].join(' • '),
    ),
    body: Loader<List<SubtitleOffer>>(
      waiting: 'Asking the subtitle providers. This can take a minute.',
      load: () => widget.bazarr.offers(
        movie: widget.media.isMovie ? widget.media.id : null,
        episode: widget.episode,
      ),
      builder: (context, offers) {
        if (offers.isEmpty) return const Message('Nothing found.');
        return ListenableBuilder(
          listenable: _changes,
          builder: (context, _) => ListView.builder(
            padding: pagePadding(context),
            itemCount: offers.length,
            itemBuilder: (context, i) => ListTile(
              enabled: !_changes.busy,
              title: Text(
                offers[i].title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                _changes.item == offers[i] ? 'Sending…' : offers[i].detail,
                style: const TextStyle(color: muted, fontSize: 12),
              ),
              trailing: const Icon(Icons.download_rounded),
              onTap: () => _take(offers[i]),
            ),
          ),
        );
      },
    ),
  );
}
