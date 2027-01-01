/// What text shared from another app names: a film or show by its IMDb or TMDB
/// id, or else words to search for.
typedef SharedLink = ({String? imdb, int? tmdb, bool isMovie, String words});

SharedLink parseShared(String text) {
  final imdb = RegExp(r'\btt\d{7,10}\b').firstMatch(text)?.group(0);
  final tmdb = RegExp(r'themoviedb\.org/(movie|tv)/(\d+)').firstMatch(text);
  // A page or video title, without what sites and uploaders add to it.
  var words = text
      .replaceAll(RegExp(r'https?://\S+'), ' ')
      .split('\n')
      .map((line) => line.trim())
      .firstWhere((line) => line.isNotEmpty, orElse: () => '');
  words = words
      .replaceFirst(RegExp(r'^Watch\s+'), '')
      .replaceFirst(RegExp(r'\s+on YouTube$'), '')
      .replaceAll(RegExp('["“”]'), '')
      .split(
        RegExp(
          r'\s*(\||\(|\[|(-\s*)?((official|final)\s+)?(teaser|trailer)\b|'
          r' - YouTube| - Wikipedia)',
          caseSensitive: false,
        ),
      )
      .first
      .trim();
  return (
    imdb: imdb,
    tmdb: tmdb == null ? null : int.parse(tmdb.group(2)!),
    isMovie: tmdb?.group(1) != 'tv',
    words: words.length > 80 ? words.substring(0, 80).trim() : words,
  );
}
