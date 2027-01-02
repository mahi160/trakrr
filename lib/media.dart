const monthNames = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// A calendar day with its year, such as "15 Feb 2026".
String dateLabel(DateTime day) =>
    '${day.day} ${monthNames[day.month - 1]} ${day.year}';

/// What a server's "d.hh:mm:ss" left comes to; null when there is none.
String? timeLeft(String time) {
  final match = RegExp(r'^(?:(\d+)\.)?(\d+):(\d+):(\d+)').firstMatch(time);
  if (match == null) return null;
  final [days, hours, minutes, seconds] = [
    for (var i = 1; i <= 4; i++) int.parse(match[i] ?? '0'),
  ];
  if (days > 0) return '$days d $hours h left';
  if (hours > 0) return '$hours h $minutes min left';
  if (minutes > 0) return '$minutes min left';
  return seconds > 0 ? 'under a minute left' : null;
}

String formatSize(int bytes) {
  if (bytes >= 1 << 40) {
    return '${(bytes / (1 << 40)).toStringAsFixed(1)} TB';
  }
  if (bytes >= 1 << 30) return '${(bytes / (1 << 30)).toStringAsFixed(1)} GB';
  return '${(bytes / (1 << 20)).round()} MB';
}

/// How a title stands: it is here, on its way, wanted, or nothing to do.
enum Tone { good, busy, wanted, quiet }

/// A title's place in the library, in words.
typedef Status = ({String label, Tone tone});

/// A movie or show. [raw] is Radarr/Sonarr's own object, kept whole because
/// adding a title means posting that same object back.
class Media {
  Media(this.raw, {required this.isMovie, this.partial = false});

  /// What a TMDB list says about a title: not yet the server's object.
  factory Media.fromTmdb(
    Map<String, dynamic> item, {
    required bool isMovie,
  }) => Media(
    {
      'tmdbId': item['id'],
      'title': item[isMovie ? 'title' : 'name'],
      'year': int.tryParse(
        '${item[isMovie ? 'release_date' : 'first_air_date']}'.split('-').first,
      ),
      'overview': item['overview'],
      if (item['poster_path'] != null)
        'remotePoster': 'https://image.tmdb.org/t/p/w342${item['poster_path']}',
      if (item['backdrop_path'] != null)
        'remoteFanart':
            'https://image.tmdb.org/t/p/w1280${item['backdrop_path']}',
    },
    isMovie: isMovie,
    partial: true,
  );

  final Map<String, dynamic> raw;
  final bool isMovie;

  /// From a discovery list: must be looked up before it can be shown or added.
  final bool partial;

  int get id => raw['id'] as int? ?? 0;
  bool get inLibrary => id > 0;
  int get tmdbId => raw['tmdbId'] as int? ?? 0;
  int get tvdbId => raw['tvdbId'] as int? ?? 0;
  String get title => raw['title'] as String? ?? 'Untitled';
  String get overview => raw['overview'] as String? ?? '';
  bool get monitored => raw['monitored'] == true;
  int? get qualityProfileId => raw['qualityProfileId'] as int?;
  String? get path => _text('path');

  // Parsed once: library sorting reads these for every comparison.
  late final DateTime added =
      DateTime.tryParse(raw['added'] as String? ?? '') ?? DateTime(0);

  /// When its file arrived, or for a show or a title without one, when it was
  /// added to the server.
  late final DateTime arrived =
      DateTime.tryParse(
        (raw['movieFile'] as Map?)?['dateAdded'] as String? ?? '',
      ) ??
      added;
  late final String sortName = title.toLowerCase();

  /// The same film or show, whichever list it came from.
  bool isSameAs(Media other) {
    if (isMovie != other.isMovie) return false;
    if (inLibrary && other.inLibrary) return id == other.id;
    if (isMovie || tvdbId == 0 || other.tvdbId == 0) {
      return tmdbId != 0 && tmdbId == other.tmdbId;
    }
    return tvdbId == other.tvdbId;
  }

  int? get year {
    final year = raw['year'] as int? ?? 0;
    return year > 0 ? year : null;
  }

  String? _text(String key) {
    final value = raw[key] as String? ?? '';
    return value.isEmpty ? null : value;
  }

  String? get imdbId => _text('imdbId');
  String? get trailerId => _text('youTubeTrailerId');
  String? get byline => _text(isMovie ? 'studio' : 'network');

  String? _image(String type) {
    for (final image in raw['images'] as List? ?? const []) {
      if (image['coverType'] == type && image['remoteUrl'] != null) {
        return image['remoteUrl'] as String;
      }
    }
    return null;
  }

  String? get poster => _image('poster') ?? _text('remotePoster');

  /// The wide picture; null when there is none.
  String? get wide => _image('fanart') ?? _text('remoteFanart');
  String? get fanart => wide ?? poster;

