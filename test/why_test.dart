import 'package:flutter_test/flutter_test.dart';
import 'package:trakrr/alerts.dart';
import 'package:trakrr/data.dart';
import 'package:trakrr/forecast.dart';
import 'package:trakrr/jellyfin.dart';
import 'package:trakrr/media.dart';
import 'package:trakrr/models.dart';
import 'package:trakrr/queue.dart';
import 'package:trakrr/settings.dart';
import 'package:trakrr/tonight.dart';
import 'package:trakrr/why.dart';

import 'fakes.dart';

void main() {
  late FakeServers servers;

  Services services() => Services(
    Settings({
      'sonarrUrl': 'home:8989',
      'sonarrKey': 's',
      'radarrUrl': 'home:7878',
      'radarrKey': 'r',
    }),
    servers.client,
    store: MemoryStore(),
    queue: AddQueue(MemoryQueueStore()),
    now: () => DateTime(2026, 3, 10, 9),
  );

  Media film([Map<String, dynamic> extra = const {}]) => Media({
    'id': 5,
    'title': 'Owned Film',
    'monitored': true,
    'hasFile': false,
    'isAvailable': true,
    ...extra,
  }, isMovie: true);

  final show = Media({
    'id': 7,
    'title': 'Some Show',
    'monitored': true,
  }, isMovie: false);

  Map<String, dynamic> episode(
    int number, {
    bool file = false,
    bool monitored = true,
    String aired = '2026-03-01T20:00:00Z',
  }) => {
    'id': number,
    'seasonNumber': 1,
    'episodeNumber': number,
    'hasFile': file,
    'monitored': monitored,
    'airDateUtc': aired,
  };

  setUp(() => servers = FakeServers());

  test('a film not monitored, or not out yet, says so', () async {
    final off = await findWhy(services(), film({'monitored': false}));
    expect(off!.fixes, [Fix.monitor]);

    final early = await findWhy(
      services(),
      film({
        'isAvailable': false,
        'inCinemas': '2026-03-01T00:00:00Z',
        'digitalRelease': '2026-04-12T00:00:00Z',
      }),
    );
    expect(
      early!.reason,
      'Not out at home yet. The digital release is on 12 Apr 2026.',
    );
    expect(early.fixes, isEmpty);
  });

  test('nothing to explain when it is here or on its way', () async {
    expect(await findWhy(services(), film({'hasFile': true})), isNull);
    servers.queue = [
      {'id': 1, 'movieId': 5, 'downloadId': 'a', 'status': 'downloading'},
    ];
    expect(await findWhy(services(), film()), isNull);
  });

  test('a problem that stops everything comes before the indexers', () async {
    servers.health = [
      {'type': 'warning', 'message': 'Indexers unavailable: One'},
      {'type': 'error', 'message': 'All download clients are unavailable'},
    ];
    final found = await findWhy(services(), film());
    expect(
      found!.reason,
      'Radarr cannot get it: '
      'All download clients are unavailable',
    );
  });

  test('a failed download is told, otherwise the indexers are asked', () async {
    var found = await findWhy(services(), film());
    expect(found!.fixes, [Fix.search]);

    servers.titleHistory = [
      {'eventType': 'grabbed', 'date': '2026-03-08T00:00:00Z'},
      {
        'eventType': 'downloadFailed',
        'date': '2026-03-09T00:00:00Z',
        'data': {'message': 'Missing articles'},
      },
    ];
    found = await findWhy(services(), film());
    expect(found!.reason, 'The last download failed: Missing articles');
  });

  test('the newest aired monitored episode of a show is explained', () async {
    servers.episodeFiles = [
      episode(1),
      episode(2),
      episode(3, file: true),
      episode(4, aired: '2026-04-01T20:00:00Z'),
    ];
    final found = await findWhy(services(), show);
    expect(found!.episode, (id: 2, what: 'S1 • E2', more: 1));

    servers.episodeFiles = [episode(1, monitored: false)];
    final off = await findWhy(services(), show);
    expect(off!.fixes, [Fix.monitor]);
    expect(off.unmonitored, [1]);
  });

  Offer offer(List<String> rejections) =>
      Offer({'title': 'x', 'rejections': rejections});

  test('why every release was turned down, in one sentence', () {
    const big = '4 GB is larger than maximum allowed 2 GB';
    final all = summarise([
      offer([big]),
      offer([big, 'Not enough seeders: 0. Minimum seeders: 1']),
      offer(['Unknown Movie. Unable to identify']),
    ], server: 'Radarr');
    expect(all.reason, '2 releases found, none picked: all are too big.');
    expect(all.fixes, [Fix.choose, Fix.quality]);

    final one = summarise([
      offer(['Something new']),
    ], server: 'Radarr');
    expect(
      one.reason,
      '1 release found, and it was turned down: Something new.',
    );
    expect(one.fixes, [Fix.choose]);

    expect(
      summarise([], server: 'Radarr').reason,
      'No indexer has it yet. Radarr keeps looking.',
    );
    final there = summarise([
      offer([big]),
      offer([]),
    ], server: 'Radarr');
    expect(there.fixes, [Fix.download, Fix.choose]);
  });
  test('a film out for a day and not here is told once, with why', () async {
    servers.movies
      ..clear()
      ..add({
        'id': 5,
        'tmdbId': 50,
        'title': 'Owned Film',
        'monitored': true,
        'hasFile': false,
        'isAvailable': true,
        'added': '2026-03-05T00:00:00Z',
      });
    final since = DateTime.utc(2026, 3);
    final now = DateTime.utc(2026, 3, 10);
    final first = await findAlerts(
      services(),
      state: {},
      since: since,
      now: now,
    );
    final alert = first.alerts.single;
    expect(alert.title, 'Owned Film is not here yet');
    expect(alert.body, 'No indexer has it yet. Radarr keeps looking.');
    final target = titleToOpen(alert.open)!;
    expect((target.isMovie, target.id, target.tmdbId), (true, 5, 50));

    final again = await findAlerts(
      services(),
      state: first.state,
      since: since,
      now: now,
    );
    expect(again.alerts, isEmpty);
    expect(titleToOpen(openActivity), isNull);
  });

  JellyItem item(
    String id,
    int minutes, {
    String type = 'Movie',
    bool played = false,
    double percent = 0,
  }) => JellyItem({
    'Id': id,
    'Type': type,
    'RunTimeTicks': minutes * 600000000,
    'UserData': {'Played': played, 'PlayedPercentage': percent},
  });

  test('tonight offers what fits, starting with what was begun', () {
    final picks = tonight(
      resume: [item('half', 120, percent: 50)],
      nextUp: [item('next', 45, type: 'Episode')],
      all: [
        item('half', 120, percent: 50),
        item('short', 50),
        item('long', 180),
        item('seen', 40, played: true),
        item('show', 30, type: 'Series'),
      ],
      within: const Duration(minutes: 65),
    );
    expect([for (final p in picks) p.item.id], ['half', 'short', 'next']);
    expect(picks.first.left, const Duration(minutes: 60));
  });

  test('a disk is forecast from what its folders gained', () {
    Map<String, dynamic> event(
      String type,
      String path,
      int gb, [
      int id = 1,
    ]) => {
      'eventType': type,
      'movieId': id,
      'sourceTitle': path,
      'data': {'importedPath': path, 'size': '${gb << 30}'},
    };
    final growth = grown(
      [
        event('downloadFolderImported', '/data/tv/a.mkv', 40),
        event('downloadFolderImported', '/data/tv/a.mkv', 40),
        event('episodeFileDeleted', '/data/tv/old.mkv', 10),
        event('downloadFolderImported', '/other/b.mkv', 99, 2),
        event('grabbed', '/data/tv/c.mkv', 5),
        {...event('movieFileDeleted', '', 4), 'sourceTitle': 'Old.mkv'},
      ],
      ['/data/tv'],
    );
    expect(growth, 26 << 30);
    expect(
      fullIn(21 << 30, growth),
      'Full in about 3 weeks, going by the last 30 days.',
    );
    expect(fullIn(1000 << 30, growth), isNull);
    expect(fullIn(21 << 30, -growth), isNull);
  });
}
