import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import '../api.dart';
import '../data.dart';
import '../glass.dart';
import '../jellyfin.dart';
import '../queue.dart';
import '../settings.dart';
import '../store.dart';
import '../theme.dart';
import '../updater.dart';
import 'connect.dart';
import 'onboarding.dart';
import '../device.dart';
import '../diagnostics.dart';
import '../hidden.dart';

/// Settings: a row for each thing to connect, and a page for its details.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.client,
    required this.store,
    required this.queue,
    required this.updater,
    required this.device,
    required this.now,
    required this.hidden,
    required this.accent,
    required this.onSaved,
    required this.onBack,
    required this.section,
  });

  final Settings settings;
  final http.Client client;
  final Store store;
  final AddQueue queue;
  final Updater updater;
  final Device device;
  final DateTime Function() now;
  final Hidden hidden;
  final AccentChoice accent;

  /// Called once [Settings] are stored; [home] leaves this tab.
  final void Function(Settings settings, {bool home}) onSaved;

  /// Leaves Settings.
  final VoidCallback onBack;

  /// Which details are open: a key of [_names], or null for the list. Held
  /// outside, so the phone's Back can close them before leaving Settings.
  final ValueNotifier<String?> section;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final Fields _fields = {
    for (final key in Settings.keys)
      key: TextEditingController(text: widget.settings[key]),
  };

  bool _saving = false;

  static const _names = {
    'sonarr': 'Sonarr',
    'radarr': 'Radarr',
    'jellyfin': 'Jellyfin',
    'bazarr': 'Bazarr',
    'tmdb': 'TMDB',
  };

  @override
  void initState() {
    super.initState();
    widget.section.addListener(_moved);
  }

  /// What was typed and not saved goes when its page does.
  void _moved() {
    FocusManager.instance.primaryFocus?.unfocus();
    for (final key in Settings.keys) {
      _fields[key]!.text = widget.settings[key];
    }
    setState(() {});
  }

  /// Follows changes made elsewhere, keeping what is still being typed.
  @override
  void didUpdateWidget(SettingsScreen old) {
    super.didUpdateWidget(old);
    for (final key in Settings.keys) {
      if (widget.settings[key] != old.settings[key]) {
        _fields[key]!.text = widget.settings[key];
      }
    }
  }

  @override
  void dispose() {
    widget.section.removeListener(_moved);
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  Settings get _current => Settings({
    for (final MapEntry(:key, :value) in _fields.entries)
      key: value.text.trim(),
  });

  Services get _services => Services(
    _current,
    widget.client,
    store: widget.store,
    queue: widget.queue,
    version: widget.updater.version,
  );

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Whether what is saved is enough to use the server.
  bool _saved(String prefix, String secret) =>
      widget.settings['$prefix$secret'].isNotEmpty &&
      (widget.settings['${prefix}Url'].isNotEmpty ||
          widget.settings['${prefix}AltUrl'].isNotEmpty);

  Future<void> _test(String section) async {
    if (addressProblem(_fields, section) case final problem?) {
      return _say(problem);
    }
    final services = _services;
    String result;
    try {
      await (section == 'bazarr'
          ? services.bazarr.test()
          : services.arr(movies: section == 'radarr').test());
      result = '${_names[section]} connected.';
    } catch (e) {
      result = '$e';
    }
    if (mounted) _say(result);
  }

  Future<void> _signOut() async {
    try {
      // The server signed in to, whatever is typed by now.
      await Services(
        widget.settings,
        widget.client,
        store: widget.store,
        queue: widget.queue,
        version: widget.updater.version,
      ).jellyfin.signOut();
    } catch (_) {
      // Forget the sign-in here even if the server cannot be told.
    }
    if (!mounted) return;
    for (final key in ['jellyfinToken', 'jellyfinUserId', 'jellyfinUser']) {
      _fields[key]!.clear();
    }
    await _saveSignIn();
  }

  Future<void> _notify(bool on) async {
    if (on) {
      var allowed = false;
      try {
        allowed = await widget.device.askToNotify();
      } catch (e) {
        diagnose('notification permission', e);
      }
      if (!mounted) return;
      if (!allowed) {
        return _say(
          'Notifications are blocked. Allow them for Trakrr in Android '
          'settings.',
        );
      }
    }
    await _store(
      Settings({
        ...widget.settings.values,
        'notify': on ? widget.now().toUtc().toIso8601String() : '',
      }),
    );
  }

  /// Saves the open page's fields, and nothing else.
  Future<void> _save() async {
    final section = widget.section.value!;
    if (section != 'tmdb') {
      if (addressProblem(_fields, section) case final problem?) {
        return _say(problem);
      }
    }
    setState(() => _saving = true);
    final kept = await _store(_only(section));
    if (!mounted) return;
    setState(() => _saving = false);
    if (kept && widget.section.value == section) {
      widget.section.value = null;
      _say('${_names[section]} saved.');
    }
  }

  /// What is saved, with the fields starting [prefix] as they are now.
  Settings _only(String prefix) => Settings({
    ...widget.settings.values,
    for (final key in Settings.keys)
      if (key.startsWith(prefix)) key: _current[key],
  });

  /// Signing in or out keeps only that, not whatever else is half typed.
  Future<void> _saveSignIn() => _store(_only('jellyfin'));

  /// True once saved as given; false if not, or if it signed out on the way.
  Future<bool> _store(Settings settings) async {
    try {
      return !await _persist(settings, home: false);
    } catch (_) {
      if (mounted) _say('Could not save the settings.');
      return false;
    }
  }

  /// Saves and applies [settings], running [saved] in between. A sign-in is not
  /// taken along to an address that may be another server.
  Future<bool> _persist(
    Settings settings, {
    bool home = true,
    VoidCallback? saved,
  }) async {
    var next = settings;
    var signedOut = false;
    final token = widget.settings['jellyfinToken'];
    if (token.isNotEmpty &&
        next['jellyfinToken'] == token &&
        !await _sameJellyfin(next)) {
      next = Settings({
        ...next.values,
        'jellyfinToken': '',
        'jellyfinUserId': '',
        'jellyfinUser': '',
      });
      signedOut = true;
    }
    await next.save();
    saved?.call();
    if (!mounted) return signedOut;
    widget.onSaved(next, home: home && !signedOut);
    if (signedOut) {
      _say(
        'Sign in to Jellyfin again: the new address could not be confirmed as '
        'the same server.',
      );
    }
    return signedOut;
  }

  static Set<String> _jellyfinAddresses(Settings s) => {
    for (final key in ['jellyfinUrl', 'jellyfinAltUrl'])
      if (s[key].isNotEmpty) normalizeUrl(s[key]),
  };

  /// Whether every address new in [next] answers as the saved server.
  Future<bool> _sameJellyfin(Settings next) async {
    final old = _jellyfinAddresses(widget.settings);
    final added = _jellyfinAddresses(next).difference(old);
    if (added.isEmpty) return true;
    Future<Object?> id(String url) async {
      try {
        final info = await Jellyfin(
          urls: [url],
          token: '',
          userId: '',
          deviceId: widget.settings['deviceId'],
          version: widget.updater.version,
          client: widget.client,
        ).get('System/Info/Public', null, const Duration(seconds: 6));
        return (info as Map)['Id'];
      } catch (_) {
        return null;
      }
    }

    final known = (await Future.wait(old.map(id))).nonNulls.toSet();
    return (await Future.wait(added.map(id))).every(known.contains);
  }

  void _setUpAgain() => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (route) => OnboardingScreen(
        settings: _current,
        client: widget.client,
        version: widget.updater.version,
        // Stays open, with what was typed, unless saving works.
        onDone: (settings) => _persist(
          settings,
          saved: () {
            if (route.mounted && (ModalRoute.of(route)?.isCurrent ?? false)) {
              Navigator.pop(route);
            }
          },
        ),
      ),
    ),
  );

  /// Reaches the saved server, throwing what is wrong.
  Future<void> _reach(String section) async {
    final saved = Services(
      widget.settings,
      widget.client,
      store: widget.store,
      queue: widget.queue,
      version: widget.updater.version,
    );
    if (section == 'bazarr') {
      await saved.bazarr.test();
    } else if (section == 'jellyfin') {
      await saved.jellyfin.get(
        'System/Info/Public',
        null,
        const Duration(seconds: 6),
      );
    } else {
      await saved.arr(movies: section == 'radarr').test();
    }
  }

  void _open(String section) => widget.section.value = section;

  Widget _server(String section, IconData icon) {
    final jellyfin = section == 'jellyfin';
    final user = widget.settings['jellyfinUser'];
    return _Row(
      icon: icon,
      title: _names[section]!,
      onTap: () => _open(section),
      detail: _saved(section, jellyfin ? 'Token' : 'Key')
          ? _Reachable(
              reach: () => _reach(section),
              good: jellyfin && user.isNotEmpty
                  ? 'Connected as $user'
                  : 'Connected',
            )
          : const Text('Not set up'),
    );
  }

  List<Widget> _list() => [
    _Group('Servers', [
      _server('sonarr', Icons.live_tv_rounded),
      _server('radarr', Icons.movie_filter_rounded),
      _server('jellyfin', Icons.play_circle_rounded),
      _server('bazarr', Icons.subtitles_rounded),
    ]),
    _Group('Show lists', [
      _Row(
        icon: Icons.auto_awesome_rounded,
        title: 'TMDB',
        detail: Text(
          widget.settings['tmdbKey'].isEmpty ? 'Not set up' : 'Key saved',
        ),
        onTap: () => _open('tmdb'),
      ),
    ]),
    _Group('App', [
      _Colours(widget.accent),
      if (_saved('sonarr', 'Key') || _saved('radarr', 'Key'))
        _Row(
          icon: Icons.notifications_none_rounded,
          title: 'Notifications',
          detail: const Text('Finished, stuck and late downloads'),
          onTap: () => _notify(widget.settings['notify'].isEmpty),
          trailing: Switch(
            value: widget.settings['notify'].isNotEmpty,
            onChanged: _notify,
          ),
        ),
      if (widget.hidden.count > 0)
        _Row(
          icon: Icons.visibility_off_outlined,
          title: 'Show hidden titles',
          detail: Text('${widget.hidden.count} marked not interested'),
          onTap: () async {
            await widget.hidden.clear();
            if (mounted) setState(() {});
          },
        ),
      _Updates(widget.updater),
      _Row(
        icon: Icons.restart_alt_rounded,
        title: 'Run setup again',
        detail: const Text('Step through every connection'),
        onTap: _setUpAgain,
      ),
    ]),
  ];

  List<Widget> _details(String section) {
    final signedIn = _fields['jellyfinToken']!.text.isNotEmpty;
    return [
      ...switch (section) {
        'sonarr' => arrFields(_fields, 'Sonarr', 'sonarr', 8989),
        'radarr' => arrFields(_fields, 'Radarr', 'radarr', 7878),
        'bazarr' => arrFields(_fields, 'Bazarr', 'bazarr', 6767),
        'jellyfin' when signedIn => [
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              'Signed in as ${_fields['jellyfinUser']!.text}',
              style: const TextStyle(color: muted),
            ),
          ),
          ...addressFields(_fields, 'Jellyfin', 'jellyfin', 8096),
        ],
        'jellyfin' => [
          JellyfinSignIn(
            fields: _fields,
            client: widget.client,
            version: widget.updater.version,
            onSignedIn: _saveSignIn,
          ),
        ],
        _ => [
          ServerField(
            _fields['tmdbKey'],
            'TMDB API key (for show lists)',
            icon: Icons.key_outlined,
            secret: true,
          ),
          Text(
            'This product uses the TMDB API but is not endorsed or '
            'certified by TMDB.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      },
      const SizedBox(height: 12),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: const Text('Save'),
      ),
      if (const ['sonarr', 'radarr', 'bazarr'].contains(section)) ...[
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => _test(section),
          icon: const Icon(Icons.wifi_tethering, size: 18),
          label: Text('Test ${_names[section]}'),
        ),
      ],
      if (section == 'jellyfin' && signedIn) ...[
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _saving ? null : _signOut,
          icon: const Icon(Icons.logout, size: 18),
          label: const Text('Sign out'),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final section = widget.section.value;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: GlassBar(
        _names[section] ?? 'Settings',
        onBack: section == null
            ? widget.onBack
            : () => widget.section.value = null,
      ),
      // A scroll position of its own for each page.
      body: Builder(
        key: ValueKey(section),
        builder: (context) => SingleChildScrollView(
          padding:
              pagePadding(context) + const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: section == null ? _list() : _details(section),
          ),
        ),
      ),
    );
  }
}

