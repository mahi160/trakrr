import 'api.dart';

/// A subtitle language a title has or lacks, as Bazarr puts it.
class Subtitle {
  Subtitle(this.raw);

  final Map<dynamic, dynamic> raw;

  String get code => raw['code2'] as String? ?? '';
  bool get forced => raw['forced'] == true;
  bool get hearing => raw['hi'] == true;

  /// "English", "English (forced)" or "English (SDH)".
  String get label => [
    raw['name'] as String? ?? code,
    if (forced) '(forced)',
    if (hearing) '(SDH)',
  ].join(' ');
}

/// What a movie or episode has, and what its language profile still wants.
typedef Subtitles = ({List<Subtitle> here, List<Subtitle> missing});

/// A subtitle a provider offers.
class SubtitleOffer {
  SubtitleOffer(this.raw);

  final Map<String, dynamic> raw;

  bool _flag(String key) => '${raw[key]}'.toLowerCase() == 'true';

  String get title {
    final releases = raw['release_info'];
    final first = releases is List ? releases.firstOrNull : null;
    return '${first ?? raw['provider'] ?? 'Subtitle'}';
  }

  String get detail => [
    '${raw['language'] ?? ''}'.toUpperCase(),
    if (_flag('forced')) 'forced',
    if (_flag('hearing_impaired')) 'SDH',
    if (raw['score'] case final score?) '$score% match',
    '${raw['provider'] ?? ''}',
  ].where((part) => part.isNotEmpty).join(' • ');

  /// What Bazarr wants back to download this one.
  Map<String, String> get choice => {
    'hi': _flag('hearing_impaired') ? 'True' : 'False',
    'forced': _flag('forced') ? 'True' : 'False',
    'original_format': _flag('original_format') ? 'True' : 'False',
    'provider': '${raw['provider']}',
    'subtitle': '${raw['subtitle']}',
  };
}

/// Client for Bazarr. Movies and episodes go by their Radarr and Sonarr ids.
class Bazarr extends Server {
  Bazarr({
    required super.urls,
    required this.apiKey,
    required super.client,
    super.now,
  }) : super(name: 'Bazarr');

  final String apiKey;

  bool get configured => urls.isNotEmpty && apiKey.isNotEmpty;

  @override
  Map<String, String> get credentials => {'X-API-KEY': apiKey};
  @override
  String get root => 'api/';
  @override
  String get probePath => 'api/system/ping';
  @override
  bool isProbeAnswer(Object? json) => json is Map && json['status'] == 'OK';
  @override
  String get rejected => 'Bazarr rejected the API key.';

  /// Checks the address and the key.
  Future<void> test() async {
    if (!configured) throw ApiException('Enter an address and API key.');
    final status = await get('system/status');
    if (status case {'data': {'bazarr_version': _}}) return;
    throw WrongServerException(name);
  }

  static List<Map> _data(Object? json) =>
      ((json as Map)['data'] as List).cast<Map>();

  static Subtitles _subtitles(Map item) {
    List<Subtitle> of(String key) => [
      for (final raw in item[key] as List? ?? const []) Subtitle(raw as Map),
    ];
    return (here: of('subtitles'), missing: of('missing_subtitles'));
  }

  /// Null when Bazarr does not know the movie yet.
  Future<Subtitles?> movie(int radarrId) async {
    final found = _data(await get('movies', {'radarrid[]': '$radarrId'}));
    return found.isEmpty ? null : _subtitles(found.first);
  }

  /// By Sonarr's episode id.
  Future<Map<int, Subtitles>> episodes(int seriesId) async => {
    for (final e in _data(await get('episodes', {'seriesid[]': '$seriesId'})))
      if (e['sonarrEpisodeId'] case final int id) id: _subtitles(e),
  };

  // Bazarr queues all of these and answers before they are done. What they
  // need goes in the body: a subtitle's id is too long for an address.

  Future<void> _ask(String method, String path, Map<String, String> body) =>
      change(method, path, body: body);

  /// Looks for everything missing of a movie.
  Future<void> findForMovie(int radarrId) => _ask('PATCH', 'movies', {
    'radarrid': '$radarrId',
    'action': 'search-missing',
  });

  /// Looks for everything missing of a show.
  Future<void> findForShow(int seriesId) => _ask('PATCH', 'series', {
    'seriesid': '$seriesId',
    'action': 'search-missing',
  });

  /// Looks for one language of one episode.
  Future<void> findForEpisode(int seriesId, int episodeId, Subtitle wanted) =>
      _ask('PATCH', 'episodes/subtitles', {
        'seriesid': '$seriesId',
        'episodeid': '$episodeId',
        'language': wanted.code,
        'forced': wanted.forced ? 'True' : 'False',
        'hi': wanted.hearing ? 'True' : 'False',
      });

  /// Asks every provider, which takes a while.
  Future<List<SubtitleOffer>> offers({int? movie, int? episode}) async {
    final json = await get(
      movie != null ? 'providers/movies' : 'providers/episodes',
      movie != null ? {'radarrid': '$movie'} : {'episodeid': '$episode'},
      const Duration(minutes: 2),
    );
    return [
      for (final raw in _data(json)) SubtitleOffer(raw.cast<String, dynamic>()),
    ];
  }

  /// Downloads the one picked, for a movie or for [episode] of [series].
  Future<void> take(
    SubtitleOffer offer, {
    int? movie,
    int? series,
    int? episode,
  }) =>
      _ask('POST', movie != null ? 'providers/movies' : 'providers/episodes', {
        if (movie != null) 'radarrid': '$movie',
        if (movie == null) ...{'seriesid': '$series', 'episodeid': '$episode'},
        ...offer.choice,
      });
}
