import 'data.dart';
import 'diagnostics.dart';
import 'media.dart';
import 'models.dart';

/// What can be done about a missing title.
enum Fix { monitor, search, download, choose, quality }

/// The episode of a show that is explained, and how many more are missing.
typedef MissingEpisode = ({int id, String what, int more});

/// Why a title in the library has no file.
class Diagnosis {
  Diagnosis(
    this.reason, {
    this.fixes = const [],
    this.episode,
    this.unmonitored = const [],
    this.offer,
  });

  final String reason;
  final List<Fix> fixes;
  final MissingEpisode? episode;

  /// The episodes [Fix.monitor] turns on; empty for the title itself.
  final List<int> unmonitored;

  /// What [Fix.download] takes.
  final Offer? offer;
}

/// A calendar date as the server writes it, not moved to local time.
DateTime? _day(Object? text) => text is String && text.length >= 10
    ? DateTime.tryParse(text.substring(0, 10))
    : null;

String _notOut(Media m, DateTime now) {
  final today = dayOf(now);
  DateTime? ahead(String key) {
    final day = _day(m.raw[key]);
    return day != null && day.isAfter(today) ? day : null;
  }

  if (ahead('digitalRelease') case final day?) {
    return 'Not out at home yet. The digital release is on ${dateLabel(day)}.';
  }
  if (ahead('physicalRelease') case final day?) {
    return 'Not out at home yet. The disc is released on ${dateLabel(day)}.';
  }
  if (ahead('inCinemas') case final day?) {
    return 'Not released yet. It is in cinemas from ${dateLabel(day)}.';
  }
  return 'Not out at home yet, and no date has been announced.';
}

/// Newest first; a season released at once goes by its numbers.
int _newest(Map<String, dynamic> a, Map<String, dynamic> b) {
  for (final key in ['airDateUtc', 'seasonNumber', 'episodeNumber']) {
    final order = '${b[key]}'
        .padLeft(4, '0')
        .compareTo('${a[key]}'.padLeft(4, '0'));
    if (order != 0) return order;
  }
  return 0;
}

/// Health messages that stop everything, not just one indexer of several.
final _blocking = RegExp(
  r'no indexers|all indexers|no download client|all download clients|'
  r'unable to communicate with',
  caseSensitive: false,
);

/// What is known without asking the indexers; null when there is nothing to
/// explain, such as while it is downloading, which the page already shows.
/// [episodeId] asks about that episode of a show instead of the newest missing.
Future<Diagnosis?> findWhy(Services services, Media m, {int? episodeId}) async {
  if (!m.inLibrary) return null;
  final server = services.arr(movies: m.isMovie);
  final name = server.name;
  final downloads = await services.downloadsOf(m);
  MissingEpisode? episode;

  if (m.isMovie) {
    if (m.downloaded || downloads.isNotEmpty) return null;
    if (!m.monitored) {
      return Diagnosis(
        '$name is not monitoring it, so it will not download by itself.',
        fixes: const [Fix.monitor],
      );
    }
    if (m.raw['isAvailable'] == false) {
      return Diagnosis(_notOut(m, services.now()));
    }
  } else {
    final now = services.now();
    final coming = {
      for (final d in downloads)
        for (final r in d.records) r['episodeId'],
    };
    // Aired, not here and not on its way, newest first. Specials are left out.
    final gone = [
      for (final e in await services.episodes(m.id))
        if (e['hasFile'] != true &&
            (episodeId == null || e['id'] == episodeId) &&
            (e['seasonNumber'] as int? ?? 0) > 0 &&
            !coming.contains(e['id']) &&
            (DateTime.tryParse(e['airDateUtc'] as String? ?? '')
                    ?.isBefore(now) ??
                false))
          e,
    ]..sort(_newest);
    if (gone.isEmpty) return null;
    final watched = [
      for (final e in gone)
        if (m.monitored && e['monitored'] == true) e,
    ];
    final first = watched.firstOrNull ?? gone.first;
    episode = (
      id: first['id'] as int,
      what: 'S${first['seasonNumber']} • E${first['episodeNumber']}',
      more: (watched.isEmpty ? gone : watched).length - 1,
    );
    if (watched.isEmpty) {
      return Diagnosis(
        m.monitored
            ? 'Its missing episodes are not monitored, so they will not '
                  'download by themselves.'
            : '$name is not monitoring this show, so nothing will download '
                  'by itself.',
        fixes: const [Fix.monitor],
        episode: episode,
        unmonitored: m.monitored ? [for (final e in gone) e['id'] as int] : [],
      );
    }
  }

  try {
    for (final raw in await server.get('health') as List) {
      final problem = Problem(raw as Map<String, dynamic>, server: name);
      if (problem.matters && _blocking.hasMatch(problem.message)) {
        return Diagnosis(
          '$name cannot get it: ${problem.message}',
          episode: episode,
        );
      }
    }
  } catch (e) {
    diagnose('why health', e);
  }

  try {
    final events = (await server.get(
      m.isMovie ? 'history/movie' : 'history/series',
      {m.isMovie ? 'movieId' : 'seriesId': '${m.id}'},
    ) as List).cast<Map<String, dynamic>>();
    final mine = [
      for (final e in events)
        if (m.isMovie || e['episodeId'] == episode!.id) e,
    ]..sort((a, b) => '${b['date']}'.compareTo('${a['date']}'));
    if (mine.firstOrNull case {'eventType': 'downloadFailed'}) {
      final why = mine.first['data']?['message'] as String?;
      return Diagnosis(
        why == null || why.isEmpty
            ? 'The last download failed.'
            : 'The last download failed: $why',
        fixes: const [Fix.search],
        episode: episode,
      );
    }
  } catch (e) {
    diagnose('why history', e);
  }

  return Diagnosis(
    'It is out and monitored, but nothing has been picked up yet.',
    fixes: const [Fix.search],
    episode: episode,
  );
}