/// Rows that belong together, under their heading.
class _Group extends StatelessWidget {
  const _Group(this.title, this.rows);

  final String title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Text(
            title,
            style: TextStyle(
              color: context.accentText,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Column(
            children: [
              for (final (i, row) in rows.indexed) ...[
                if (i > 0) const SizedBox(height: 2),
                Material(color: context.surface, child: row),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
    this.trailing = const Icon(Icons.chevron_right, color: muted),
  });

  final IconData icon;
  final String title;
  final Widget detail;
  final VoidCallback onTap;
  final Widget trailing;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    leading: CircleAvatar(
      backgroundColor: context.accent.withValues(alpha: 0.18),
      foregroundColor: context.accentText,
      child: Icon(icon, size: 20),
    ),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
    subtitle: DefaultTextStyle.merge(
      style: const TextStyle(color: muted, fontSize: 13),
      child: detail,
    ),
    trailing: trailing,
    onTap: onTap,
  );
}

/// Checks, says what came of it and installs, all in one row of one height:
/// nothing moves, and nothing covers the page.
class _Updates extends StatefulWidget {
  const _Updates(this.updater);

  final Updater updater;

  @override
  State<_Updates> createState() => _UpdatesState();
}

class _UpdatesState extends State<_Updates> {
  bool _checking = false;
  String? _said;

  Updater get updater => widget.updater;

  Future<void> _check() async {
    setState(() => _checking = true);
    final said = await updater.check(manual: true);
    if (mounted) {
      setState(() {
        _checking = false;
        _said = said;
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: updater,
    builder: (context, _) {
      final version = updater.available;
      final progress = updater.progress;
      final said = _checking
          ? 'Checking…'
          : updater.error ??
                (version == null ? _said : null) ??
                'Version ${updater.version}';
      return _Row(
        icon: Icons.system_update_rounded,
        title: version == null
            ? 'Check for updates'
            : 'Version $version is available',
        detail: progress == null
            ? Text(said, maxLines: 1, overflow: TextOverflow.ellipsis)
            : SizedBox(
                height: MediaQuery.textScalerOf(context).scale(13) * 1.5,
                child: Center(child: LinearProgressIndicator(value: progress)),
              ),
        trailing: version == null || progress != null
            ? const SizedBox.shrink()
            : FilledButton(
                onPressed: updater.install,
                child: const Text('Update'),
              ),
        onTap: version == null ? _check : updater.install,
      );
    },
  );
}

/// Asks the server once, and says how that went.
class _Reachable extends StatefulWidget {
  const _Reachable({required this.reach, required this.good});

  final Future<void> Function() reach;
  final String good;

  @override
  State<_Reachable> createState() => _ReachableState();
}

class _ReachableState extends State<_Reachable> {
  late final Future<void> _answer = widget.reach();

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _answer,
    builder: (context, answer) {
      if (answer.connectionState != ConnectionState.done) {
        return const Text('Checking…');
      }
      return Text(
        answer.hasError ? '${answer.error}' : widget.good,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: answer.hasError ? wanted : good),
      );
    },
  );
}

/// A swatch for each colour the app can take.
class _Colours extends StatelessWidget {
  const _Colours(this.choice);

  final AccentChoice choice;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: choice,
    builder: (context, chosen, _) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Colour: ${chosen.label}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final accent in Accent.values)
                Semantics(
                  selected: accent == chosen,
                  child: IconButton(
                    tooltip: accent.label,
                    onPressed: () => choice.choose(accent),
                    style: IconButton.styleFrom(
                      backgroundColor: accent.color,
                      foregroundColor: Colors.white,
                      fixedSize: const Size.square(40),
                      side: accent == chosen
                          ? const BorderSide(color: Colors.white, width: 2.5)
                          : null,
                    ),
                    icon: accent == chosen
                        ? const Icon(Icons.check, size: 20)
                        : const SizedBox.square(dimension: 20),
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}
