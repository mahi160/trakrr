import 'data.dart';
import 'diagnostics.dart';
import 'models.dart';

/// Something worth a notification.
typedef Alert = ({String id, String title, String body});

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
  return (
    alerts: [
      if (finished.length > _apart)
        (
          id: 'finished',
          title: '${finished.length} titles downloaded',
          body: finished.map((a) => a.title).join(', '),
        )
      else
        ...finished,
      ...stuck,
    ],
    state: next,
  );
}