  String? get runtime {
    final minutes = raw['runtime'] as int? ?? 0;
    if (minutes <= 0) return null;
    final hours = minutes ~/ 60;
    return hours == 0 ? '${minutes}m' : '${hours}h ${minutes % 60}m';
  }

  Map? get _stats => raw['statistics'] as Map?;

  String? get _episodes {
    final count = _stats?['episodeCount'] as int? ?? 0;
    return count > 0 ? '$count eps' : null;
  }

  /// The line under a poster.
  String get meta => [?year, ?(isMovie ? runtime : _episodes)].join(' • ');

  /// The line under the name on the title page, such as "Movie, 2024, 2h 46m".
  String get kind => [
    if (isMovie) ...[
      'Movie',
      ?year,
      ?runtime,
    ] else ...[
      year == null ? 'Series' : 'Series from $year',
      ?byline,
    ],
    // Being released is the usual thing, and goes without saying.
    if (releaseStatus case final status?
        when status != 'Released' && status != 'Continuing')
      status.toLowerCase(),
  ].join(', ');

  String? get releaseStatus => switch (raw['status']) {
    'released' => 'Released',
    'inCinemas' => 'In cinemas',
    'announced' => 'Announced',
    'continuing' => 'Continuing',
    'ended' => 'Ended',
    'upcoming' => 'Upcoming',
    _ => null,
  };

  List<({String source, String value})> get ratings {
    final ratings = raw['ratings'] as Map? ?? const {};
    num positive(Object? v) => v is num && v > 0 ? v : 0;
    if (!isMovie) {
      final value = positive(ratings['value']);
      return [
        if (value > 0) (source: 'Rating', value: value.toStringAsFixed(1)),
      ];
    }
    final imdb = positive(ratings['imdb']?['value']);
    final tmdb = positive(ratings['tmdb']?['value']);
    final rotten = positive(ratings['rottenTomatoes']?['value']);
    final trakt = positive(ratings['trakt']?['value']);
    return [
      if (imdb > 0) (source: 'IMDb', value: imdb.toStringAsFixed(1)),
      if (tmdb > 0) (source: 'TMDB', value: '${(tmdb * 10).round()}%'),
      if (rotten > 0) (source: 'Rotten', value: '${rotten.round()}%'),
      if (trakt > 0) (source: 'Trakt', value: '${(trakt * 10).round()}%'),
    ];
  }

  /// The ratings beside a title's name: the first, and Rotten Tomatoes'.
  List<({String source, String value})> get headlineRatings => [
    for (final (i, r) in ratings.indexed)
      if (i == 0 || r.source == 'Rotten') r,
  ];

  int get sizeOnDisk =>
      (raw['sizeOnDisk'] ?? _stats?['sizeOnDisk']) as int? ?? 0;

  /// Regular seasons first to last, specials at the end.
  /// Whether [season] is specials nobody asked for: not monitored, and none
  /// here or counted as expected.
  static bool isIdleSpecials(Map<String, dynamic> season) {
    final stats = season['statistics'] as Map? ?? const {};
    return season['seasonNumber'] == 0 &&
        season['monitored'] != true &&
        (stats['episodeFileCount'] as int? ?? 0) == 0 &&
        (stats['episodeCount'] as int? ?? 0) == 0;
  }

  List<Map<String, dynamic>> get seasons {
    final all = (raw['seasons'] as List? ?? const [])
        .cast<Map<String, dynamic>>()
        .toList();
    int order(Map<String, dynamic> s) =>
        s['seasonNumber'] == 0 ? 1 << 20 : s['seasonNumber'] as int;
    return all..sort((a, b) => order(a).compareTo(order(b)));
  }

  /// Label and value pairs about a movie's file.
  List<String> get fileFacts {
    final file = raw['movieFile'] as Map?;
    if (file == null) return const [];
    final info = file['mediaInfo'] as Map? ?? const {};
    String? text(Object? v) => v == null || '$v'.isEmpty ? null : '$v';
    final audio = [
      ?text(info['audioCodec']),
      ?text(info['audioChannels']),
    ].join(' ');
    return [
      ?text(file['quality']?['quality']?['name']),
      if (file['size'] is int) formatSize(file['size'] as int),
      ?text(info['resolution']),
      ?text(info['videoCodec']),
      ?text(info['videoDynamicRangeType']),
      if (audio.isNotEmpty) audio,
      if (text(info['audioLanguages']) case final l?) 'Audio: $l',
      if (text(info['subtitles']) case final s?) 'Subtitles: $s',
    ];
  }

  /// The server's calendar day, which is not an instant to convert.
  String? _date(String key) {
    final value = _text(key) ?? '';
    if (value.length < 10) return null;
    final day = DateTime.tryParse(value.substring(0, 10));
    return day == null ? null : dateLabel(day);
  }

