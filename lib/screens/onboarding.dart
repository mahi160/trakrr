import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../motion.dart';
import '../settings.dart';
import '../theme.dart';
import '../widgets.dart' show staggered;
import 'connect.dart';

enum _Step { welcome, sonarr, radarr, jellyfin, tmdb, done }

const _services = [
  (step: _Step.sonarr, name: 'Sonarr', icon: Icons.live_tv_rounded),
  (step: _Step.radarr, name: 'Radarr', icon: Icons.movie_filter_rounded),
  (step: _Step.jellyfin, name: 'Jellyfin', icon: Icons.play_circle_rounded),
  (step: _Step.tmdb, name: 'TMDB', icon: Icons.auto_awesome_rounded),
];

/// The light over each step: its own colour, as a title page has its poster's.
const _glows = {
  _Step.welcome: Color(0xFFD6248A),
  _Step.sonarr: Color(0xFF2E9BE8),
  _Step.radarr: Color(0xFFE8A321),
  _Step.jellyfin: Color(0xFF9B59D0),
  _Step.tmdb: Color(0xFF17B3B0),
  _Step.done: Color(0xFF35B978),
};

/// First-run setup, one service at a time.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.settings,
    required this.client,
    required this.version,
    required this.onDone,
  });

  final Settings settings;
  final http.Client client;
  final String version;
  final Future<void> Function(Settings) onDone;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  late final Fields _fields = {
    for (final key in Settings.keys)
      key: TextEditingController(text: widget.settings[key]),
  };
  _Step _step = _Step.welcome;
  bool _busy = false;
  String? _error;
  // Counts steps taken, to tell a check of an earlier visit apart.
  int _visit = 0;
  // Which way the last step went, for the side the next page comes from.
  int _way = 1;

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  String _value(String key) => _fields[key]!.text.trim();

  /// The keyboard leaves little room, so extras step aside.
  bool get _typing => MediaQuery.viewInsetsOf(context).bottom > 0;

  /// A key and at least one address.
  bool _hasServer(String prefix) =>
      _value('${prefix}Key').isNotEmpty &&
      (_value('${prefix}Url').isNotEmpty ||
          _value('${prefix}AltUrl').isNotEmpty);

  bool _connected(_Step step) => switch (step) {
    _Step.sonarr => _hasServer('sonarr'),
    _Step.radarr => _hasServer('radarr'),
    _Step.jellyfin => _value('jellyfinToken').isNotEmpty,
    _Step.tmdb => _value('tmdbKey').isNotEmpty,
    _ => false,
  };

  void _go(_Step step) {
    FocusManager.instance.primaryFocus?.unfocus();
    _visit++;
    setState(() {
      _way = step.index < _step.index ? -1 : 1;
      _step = step;
      _error = null;
      _busy = false;
    });
  }

  void _next() => _go(_Step.values[_step.index + 1]);

  /// Leaves this service as it was before the step.
  void _skip() {
    final prefix = _step.name;
    for (final key in Settings.keys) {
      if (key.startsWith(prefix)) _fields[key]!.text = widget.settings[key];
    }
    _next();
  }

  Future<void> _check(Future<void> Function() test) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final visit = _visit;
    List<String> typed() => [for (final f in _fields.values) f.text];
    final checked = typed();
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      await test();
    } catch (e) {
      error = '$e';
    }
    if (!mounted || visit != _visit) return;
    // What was checked is no longer what is typed.
    if (!listEquals(checked, typed())) {
      setState(() => _busy = false);
    } else if (error == null) {
      _next();
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  Future<void> _testArr(String name, String prefix) => _check(() async {
    if (addressProblem(_fields, prefix) case final problem?) {
      throw ApiException(problem);
    }
    final urls = [_value('${prefix}Url'), _value('${prefix}AltUrl')];
    if (urls.every((url) => url.isEmpty)) {
      throw ApiException('Enter the $name address.');
    }
    await ArrClient(
      name: name,
      urls: urls,
      apiKey: _value('${prefix}Key'),
      client: widget.client,
    ).test();
  });

  Future<void> _testTmdb() async {
    if (_value('tmdbKey').isEmpty) return _next();
    await _check(
      () => Tmdb(
        key: _value('tmdbKey'),
        client: widget.client,
      ).getBytes('configuration'),
    );
  }

  Future<void> _finish() async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.onDone(
        Settings({for (final key in Settings.keys) key: _value(key)}),
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not save the settings.')),
      );
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step == _Step.welcome,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _go(_Step.values[_step.index - 1]);
      },
      child: Scaffold(
        body: _light(
          SafeArea(
            child: Column(
              children: [
                if (_step != _Step.welcome) _progress(),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 420),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: _slide,
                    child: LayoutBuilder(
                      key: ValueKey(_step),
                      builder: (context, constraints) => Arrival(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(gutter),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: constraints.maxHeight - gutter * 2,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: staggered(_page()),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 12),
                  child: FilledButtonTheme(
                    data: FilledButtonThemeData(
                      style: Theme.of(context).filledButtonTheme.style
                          ?.copyWith(
                            minimumSize: const WidgetStatePropertyAll(
                              Size(64, 60),
                            ),
                          ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _buttons(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// This step's colour, coming from above and turning into the next one's.
  Widget _light(Widget child) => TweenAnimationBuilder<Color?>(
    tween: ColorTween(end: _glows[_step]),
    duration: const Duration(milliseconds: 600),
    child: child,
    builder: (context, colour, child) => DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0.6, -1.1),
          radius: 1.3,
          colors: [colour!.withValues(alpha: 0.5), colour.withValues(alpha: 0)],
        ),
      ),
      child: child,
    ),
  );

  /// Steps move along a line: forward from the right, back from the left.
  Widget _slide(Widget child, Animation<double> animation) {
    final coming = child.key == ValueKey(_step);
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween(
          begin: Offset((coming ? 0.25 : -0.25) * _way, 0),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      ),
    );
  }

  /// The four services, lit as they are reached.
  Widget _progress() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 24, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back),
            onPressed: () => _go(_Step.values[_step.index - 1]),
          ),
          for (final service in _services)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(
                  children: [
                    Icon(
                      service.icon,
                      semanticLabel: service.step == _step
                          ? 'Step ${_step.index} of ${_services.length}, '
                                '${service.name}'
                          : null,
                      size: 18,
                      color: service.step == _step
                          ? context.accent
                          : _connected(service.step)
                          ? good
                          : Colors.white38,
                    ),
                    const SizedBox(height: 6),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 500),
                      curve: Curves.easeOutCubic,
                      height: 4,
                      decoration: BoxDecoration(
                        color: service.step.index <= _step.index
                            ? context.accent
                            : context.outline,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Large and from the left, as a title's name is.
  List<Widget> _heading(String title, String text, {IconData? icon}) => [
    if (icon != null && !_typing) ...[
      Align(alignment: Alignment.centerLeft, child: _Badge(icon)),
      const SizedBox(height: 24),
    ],
    MediaQuery.withClampedTextScaling(
      // Already large.
      maxScaleFactor: 1.3,
      child: Text(
        title,
        style: const TextStyle(
          fontFamily: display,
          fontSize: 46,
          height: 1.05,
          fontWeight: FontWeight.w800,
        ),
      ),
    ),
    const SizedBox(height: 10),
    Text(text, style: const TextStyle(color: muted, height: 1.5, fontSize: 15)),
    const SizedBox(height: 28),
  ];

  Widget? get _errorText => _error == null
      ? null
      : Text(
          _error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        );

  List<Widget> _page() => switch (_step) {
    _Step.welcome => [
      Align(
        alignment: Alignment.centerLeft,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.6, end: 1),
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeOutBack,
          builder: (_, scale, child) =>
              Transform.scale(scale: scale, child: child),
          child: Image.asset('assets/icon.png', width: 96, height: 96),
        ),
      ),
      const SizedBox(height: 24),
      ..._heading(
        'Welcome to Trakrr',
        'Your Sonarr, Radarr and Jellyfin in one place. To start you need '
            'Sonarr or Radarr; the rest is optional.',
      ),
      const _Feature(
        Icons.event_rounded,
        'What is coming',
        'Episodes and films releasing in the next 30 days.',
      ),
      const _Feature(
        Icons.add_circle_rounded,
        'Add in a tap',
        'Find a show or film and send it to your server.',
      ),
      const _Feature(
        Icons.visibility_rounded,
        'What you have watched',
        'Now playing, continue watching and next up.',
      ),
    ],
    _Step.sonarr => [
      ..._heading(
        'Connect Sonarr',
        'For your shows. The API key is in Sonarr under Settings, General.',
        icon: Icons.live_tv_rounded,
      ),
      ...arrFields(_fields, 'Sonarr', 'sonarr', 8989),
      ?_errorText,
    ],
    _Step.radarr => [
      ..._heading(
        'Connect Radarr',
        'For your films. The API key is in Radarr under Settings, General.',
        icon: Icons.movie_filter_rounded,
      ),
      ...arrFields(_fields, 'Radarr', 'radarr', 7878),
      ?_errorText,
    ],
    _Step.jellyfin => [
      ..._heading(
        'Connect Jellyfin',
        'To see what you have watched and what is playing.',
        icon: Icons.play_circle_rounded,
      ),
      if (_connected(_Step.jellyfin))
        Text(
          'Signed in as ${_value('jellyfinUser')}',
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w700),
        )
      else
        JellyfinSignIn(
          fields: _fields,
          client: widget.client,
          version: widget.version,
          onSignedIn: _next,
          current: () => _step == _Step.jellyfin,
        ),
    ],
    _Step.tmdb => [
      ..._heading(
        'Add TMDB',
        'Optional and free: show lists, cast, where to watch and similar '
            'titles. Get a key at themoviedb.org/settings/api.',
        icon: Icons.auto_awesome_rounded,
      ),
      ServerField(
        _fields['tmdbKey'],
        'TMDB API key',
        icon: Icons.key_outlined,
        secret: true,
      ),
      ?_errorText,
      const Text(
        'This product uses the TMDB API but is not endorsed or certified by '
        'TMDB.',
        textAlign: TextAlign.center,
        style: TextStyle(color: muted, fontSize: 11),
      ),
    ],
    _Step.done => [
      ..._heading(
        _ready ? 'You are set' : 'Almost there',
        _ready
            ? 'You can change any of this later in Settings.'
            : 'Connect Sonarr or Radarr to start.',
        icon: _ready ? Icons.check_rounded : Icons.link_off_rounded,
      ),
      for (final service in _services) _summary(service),
    ],
  };

  bool get _ready => _connected(_Step.sonarr) || _connected(_Step.radarr);

  Widget _summary(({_Step step, String name, IconData icon}) service) {
    final connected = _connected(service.step);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: context.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          leading: Icon(
            service.icon,
            color: connected ? context.accent : muted,
          ),
          title: Text(
            service.name,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          trailing: connected
              ? const Icon(
                  Icons.check_circle,
                  color: good,
                  semanticLabel: 'Connected',
                )
              : const Text('Skipped', style: TextStyle(color: muted)),
          onTap: () => _go(service.step),
        ),
      ),
    );
  }

  List<Widget> _buttons() {
    Widget primary(String label, VoidCallback? onPressed) => FilledButton(
      onPressed: onPressed,
      child: _busy
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            )
          : Text(label),
    );
    final skip = _typing && _step != _Step.jellyfin
        ? const SizedBox.shrink()
        : TextButton(onPressed: _skip, child: const Text('Skip'));
    return switch (_step) {
      _Step.welcome => [primary('Get started', _next)],
      _Step.sonarr => [
        primary('Connect', _busy ? null : () => _testArr('Sonarr', 'sonarr')),
        skip,
      ],
      _Step.radarr => [
        primary('Connect', _busy ? null : () => _testArr('Radarr', 'radarr')),
        skip,
      ],
      _Step.jellyfin => [
        _connected(_Step.jellyfin) ? primary('Continue', _next) : skip,
      ],
      _Step.tmdb => [primary('Continue', _busy ? null : _testTmdb), skip],
      _Step.done => [primary('Open Trakrr', _ready && !_busy ? _finish : null)],
    };
  }
}

/// A step's icon, popping into place.
class _Badge extends StatelessWidget {
  const _Badge(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0.4, end: 1),
    duration: const Duration(milliseconds: 600),
    curve: Curves.easeOutBack,
    builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
    child: Container(
      width: 76,
      height: 76,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Icon(icon, size: 40),
    ),
  );
}

class _Feature extends StatelessWidget {
  const _Feature(this.icon, this.title, this.text);

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: context.accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, color: context.accent),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(text, style: const TextStyle(color: muted, fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
