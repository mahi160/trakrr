import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'diagnostics.dart';
import 'jellyfin.dart';
import 'media.dart';

/// What is left out of Trending and Discover: titles the user is not interested
/// in, and those watched, kept because Jellyfin forgets what is deleted.
class Hidden extends ChangeNotifier {
  static const _storage = FlutterSecureStorage();

  var _titles = <String>{};
  var _watched = <String>{};
  Future<void>? _loading;

  /// How many the user is not interested in.
  int get count => _titles.length;

  static String _id(Media m) => '${m.isMovie ? 'm' : 's'}${m.tmdbId}';

  bool has(Media m) =>
      m.tmdbId != 0 && _titles.contains(_id(m)) ||
      WatchIndex.keysOfMedia(m).any(_watched.contains);

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    _titles = await _read('hidden');
    _watched = await _read('watched');
    notifyListeners();
  }

  static Future<Set<String>> _read(String key) async {
    try {
      final saved = await _storage.read(key: key);
      if (saved != null) return {...(jsonDecode(saved) as List).cast<String>()};
    } catch (e) {
      // Shown again; nothing is lost that matters.
      diagnose('hidden titles', e);
    }
    return {};
  }

  Future<void> add(Media m) => _change(() => _titles.add(_id(m)));

  Future<void> remove(Media m) => _change(() => _titles.remove(_id(m)));

  Future<void> clear() => _change(() => _titles.clear());

  Future<void> _change(void Function() change) async {
    await load();
    change();
    notifyListeners();
    await _write('hidden', _titles);
  }

  /// Takes note of what [index] says is watched, and of what no longer is.
  Future<void> saw(WatchIndex index) async {
    await load();
    final next = {..._watched};
    for (final item in index.items) {
      final keys = WatchIndex.keysOfItem(item);
      item.played ? next.addAll(keys) : next.removeAll(keys);
    }
    // A second copy of a film may be the watched one.
    for (final item in index.items) {
      if (item.played) next.addAll(WatchIndex.keysOfItem(item));
    }
    if (setEquals(next, _watched)) return;
    _watched = next;
    notifyListeners();
    await _write('watched', next);
  }

  static Future<void> _write(String key, Set<String> values) async {
    try {
      await _storage.write(key: key, value: jsonEncode([...values]));
    } catch (e) {
      // Holds until the app is closed.
      diagnose('hidden titles', e);
    }
  }
}