  /// Rows for the "About" table. [when] words an instant in local time.
  List<(String, String)> about() => [
    if (raw['originalLanguage']?['name'] case final String v) ('Language', v),
    if ((raw['genres'] as List? ?? const []).isNotEmpty)
      ('Genres', (raw['genres'] as List).join(', ')),
    if (_text('certification') case final v?) ('Certificate', v),
    // A movie's byline is its studio; a show's is beside its name.
    if (isMovie)
      if (byline case final v?) ('Studio', v),
    // Those beside the name are not repeated.
    if (ratings.length > headlineRatings.length)
      (
        'Ratings',
        [
          for (final r in ratings)
            if (!headlineRatings.contains(r)) '${r.source} ${r.value}',
        ].join(' • '),
      ),
    if (_date('inCinemas') case final v?) ('In cinemas', v),
    if (_date('digitalRelease') case final v?) ('Digital', v),
    if (_date('physicalRelease') case final v?) ('Disc', v),
    if (_date('firstAired') case final v?) ('First aired', v),
    if (inLibrary) ...[
      if (added.year > 1) ('Added', dateLabel(added.toLocal())),
      if (sizeOnDisk > 0) ('Size on disk', formatSize(sizeOnDisk)),
      if (path case final v?) ('Folder', v),
    ],
  ];

  /// When the next episode airs, as Sonarr has it.
  DateTime? get nextAiring =>
      DateTime.tryParse(_text('nextAiring') ?? '')?.toLocal();

  /// A movie's next release from [today] on, and what kind it is.
  ({DateTime day, String kind})? nextRelease(DateTime today) {
    ({DateTime day, String kind})? next;
    const kinds = {
      'inCinemas': 'In cinemas',
      'digitalRelease': 'Digital release',
      'physicalRelease': 'Disc release',
    };
    for (final MapEntry(:key, value: kind) in kinds.entries) {
      // Release dates are calendar days; zones would shift them.
      final text = _text(key);
      if (text == null || text.length < 10) continue;
      final day = DateTime.tryParse(text.substring(0, 10));
      if (day == null || day.isBefore(today)) continue;
      if (next == null || day.isBefore(next.day)) next = (day: day, kind: kind);
    }
    return next;
  }

  /// The day a past release of [key] was; null if it is yet to come.
  DateTime? _released(String key, DateTime today) {
    final text = _text(key) ?? '';
    if (text.length < 10) return null;
    final day = DateTime.tryParse(text.substring(0, 10));
    return day != null && day.isBefore(today) ? day : null;
  }

  /// Since when a movie could be had at home, else been in cinemas.
  ({DateTime day, String kind})? lastRelease(DateTime today) {
    final home = [
      ?_released('digitalRelease', today),
      ?_released('physicalRelease', today),
    ]..sort();
    if (home.isNotEmpty) return (day: home.first, kind: 'Out at home since');
    final cinemas = _released('inCinemas', today);
    return cinemas == null ? null : (day: cinemas, kind: 'In cinemas since');
  }

  bool get downloaded {
    if (isMovie) return raw['hasFile'] == true;
    final total = _stats?['episodeCount'] as int? ?? 0;
    final have = _stats?['episodeFileCount'] as int? ?? 0;
    return have > 0 && have >= total;
  }

  /// Whether any of it is on disk. A show sent without counts may have.
  bool get hasFiles =>
      downloaded ||
      sizeOnDisk > 0 ||
      (!isMovie &&
          (_stats == null || (_stats!['episodeFileCount'] as int? ?? 0) > 0));

  bool get missing => monitored && wantsDownload;

  /// Whether some of it is out, not here, and could be looked for.
  bool get wantsDownload {
    if (!inLibrary || downloaded) return false;
    if (isMovie) return raw['isAvailable'] != false;
    return (_stats?['episodeCount'] as int? ?? 0) > 0;
  }

  /// Where a library title stands. Null when it is not in the library.
  Status? get state {
    if (!inLibrary) return null;
    const downloaded = (label: 'Downloaded', tone: Tone.good);
    const unmonitored = (label: 'Not monitored', tone: Tone.quiet);
    const unreleased = (label: 'Not released', tone: Tone.quiet);
    const missing = (label: 'Missing', tone: Tone.wanted);
    if (isMovie) {
      if (this.downloaded) return downloaded;
      if (!monitored) return unmonitored;
      return raw['isAvailable'] == false ? unreleased : missing;
    }
    final stats = _stats;
    // Sonarr's calendar sends shows without counts.
    if (stats == null) return (label: 'In library', tone: Tone.good);
    final total = stats['episodeCount'] as int? ?? 0;
    final have = stats['episodeFileCount'] as int? ?? 0;
    if (this.downloaded) return downloaded;
    if (total == 0) return monitored ? unreleased : unmonitored;
    if (have == 0) return monitored ? missing : unmonitored;
    return (
      label: '$have of $total episodes',
      tone: monitored ? Tone.wanted : Tone.quiet,
    );
  }
}
