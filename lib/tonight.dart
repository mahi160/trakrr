import 'dart:math';

import 'jellyfin.dart';

/// Something to watch, and how long of it is left.
typedef Pick = ({JellyItem item, Duration left});

/// What could be watched in [within], or at all, best first: what was started,
/// then next episodes and unwatched films taking turns.
List<Pick> tonight({
  required List<JellyItem> resume,
  required List<JellyItem> nextUp,
  required List<JellyItem> all,
  Duration? within,
  Random? random,
}) {
  final seen = <String>{};
  List<Pick> fitting(Iterable<JellyItem> items) => [
    for (final item in items)
      if (seen.add(item.id))
        if (item.runtime * (1 - item.progress) case final left
            when within == null || (left > Duration.zero && left <= within))
          (item: item, left: left),
  ];
  final started = fitting(resume);
  final episodes = fitting(nextUp);
  final films = fitting([
    for (final item in all)
      if (item.isMovie && !item.played) item,
  ])..shuffle(random);
  return [
    ...started,
    for (var i = 0; i < max(episodes.length, films.length); i++) ...[
      if (i < films.length) films[i],
      if (i < episodes.length) episodes[i],
    ],
  ];
}
