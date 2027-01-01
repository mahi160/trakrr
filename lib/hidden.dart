import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'diagnostics.dart';
import 'media.dart';

/// Titles the user is not interested in, left out of Trending and Discover.
class Hidden extends ChangeNotifier {
  static const _storage = FlutterSecureStorage();
  static const _key = 'hidden';

  var _titles = <String>{};

  int get count => _titles.length;

  static String _id(Media m) => '${m.isMovie ? 'm' : 's'}${m.tmdbId}';

  bool has(Media m) => m.tmdbId != 0 && _titles.contains(_id(m));

  Future<void> load() async {
    try {
      final saved = await _storage.read(key: _key);
      if (saved == null) return;
      _titles = {...(jsonDecode(saved) as List).cast<String>()};
      notifyListeners();
    } catch (e) {
      // Shown again; nothing is lost that matters.
      diagnose('hidden titles', e);
    }
  }

  Future<void> add(Media m) => _change({..._titles, _id(m)});

  Future<void> remove(Media m) => _change({..._titles}..remove(_id(m)));

  Future<void> clear() => _change({});

  Future<void> _change(Set<String> titles) async {
    _titles = titles;
    notifyListeners();
    try {
      await _storage.write(key: _key, value: jsonEncode([..._titles]));
    } catch (e) {
      // Holds until the app is closed.
      diagnose('hidden titles', e);
    }
  }
}
