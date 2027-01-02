import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../extras.dart';
import '../jellyfin.dart';
import '../media.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'add_sheet.dart';
import 'details_widgets.dart';
import 'downloads.dart';
import 'now_card.dart';
import 'releases.dart';
import 'subtitles_card.dart';
import 'why_card.dart';
import 'seasons.dart';
import '../glass.dart';
import '../motion.dart';
import '../poster_theme.dart';
import 'title_hero.dart';

/// Everything about one title, and what can be done with it.
class DetailsScreen extends StatefulWidget {
  const DetailsScreen({
    super.key,
    required this.media,
    required this.services,
    required this.onOpen,
    this.flight,
  });

  final Media media;
  final Services services;
  final Future<void> Function(Media) onOpen;

  /// The picture that was tapped to come here.
  final Tapped? flight;

  @override
  State<DetailsScreen> createState() => _DetailsScreenState();
}

class _DetailsScreenState extends State<DetailsScreen> {
  Extras? _extras;
  String? _extrasError;
  List<Person> _radarrCast = const [];
  bool _expanded = false;
  final _changes = Changes();

  /// Under the page's own theme, for sheets and dialogs to take it.
  late BuildContext _themed = context;

  /// How far the header has frosted over, 0 to 1.
  final _scrolled = ValueNotifier(0.0);

  bool get _busy => _changes.busy;

  Services get services => widget.services;
  late final _library = services.library(movies: widget.media.isMovie);

  /// Fetches of the library before this page asked.
  late final int _since;

  List<Media>? _searched;
  Media? _copy;

  /// The library's copy once there is one, so changes show up here.
  Media get media {
    // Searched once per list: this is read many times in every build.
    if (!identical(_library.data, _searched)) {
      _searched = _library.data;
      _copy = _searched?.where(widget.media.isSameAs).firstOrNull;
    }
    final copy = _copy;
    if (copy != null) return copy;
    // A list fetched since no longer has it, so its library id is dead.
    if (widget.media.inLibrary && _library.fetches > _since) return _gone;
    return widget.media;
  }

  /// The title without what only a library copy has.
  late final _gone = Media(
    {...widget.media.raw}..removeWhere((key, _) => _ofLibrary.contains(key)),
    isMovie: _isMovie,
  );

  static const _ofLibrary = {
    'id', 'path', 'rootFolderPath', 'folderName', 'added', 'monitored', //
    'qualityProfileId', 'hasFile', 'movieFile', 'movieFileId', 'sizeOnDisk',
    'statistics',
  };

  bool get _isMovie => widget.media.isMovie;

