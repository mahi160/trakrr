import 'package:flutter_test/flutter_test.dart';
import 'package:trakrr/alerts.dart';
import 'package:trakrr/data.dart';
import 'package:trakrr/device.dart';
import 'package:trakrr/queue.dart';
import 'package:trakrr/settings.dart';
import 'package:trakrr/shared.dart';

import 'fakes.dart';

void main() {
  late FakeServers servers;
  final on = DateTime.utc(2026, 3, 10, 9);
  final later = DateTime.utc(2026, 3, 10, 12);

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
  );

  setUp(() => servers = FakeServers());

  Map<String, dynamic> imported(
    int episode, {
    String at = '2026-03-10T10:00:00Z',
  }) => {
    'eventType': 'downloadFolderImported',
    'date': at,
    'seriesId': 1,
    'episodeId': episode,
    'series': {'title': 'Some Show'},
    'episode': {
      'seasonNumber': 2,
      'episodeNumber': episode,
      'title': 'Part $episode',
    },
  };

  final film = {
    'eventType': 'downloadFolderImported',
    'date': '2026-03-10T11:00:00Z',
    'movieId': 5,
    'movie': {'title': 'Owned Film'},
  };

  Map<String, dynamic> stuck(String id) => {
    'id': 1,
    'movieId': 5,
    'downloadId': id,
    'title': 'Owned.Film',
    'status': 'completed',
    'trackedDownloadStatus': 'warning',
    'errorMessage': 'No files found',
    'movie': {'title': 'Owned Film'},
  };

  test('what has downloaded is told once', () async {
    servers.sonarrEvents = [imported(3)];
    servers.radarrEvents = [film];
    final first = await findAlerts(
      services(),
      state: {},
      since: on,
      now: later,
    );

    expect(
      [for (final a in first.alerts) (a.title, a.body)],
      [
        ('Some Show', 'S2 • E3 - Part 3 downloaded'),
        ('Owned Film', 'Downloaded'),
      ],
    );
    final again = await findAlerts(
      services(),
      state: first.state,
      since: on,
      now: later,
    );
    expect(again.alerts, isEmpty);
  });

  test('old news, upgrades and a season are not a flood', () async {
    servers.sonarrEvents = [
      // Before notifications were turned on.
      imported(1, at: '2026-03-10T08:00:00Z'),
      imported(2),
      imported(3),
      imported(4),
      {
        'eventType': 'episodeFileDeleted',
        'date': '2026-03-10T10:00:00Z',
        'episodeId': 4,
        'data': {'reason': 'Upgrade'},
      },
    ];
    final found = await findAlerts(
      services(),
      state: {},
      since: on,
      now: later,
    );

    expect(found.alerts.single.body, '2 episodes downloaded');
  });

  test('a first copy upgraded before it was told of is still told', () async {
    servers.sonarrEvents = [
      imported(3, at: '2026-03-10T10:00:00Z'),
      imported(3, at: '2026-03-10T11:00:00Z'),
      {
        'eventType': 'episodeFileDeleted',
        'date': '2026-03-10T11:00:00Z',
        'episodeId': 3,
        'data': {'reason': 'Upgrade'},
      },
    ];
    final found = await findAlerts(
      services(),
      state: {},
      since: on,
      now: later,
    );

    expect(found.alerts.single.title, 'Some Show');
  });

  test('a download is reported when it gets stuck', () async {
    servers.queue = [stuck('old')];
    final first = await findAlerts(
      services(),
      state: {},
      since: on,
      now: later,
    );
    // Stuck before anyone asked to hear of it.
    expect(first.alerts, isEmpty);

    servers.queue = [stuck('new')];
    final found = await findAlerts(
      services(),
      state: first.state,
      since: on,
      now: later,
    );
    expect(found.alerts.single.title, 'Owned Film is stuck');
    expect(found.alerts.single.body, 'No files found');
  });

  test(
    'a server out of reach is looked at again from the same point',
    () async {
      servers.down.add('home');
      final state = {
        'Sonarr|home:8989': {'since': '2026-03-10T09:30:00.000Z', 'stuck': []},
      };
      final found = await findAlerts(
        services(),
        state: state,
        since: on,
        now: later,
      );

      expect(found.alerts, isEmpty);
      expect(found.state, state);
    },
  );

  test('the background job stays while notifications are on', () async {
    final jobs = <bool>[];
    await runQueueJob(
      AddQueue(MemoryQueueStore()),
      send: () async => [],
      notify: (_) async {},
      alerts: () async => true,
      watch: (waiting) async => jobs.add(waiting),
    );
    expect(jobs, isEmpty);
  });

  test('what a shared link or title names', () {
    final imdb = parseShared(
      'Check out this title on IMDb: https://www.imdb.com/title/tt0000060/?s=1',
    );
    expect(imdb.imdb, 'tt0000060');

    final show = parseShared('https://www.themoviedb.org/tv/95396-severance');
    expect((show.tmdb, show.isMovie), (95396, false));
    expect(parseShared('https://themoviedb.org/movie/50').isMovie, isTrue);

    final video = parseShared(
      'Watch "Dune: Part Two | Official Trailer 3" on YouTube\n'
      'https://youtu.be/x',
    );
    expect((video.imdb, video.words), (null, 'Dune: Part Two'));
    expect(parseShared('Sinners (2025) - Official Trailer').words, 'Sinners');
    expect(parseShared('https://youtu.be/x').words, '');
  });
}