/// Asks the indexers, which takes a while, and says what they have.
Future<Diagnosis> askIndexers(
  Services services,
  Media m,
  MissingEpisode? episode,
) async {
  final offers = await services.offers(m, episode: episode?.id);
  return summarise(
    offers,
    server: services.arr(movies: m.isMovie).name,
    episode: episode,
  );
}

/// The server's reasons for turning a release down, in everyday words.
const _reasons = <(String, String, String)>[
  // (what its message contains, one release, several)
  ('larger than maximum', 'is too big', 'are too big'),
  ('smaller than minimum', 'is too small', 'are too small'),
  (
    'not wanted in profile',
    'is in a quality you do not want',
    'are in a quality you do not want',
  ),
  ('is wanted, but found', 'is in another language', 'are in another language'),
  (
    'not enough seeders',
    'does not have enough seeders',
    'do not have enough seeders',
  ),
  (
    'custom format',
    'scores too low on your custom formats',
    'score too low on your custom formats',
  ),
  ('retention', 'is too old', 'are too old'),
  ('blocklist', 'failed before', 'failed before'),
  ('unknown movie', 'is for another title', 'are for another title'),
  ('unknown series', 'is for another title', 'are for another title'),
  ('wrong movie', 'is for another title', 'are for another title'),
  ('wrong series', 'is for another title', 'are for another title'),
  ('wrong season', 'is for other episodes', 'are for other episodes'),
  ('wrong episode', 'is for other episodes', 'are for other episodes'),
];

const _elsewhere = {'is for another title', 'is for other episodes'};

/// Reasons that a different quality profile could lift.
const _ofProfile = {
  'is too big',
  'is too small',
  'is in a quality you do not want',
  'scores too low on your custom formats',
};

(String, String) _inWords(String rejection) {
  final text = rejection.toLowerCase();
  for (final (sign, one, many) in _reasons) {
    if (text.contains(sign)) return (one, many);
  }
  return ('was turned down: $rejection', 'were turned down: $rejection');
}

Diagnosis summarise(
  List<Offer> offers, {
  required String server,
  MissingEpisode? episode,
}) {
  final fits = offers.where((o) => o.rejections.isEmpty).firstOrNull;
  if (fits != null) {
    return Diagnosis(
      'A release that fits is there now.',
      fixes: const [Fix.download, Fix.choose],
      episode: episode,
      offer: fits,
    );
  }
  if (offers.isEmpty) {
    return Diagnosis(
      'No indexer has it yet. $server keeps looking.',
      episode: episode,
    );
  }
  // Releases of something else say nothing about why this one is missing.
  final own = [
    for (final o in offers)
      if (!o.rejections.any((r) => _elsewhere.contains(_inWords(r).$1))) o,
  ];
  if (own.isEmpty) {
    return Diagnosis(
      'The indexers only have releases of other things.',
      fixes: const [Fix.choose],
      episode: episode,
    );
  }
  final counts = <(String, String), int>{};
  for (final o in own) {
    for (final reason in {for (final r in o.rejections) _inWords(r)}) {
      counts.update(reason, (n) => n + 1, ifAbsent: () => 1);
    }
  }
  final MapEntry(key: (one, many), value: count) = counts.entries.reduce(
    (a, b) => b.value > a.value ? b : a,
  );
  final found = own.length == 1
      ? '1 release found, and it $one.'
      : '${own.length} releases found, none picked: '
            '${count == own.length ? 'all' : count} ${count == 1 ? one : many}.';
  return Diagnosis(
    found,
    fixes: [Fix.choose, if (_ofProfile.contains(one)) Fix.quality],
    episode: episode,
  );
}
