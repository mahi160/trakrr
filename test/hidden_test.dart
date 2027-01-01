import 'package:flutter_test/flutter_test.dart';
import 'package:trakrr/hidden.dart';
import 'package:trakrr/jellyfin.dart';
import 'package:trakrr/media.dart';

import 'fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(configure);

  final film = Media.fromTmdb({'id': 50}, isMovie: true);
  WatchIndex jellyfin({required bool played}) => WatchIndex([
    JellyItem({
      'Id': 'film',
      'Type': 'Movie',
      'ProviderIds': {'Tmdb': '50'},
      'UserData': {'Played': played},
    }),
  ]);

  test('watched is remembered after Jellyfin forgets the title', () async {
    await Hidden().saw(jellyfin(played: true));

    final later = Hidden();
    await later.saw(WatchIndex.empty);
    expect(later.has(film), isTrue);
    // Not counted among those marked "Not interested".
    expect(later.count, 0);
  });

  test('marking it unwatched brings it back', () async {
    final hidden = Hidden();
    await hidden.saw(jellyfin(played: true));
    await hidden.saw(jellyfin(played: false));

    expect(hidden.has(film), isFalse);
  });
}
