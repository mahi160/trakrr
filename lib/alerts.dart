import 'data.dart';
import 'diagnostics.dart';
import 'media.dart';
import 'models.dart';
import 'why.dart';

/// Something worth a notification. Tapping it opens [open]: see [openTitle]
/// and [openActivity], or '' for the app alone.
typedef Alert = ({String id, String title, String body, String open});

const openActivity = 'activity';

/// Names a title well enough to find it in the library again.
String openTitle({
  required bool isMovie,
  int id = 0,
  int tmdbId = 0,
  int tvdbId = 0,
}) => '${isMovie ? 'movie' : 'show'}:$id:$tmdbId:$tvdbId';

/// The title [openTitle] named; null for anything else.
Media? titleToOpen(String open) {
  final parts = open.split(':');
  if (parts.length != 4 || !const ['movie', 'show'].contains(parts[0])) {
    return null;
  }
  final [id, tmdbId, tvdbId] = [
    for (final p in parts.skip(1)) int.tryParse(p) ?? 0,
  ];
  return Media({
    if (id > 0) 'id': id,
    'tmdbId': tmdbId,
    'tvdbId': tvdbId,
  }, isMovie: parts[0] == 'movie');
}

/// How far back a look goes, so a long absence is not a flood of news.
const _reach = Duration(days: 3);

/// The most downloads named one by one.
const _apart = 3;

/// What has finished downloading or got stuck since the last look, and the
/// [state] to keep for the next one. Nothing from before [since], which is when
/// notifications were turned on.
Future<({List<Alert> alerts, Map<String, dynamic> state})> findAlerts(
  Services services, {
  required Map<String, dynamic> state,
  required DateTime since,
  required DateTime now,
}) async {
  final next = {...state};
  final finished = <Alert>[];
  final stuck = <Alert>[];
  for (final movies in [false, true]) {
    final server = services.arr(movies: movies);
    if (!server.configured) continue;
    final key = '${server.name}|${server.identity}';
    var prior = state[key] as Map?;
    // Kept from before notifications were last turned off.
    if (DateTime.tryParse(prior?['since'] as String? ?? '')?.isBefore(since) ??
        false) {
      prior = null;
    }
    var from = [
      since,
      now.subtract(_reach),
      ?DateTime.tryParse(prior?['since'] as String? ?? ''),
    ].reduce((a, b) => a.isAfter(b) ? a : b).toUtc();
    try {
      final events = (await server.get('history/since', {
        'date': from.toIso8601String(),
        movies ? 'includeMovie' : 'includeSeries': 'true',
        if (!movies) 'includeEpisode': 'true',
      }) as List).cast<Map<String, dynamic>>();
      final queue = Download.group(
        await services.queueRecords(movies: movies),
        isMovie: movies,
      );
      final id = movies ? 'movieId' : 'episodeId';
      final fresh = [
        for (final e in events)
          if (DateTime.parse(e['date'] as String).isAfter(from)) e,
      ];
      // A better copy of what was there already is not news; a first copy
      // upgraded before it was told of is.
      final imports = <Object?, int>{};
      for (final e in fresh) {
        if (e['eventType'] == 'downloadFolderImported') {
          imports.update(e[id], (n) => n + 1, ifAbsent: () => 1);
        }
      }
      final upgraded = {
        for (final e in fresh)
          if ('${e['eventType']}'.endsWith('FileDeleted') &&
              e['data']?['reason'] == 'Upgrade' &&
              imports[e[id]] == 1)
            e[id],
      };
      final titles = <Object?, Map<Object?, Map<String, dynamic>>>{};
      for (final e in fresh) {
        if (e['eventType'] != 'downloadFolderImported') continue;
        if (upgraded.contains(e[id])) continue;
        (titles[e[movies ? 'movieId' : 'seriesId']] ??= {})[e[id]] = e;
      }
      for (final MapEntry(key: title, value: parts) in titles.entries) {
        final one = parts.values.first;
        final episode = one['episode'] as Map?;
        finished.add((
          id: '$key|$title',
          open: openTitle(isMovie: movies, id: title as int? ?? 0),
          title:
              one[movies ? 'movie' : 'series']?['title'] as String? ??
              'Download finished',
          body: movies
              ? 'Downloaded'
              : parts.length > 1
              ? '${parts.length} episodes downloaded'
              : episode == null
              ? 'An episode downloaded'
              : 'S${episode['seasonNumber']} • E${episode['episodeNumber']} - '
                    '${episode['title']} downloaded',
        ));
      }
      final now = [
        for (final d in queue)
          if (d.stuck) d,
      ];
      final known = (prior?['stuck'] as List?)?.toSet();
      for (final d in now) {
        // The first look only notes what is stuck already.
        if (known == null || known.contains(d.key)) continue;
        stuck.add((
          id: '$key|${d.key}',
          open: openActivity,
          title: '${d.title} is stuck',
          body: d.problems.firstOrNull ?? d.state,
        ));
      }
      for (final e in events) {
        final at = DateTime.parse(e['date'] as String);
        if (at.isAfter(from)) from = at.toUtc();
      }
      next[key] = {
        'since': from.toIso8601String(),
        'stuck': [for (final d in now) d.key],
      };
    } catch (e) {
      // Out of reach: looked at again from the same point.
      diagnose('alerts ${server.name}', e);
    }
  }
  Alert? late;
  final told = [...(state['told'] as List? ?? const []).cast<String>()];
  for (final movies in [false, true]) {
    if (late != null || !services.arr(movies: movies).configured) continue;
    try {
      late = await _late(
        services,
        movies: movies,
        told: told,
        since: since,
        now: now,
      );
    } catch (e) {
      diagnose('late ${services.arr(movies: movies).name}', e);
    }
  }
  if (told.isNotEmpty) {
    next['told'] = told.sublist(told.length > 200 ? told.length - 200 : 0);
  }
  return (
    alerts: [
      if (finished.length > _apart)
        (
          id: 'finished',
          open: '',
          title: '${finished.length} titles downloaded',
          body: finished.map((a) => a.title).join(', '),
        )
      else
        ...finished,
      ...stuck,
      ?late,
    ],
    state: next,
  );
}

