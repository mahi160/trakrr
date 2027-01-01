import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/io_client.dart';
import 'package:path_provider/path_provider.dart';
import 'package:workmanager/workmanager.dart';

import 'data.dart';
import 'diagnostics.dart';
import 'queue.dart';
import 'settings.dart';
import 'store.dart';
import 'alerts.dart';

/// What the app asks of the phone beyond drawing screens.
abstract class Device {
  /// Keeps checking in the background, while titles wait to be added or
  /// notifications are on.
  Future<void> watchQueue(bool waiting);

  /// False if the user will not be notified.
  Future<bool> askToNotify();

  /// Calls [handle] with text another app shared, including what started this
  /// one.
  void onShared(void Function(String text) handle);

  /// Calls [handle] with what a tapped notification should open, including the
  /// one that started the app.
  void onNotification(void Function(String open) handle);

  /// Releases for the home screen widget, as JSON.
  Future<void> upcoming(String json);
}

/// An address left behind by a change of network fails soon, not in 30 seconds.
IOClient newClient() =>
    IOClient(HttpClient()..connectionTimeout = const Duration(seconds: 8));

Future<FileQueueStore> queueStore() async => FileQueueStore(
  Directory('${(await getApplicationSupportDirectory()).path}/queue'),
);

const _job = 'queue';

const _initialization = InitializationSettings(
  android: AndroidInitializationSettings('ic_stat'),
);

class AndroidDevice implements Device {
  static const _widget = MethodChannel('trakrr/widget');
  static const _share = MethodChannel('trakrr/share');

  @override
  void onNotification(void Function(String open) handle) {
    Future<void> listen() async {
      try {
        void take(NotificationResponse? response) {
          final open = response?.payload;
          if (open != null && open.isNotEmpty) handle(open);
        }

        final notifications = FlutterLocalNotificationsPlugin();
        await notifications.initialize(
          settings: _initialization,
          onDidReceiveNotificationResponse: take,
        );
        final launch = await notifications.getNotificationAppLaunchDetails();
        if (launch?.didNotificationLaunchApp ?? false) {
          take(launch!.notificationResponse);
        }
      } catch (e) {
        diagnose('notification tap', e);
      }
    }

    listen();
  }

  @override
  void onShared(void Function(String text) handle) {
    Future<void> take() async {
      try {
        final text = await _share.invokeMethod<String>('take');
        if (text != null) handle(text);
      } catch (e) {
        diagnose('shared text', e);
      }
    }

    _share.setMethodCallHandler((_) => take());
    take();
  }

  @override
  Future<void> watchQueue(bool waiting) async {
    await Workmanager().initialize(backgroundQueue);
    if (!waiting) return Workmanager().cancelByUniqueName(_job);
    await Workmanager().registerPeriodicTask(
      _job,
      _job,
      // Android's shortest.
      frequency: const Duration(minutes: 15),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  }

  @override
  Future<bool> askToNotify() async {
    final allowed = await FlutterLocalNotificationsPlugin()
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
    // Android before 13 has nothing to ask.
    return allowed ?? true;
  }

  @override
  Future<void> upcoming(String json) async {
    // Read by UpcomingWidget.kt.
    final folder = await getApplicationSupportDirectory();
    // Renamed into place: the widget must never read half a list.
    final part = File('${folder.path}/upcoming.json.part');
    await part.writeAsString(json, flush: true);
    await part.rename('${folder.path}/upcoming.json');
    await _widget.invokeMethod<void>('refresh');
  }
}

/// Runs without the app: sends the queue and says what happened.
@pragma('vm:entry-point')
void backgroundQueue() => Workmanager().executeTask((_, _) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  final queue = AddQueue(await queueStore());
  await runQueueJob(
    queue,
    send: () async {
      final client = newClient();
      try {
        return await queue.send(
          Services(
            await Settings.load(),
            client,
            store: FileStore(await getApplicationCacheDirectory()),
            queue: queue,
          ),
        );
      } finally {
        client.close();
      }
    },
    notify: _notify,
    alerts: () => _checkAlerts(queue),
    watch: (waiting) => waiting
        ? AndroidDevice().watchQueue(true)
        : Workmanager().cancelByUniqueName(_job),
  );
  return true;
});

/// One run of the background task, ending the job when nothing is left and
/// [alerts] says nothing is to be watched for.
Future<void> runQueueJob(
  AddQueue queue, {
  required Future<List<Sent>> Function() send,
  required Future<void> Function(List<Sent> sent) notify,
  required Future<void> Function(bool waiting) watch,
  Future<bool> Function()? alerts,
}) async {
  await queue.load();
  if (queue.pending) {
    final sent = await send();
    try {
      await notify(sent);
    } catch (e) {
      // Added all the same.
      diagnose('notification', e);
    }
    await queue.load();
  }
  final watching = await alerts?.call() ?? false;
  if (watching || queue.pending || queue.failure != null) return;
  await watch(false);
  // The app may have queued a title meanwhile.
  await queue.load();
  if (queue.pending) await watch(true);
}

/// Tells of what has happened on the servers, if notifications are on. True to
/// keep looking.
Future<bool> _checkAlerts(AddQueue queue) async {
  try {
    final settings = await Settings.load();
    final since = DateTime.tryParse(settings['notify']);
    if (since == null) return false;
    final store = FileStore(await getApplicationSupportDirectory());
    final saved = await store.read('alerts', 'state');
    final client = newClient();
    try {
      final (:alerts, :state) = await findAlerts(
        Services(
          settings,
          client,
          store: FileStore(await getApplicationCacheDirectory()),
          queue: queue,
        ),
        state: saved == null
            ? {}
            : jsonDecode(utf8.decode(saved.bytes)) as Map<String, dynamic>,
        since: since,
        now: DateTime.now(),
      );
      await _show([
        for (final a in alerts)
          (id: a.id, title: a.title, body: a.body, open: a.open),
      ], 'Downloads');
      await store.write('alerts', 'state', utf8.encode(jsonEncode(state)));
    } finally {
      client.close();
    }
  } catch (e) {
    // Tried again at the next run.
    diagnose('alerts', e);
  }
  return true;
}

Future<void> _notify(List<Sent> sent) => _show([
  for (final (:title, :error) in sent)
    (
      id: title.name,
      open: error == null ? _openAdded(title) : '',
      title: error == null
          ? 'Added ${title.title}'
          : 'Could not add ${title.title}',
      body: error,
    ),
], 'Added titles');

String _openAdded(Waiting title) => openTitle(
  isMovie: title.isMovie,
  tmdbId: title.raw['tmdbId'] as int? ?? 0,
  tvdbId: title.raw['tvdbId'] as int? ?? 0,
);

Future<void> _show(
  List<({String id, String title, String? body, String open})> messages,
  String channel,
) async {
  if (messages.isEmpty) return;
  final notifications = FlutterLocalNotificationsPlugin();
  await notifications.initialize(settings: _initialization);
  for (final (:id, :title, :body, :open) in messages) {
    await notifications.show(
      id: id.hashCode,
      title: title,
      body: body,
      payload: open,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channel == 'Added titles' ? 'queue' : 'downloads',
          channel,
        ),
      ),
    );
  }
}