  String get _server => services.arr(movies: media.isMovie).name;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _changes.messenger = ScaffoldMessenger.of(context);
  }

  @override
  void dispose() {
    _library.removeListener(_loadCollection);
    _changes.dispose();
    _scrolled.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _since = _library.fetches;
    // Asked again at once if a saved list lacks a title that claims to be in it.
    _library.load(
      force:
          widget.media.inLibrary &&
          !(_library.data?.any(widget.media.isSameAs) ?? true),
    );
    _library.addListener(_loadCollection);
    if (services.jellyfin.configured) services.watched.load();
    if (_collectionId != null) services.collections.load();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadExtras());
  }

  Future<void> _loadExtras() async {
    if (!mounted) return;
    final region = View.of(context).platformDispatcher.locale.countryCode;
    final title = media;
    try {
      final extras = await services.extras(title, region ?? 'US');
      if (mounted) setState(() => _extras = extras);
    } catch (e) {
      if (mounted) setState(() => _extrasError = '$e');
    }
    if (title.isMovie && title.inLibrary && (_extras?.cast.isEmpty ?? true)) {
      try {
        final cast = await services.radarrCast(title.id);
        if (mounted) setState(() => _radarrCast = cast);
      } catch (_) {
        // The page works without a cast list.
      }
    }
  }

  /// The library's copy may know the series when what was tapped did not.
  void _loadCollection() {
    if (_collectionId == null || !mounted) return;
    services.collections.load();
    setState(() {});
  }

  /// The film series a movie belongs to.
  int? get _collectionId {
    if (!widget.media.isMovie || !services.radarr.configured) return null;
    final collection = media.raw['collection'] as Map?;
    return collection?['tmdbId'] as int?;
  }

  FilmSet? get _collection => _collectionId == null
      ? null
      : services.collections.data
            ?.where((s) => s.tmdbId == _collectionId)
            .firstOrNull;

  void _releases() =>
      push(context, (_) => ReleasesScreen(media: media, services: services));

  void _openImdb() =>
      openLink(context, Uri.https('www.imdb.com', '/title/${media.imdbId}/'));

  void _add() => showModalBottomSheet<void>(
    context: _themed,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) =>
        AddSheet(media: media, services: services, changes: _changes),
  );

  Future<void> _delete() async {
    final title = media;
    var files = false;
    final confirmed = await showDialog<bool>(
      context: _themed,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          backgroundColor: context.surface,
          // A long title and large text leave the choice no room otherwise.
          scrollable: true,
          title: Text('Delete ${title.title}?'),
          content: CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Also delete the files on disk'),
            subtitle: Text(
              files
                  ? 'This cannot be undone. Import lists will not add it again.'
                  : 'The files are kept.',
              style: const TextStyle(color: muted),
            ),
            value: files,
            onChanged: (v) => setDialog(() => files = v ?? false),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context)!;
    final deleted = await _changes.run(
      () => services.delete(title, files: files),
      done: 'Removed ${title.title}',
    );
    // Back may have been pressed meanwhile, or another title opened on top.
    if (!deleted || !route.isActive) return;
    if (route.isCurrent) {
      navigator.pop();
    } else {
      navigator.removeRoute(route);
    }
  }

  Future<void> _quality() async {
    final title = media;
    var profiles = <Map<String, dynamic>>[];
    final loaded = await _changes.run(
      () async => profiles = await services.profiles(movies: title.isMovie),
    );
    if (!loaded || !mounted) return;
    final chosen = await showModalBottomSheet<int>(
      context: _themed,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final p in profiles)
              ListTile(
                title: Text(p['name'] as String),
                trailing: p['id'] == title.qualityProfileId
                    ? Icon(Icons.check, color: context.accent)
                    : null,
                onTap: () => Navigator.pop(context, p['id'] as int),
              ),
          ],
        ),
      ),
    );
    if (chosen == null || chosen == title.qualityProfileId || !mounted) return;
    await _changes.run(
      () => services.setProfile(title, chosen),
      done: 'Quality changed',
    );
  }

  JellyItem? get _onJellyfin => services.watchIndex.find(media);

  /// The picture tapped, all the way: another one arriving would swap it under
  /// the user's eyes.
  String? get _poster => widget.flight?.url ?? media.poster;

  bool get _hasSubtitles =>
      services.bazarr.configured && media.inLibrary && media.hasFiles;

  /// Subtitles picked from the menu, for the card to look again.
  int _subtitlesTaken = 0;

  Future<void> _chooseSubtitles() async {
    final taken = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            SubtitleOffersScreen(media: media, bazarr: services.bazarr),
      ),
    );
    if ((taken ?? false) && mounted) setState(() => _subtitlesTaken++);
  }

  @override
  Widget build(BuildContext context) => PosterTheme(
    url: _poster,
    under: widget.flight?.image,
    child: Builder(
      builder: (themed) {
        _themed = themed;
        return _scaffold(themed);
      },
    ),
  );

  Widget _scaffold(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(GlassBar.height),
        child: ListenableBuilder(
          listenable: Listenable.merge([_scrolled, _library, _changes]),
          builder: (context, _) => GlassBar(
            media.title,
            frost: _scrolled.value,
            actions: [?_menu(_scrolled.value)],
          ),
        ),
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([
          _changes,
          _library,
          if (services.jellyfin.configured) services.watched,
          if (_collectionId != null) services.collections,
          services.queue,
        ]),
        builder: (context, _) => Stack(
          children: [
            NotificationListener<ScrollUpdateNotification>(
              onNotification: (scroll) {
                // Only the page: the rails in it scroll sideways.
                if (scroll.metrics.axis == Axis.vertical) {
                  // Once the name is on its way out, the bar takes it over.
                  _scrolled.value = ((scroll.metrics.pixels - 240) / 100).clamp(
                    0,
                    1,
                  );
                }
                return false;
              },
              child: _page(context),
            ),
            if (_busy)
              Positioned(
                left: 0,
                right: 0,
                top: MediaQuery.paddingOf(context).top,
                child: const LinearProgressIndicator(),
              ),
          ],
        ),
      ),
    );
  }

  Widget _page(BuildContext context) {
    final media = this.media;
    final extras = _extras;
    final cast = extras != null && extras.cast.isNotEmpty
        ? extras.cast
        : _radarrCast;
    const side = EdgeInsets.symmetric(horizontal: gutter);
    final padding = MediaQuery.paddingOf(context);
    // Each part stays alive while scrolled away, keeping open seasons and the
    // watch on downloads. Only the episodes are built as they come into view.
    return CustomScrollView(
      slivers: [
        _section([
          TitleHero(
            media: media,
            url: _poster,
            flight: widget.flight,
            children: [
              Grows(
                key: const ValueKey('now'),
                child: Downloads(
                  media: media,
                  services: services,
                  changes: _changes,
                  onFinished: () {
                    _library.load(force: true);
                    for (final queue in services.queues) {
                      queue.load(force: true);
                    }
                  },
                  builder: (context, downloads, manage, stale) => NowCard(
                    media: media,
                    services: services,
                    changes: _changes,
                    item: _onJellyfin,
                    trailer: media.trailerId ?? _extras?.trailerId,
                    downloads: downloads,
                    manage: manage,
                    stale: stale,
                    onAdd: _add,
                    onDownload: _search,
                  ),
                ),
              ),
            ],
          ),
          if (media.inLibrary)
            Grows(
              key: const ValueKey('why'),
              child: WhyCard(
                // Asked afresh once any of these has changed.
                key: ValueKey((
                  media.monitored,
                  media.state?.label,
                  media.qualityProfileId,
                )),
                media: media,
                services: services,
                changes: _changes,
                onQuality: _quality,
              ),
            ),
          if (_hasSubtitles)
            Grows(
              key: const ValueKey('subtitles'),
              child: SubtitlesCard(
                // A new file has subtitles of its own.
                key: ValueKey((media.id, media.sizeOnDisk)),
                media: media,
                services: services,
                changes: _changes,
                taken: _subtitlesTaken,
              ),
            ),
          if (media.overview.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
              child: _overview(media.overview),
            ),
          if (media.fileFacts.isNotEmpty) ...[
            const SectionHeader('File'),
            Padding(
              padding: side,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [for (final fact in media.fileFacts) FactTag(fact)],
              ),
            ),
          ],
        ]),
        if (!media.isMovie && media.inLibrary)
          Seasons(
            key: const ValueKey('seasons'),
            media: media,
            services: services,
            changes: _changes,
          ),
        SliverPadding(
          key: const ValueKey('rest'),
          padding: EdgeInsets.only(bottom: padding.bottom + 24),
          sliver: _section([
            if (_collection case final set?) ...[
              SectionHeader(set.title, subtitle: 'The whole collection'),
              PosterRail(items: set.films, onOpen: widget.onOpen),
            ],
            if (cast.isNotEmpty) ...[
              const SectionHeader('Cast'),
              CastRail(cast),
            ],
            if (extras != null) ...[
              SectionHeader(
                'Where to watch',
                subtitle: 'In ${extras.region}, from JustWatch',
              ),
              if (extras.providers.isEmpty)
                const Padding(
                  padding: side,
                  child: Text(
                    'No streaming listings.',
                    style: TextStyle(color: muted),
                  ),
                )
              else
                ProviderRail(extras.providers),
              if (extras.similar.isNotEmpty) ...[
                const SectionHeader('More like this'),
                PosterRail(items: extras.similar, onOpen: widget.onOpen),
              ],
            ],
            if (_extrasError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(gutter, 16, gutter, 0),
                child: Text(
                  _extrasError!,
                  style: const TextStyle(color: muted),
                ),
              ),
            if (media.about() case final rows when rows.isNotEmpty) ...[
              const SectionHeader('About'),
              Padding(padding: side, child: AboutTable(rows)),
            ],
          ]),
        ),
      ],
    );
  }

  /// Full-width widgets as one part of the page.
  Widget _section(List<Widget> children) => SliverToBoxAdapter(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );

  /// Four lines, with a way to read the rest when there is more.
  Widget _overview(String text) {
    const style = TextStyle(fontSize: 15, height: 1.55);
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(
            text: text,
            style: DefaultTextStyle.of(context).style.merge(style),
          ),
          maxLines: 4,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final long = painter.didExceedMaxLines;
        painter.dispose();
        void toggle() => setState(() => _expanded = !_expanded);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              // The button below says what a tap does.
              excludeFromSemantics: true,
              onTap: long ? toggle : null,
              child: Text(
                text,
                maxLines: _expanded ? null : 4,
                overflow: _expanded ? null : TextOverflow.ellipsis,
                style: style,
              ),
            ),
            if (long)
              Align(
                alignment: Alignment.centerLeft,
                child: Semantics(
                  expanded: _expanded,
                  child: TextButton(
                    // Lines up with the text above.
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      alignment: Alignment.centerLeft,
                    ),
                    onPressed: toggle,
                    child: Text(_expanded ? 'Less' : 'More'),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  /// Asks the server to look for it and take the best there is.
  void _search() => _changes.run(
    () => services.searchReleases(media),
    done: '$_server is searching',
  );

  /// Everything that is not the next thing to do.
  Widget? _menu(double frost) {
    final media = this.media;
    if (!media.inLibrary && media.imdbId == null) return null;
    return PopupMenuButton<VoidCallback>(
      tooltip: 'More actions',
      icon: const Icon(Icons.more_horiz),
      // Over clear glass the artwork may be anything.
      style: frost < 1
          ? const ButtonStyle(
              backgroundColor: WidgetStatePropertyAll(Colors.black45),
            )
          : null,
      enabled: !_busy,
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        if (media.inLibrary) ...[
          PopupMenuItem(
            value: () => _changes.run(
              () => services.setMonitored(media, !media.monitored),
              done: media.monitored ? 'Not monitored' : 'Monitored',
            ),
            child: Text(media.monitored ? 'Stop monitoring' : 'Monitor'),
          ),
          PopupMenuItem(
            value: _search,
            child: const Text('Search for downloads'),
          ),
          if (media.isMovie)
            PopupMenuItem(
              value: _releases,
              child: const Text('Choose a release'),
            ),
          if (media.isMovie && _hasSubtitles)
            PopupMenuItem(
              value: _chooseSubtitles,
              child: const Text('Choose subtitles'),
            ),
          PopupMenuItem(value: _quality, child: const Text('Change quality')),
          PopupMenuItem(
            value: () => _changes.run(
              () => services.rescan(media),
              done: '$_server is rescanning',
            ),
            child: const Text('Refresh and scan'),
          ),
          // Their row is left out until then.
          if (!media.isMovie && media.seasons.any(Media.isIdleSpecials))
            PopupMenuItem(
              value: () => _changes.run(
                () => services.setSeasonMonitored(media, 0, true),
                done: 'Specials monitored',
              ),
              child: const Text('Monitor specials'),
            ),
        ],
        if (media.imdbId != null)
          PopupMenuItem(value: _openImdb, child: const Text('Open in IMDb')),
        if (media.inLibrary)
          PopupMenuItem(value: _delete, child: const Text('Delete')),
      ],
    );
  }
}