/// How long something can be out before its absence is worth a word.
const _grace = Duration(days: 1);
const _stale = Duration(days: 7);

/// The first title that has been out for a day and is still not here, with the
/// reason, each told of once. One at a time: a reason can take an indexer
/// search to find.
Future<Alert?> _late(
  Services services, {
  required bool movies,
  required List<String> told,
  required DateTime since,
  required DateTime now,
}) async {
  final server = services.arr(movies: movies);
  final newest = now.subtract(_grace);
  final oldest = [
    since,
    now.subtract(_stale),
  ].reduce((a, b) => a.isAfter(b) ? a : b);
  // Nothing can have been out for long enough yet.
  if (!oldest.isBefore(newest)) return null;
  bool due(DateTime? at) =>
      at != null && at.isAfter(oldest) && !at.isAfter(newest);

  final candidates = <({String key, Media media, int? episode, String what})>[];
  if (movies) {
    for (final raw in (await server.get('movie') as List).cast<Map>()) {
      final m = Media(raw.cast<String, dynamic>(), isMovie: true);
      if (!m.monitored || m.downloaded || raw['isAvailable'] == false) continue;
      // Out since it was added or released for home, whichever is later.
      DateTime? out;
      for (final key in const ['added', 'digitalRelease', 'physicalRelease']) {
        final at = DateTime.tryParse(raw[key] as String? ?? '');
        if (at != null && !at.isAfter(now) && (out?.isBefore(at) ?? true)) {
          out = at;
        }
      }
      if (due(out)) {
        candidates.add((
          key: '${server.name}|m${m.id}',
          media: m,
          episode: null,
          what: '',
        ));
      }
    }
  } else {
    final calendar = await server.get('calendar', {
      'start': oldest.toUtc().toIso8601String(),
      'end': newest.toUtc().toIso8601String(),
      'includeSeries': 'true',
    }) as List;
    for (final e in calendar.cast<Map<String, dynamic>>()) {
      if (e['hasFile'] == true || e['monitored'] == false) continue;
      if ((e['seasonNumber'] as int? ?? 0) == 0) continue;
      if (!due(DateTime.tryParse(e['airDateUtc'] as String? ?? ''))) continue;
      if ((e['id'], e['series']) case (
        final int id,
        final Map<String, dynamic> series,
      )) {
        candidates.add((
          key: '${server.name}|e$id',
          media: Media(series, isMovie: false),
          episode: id,
          what: ' S${e['seasonNumber']} • E${e['episodeNumber']}',
        ));
      }
    }
  }

  for (final (:key, :media, :episode, :what) in candidates) {
    if (told.contains(key)) continue;
    final found = await findWhy(services, media, episodeId: episode);
    // Downloading, or no longer missing: looked at again next time.
    if (found == null) continue;
    var reason = found.reason;
    // A failed download says more than a search would.
    if (found.fixes.contains(Fix.search) &&
        !found.reason.startsWith('The last download failed')) {
      try {
        reason = (await askIndexers(services, media, found.episode)).reason;
      } catch (e) {
        // Told without the indexers' answer, so they are asked only once.
        diagnose('late search', e);
      }
    }
    told.add(key);
    return (
      id: key,
      title: '${media.title}$what is not here yet',
      body: reason,
      open: openTitle(
        isMovie: movies,
        id: media.id,
        tmdbId: media.tmdbId,
        tvdbId: media.tvdbId,
      ),
    );
  }
  return null;
}
