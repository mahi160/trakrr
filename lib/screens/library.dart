import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../jellyfin.dart';
import '../media.dart';
import '../theme.dart';
import '../widgets.dart';
import 'collections.dart';
import 'free_space.dart';
import '../glass.dart';
import '../skeleton.dart';

enum _Show { everything, downloaded, missing, unwatched }

enum _Sort { added, name, size }

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    super.key,
    required this.services,
    required this.onOpen,
    this.actions = const [],
  });

  final Services services;
  final void Function(Media) onOpen;
  final List<Widget> actions;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  Kind _kind = Kind.all;
  _Show _show = _Show.everything;
  _Sort _sort = _Sort.added;
  String _filter = '';
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  List<Media> _visible(WatchIndex watched) {
    final all = switch (_sort) {
      _Sort.added => widget.services.newest,
      _Sort.name => widget.services.byName,
      _Sort.size => widget.services.biggest,
    };
    return [
      for (final m in all)
        if (_kind.includes(m) &&
            m.sortName.contains(_filter) &&
            switch (_show) {
              _Show.everything => true,
              _Show.downloaded => m.downloaded,
              _Show.missing => m.missing,
              _Show.unwatched => !(watched.find(m)?.played ?? true),
            })
          m,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final jellyfin = widget.services.jellyfin.configured;
    final labels = {
      _Show.everything: 'All',
      _Show.downloaded: 'Downloaded',
      _Show.missing: 'Missing',
      if (jellyfin) _Show.unwatched: 'Unwatched',
    };
    final controls = [
      KindBar(
        value: _kind,
        onChanged: (k) => setState(() => _kind = k),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PopupMenuButton<_Sort>(
              tooltip: 'Sort',
              color: surface,
              icon: const Icon(Icons.sort),
              initialValue: _sort,
              onSelected: (v) => setState(() => _sort = v),
              itemBuilder: (_) => const [
                PopupMenuItem(value: _Sort.added, child: Text('Newest first')),
                PopupMenuItem(value: _Sort.name, child: Text('By name')),
                PopupMenuItem(value: _Sort.size, child: Text('Biggest first')),
              ],
            ),
            _tools(),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
        child: TextField(
          controller: _text,
          decoration: const InputDecoration(
            hintText: 'Filter your library',
            prefixIcon: Icon(Icons.filter_list),
          ),
          onChanged: (v) => setState(() => _filter = v.trim().toLowerCase()),
        ),
      ),
    ];
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: GlassBar('Library', actions: widget.actions),
      body: Synced(
        resources: [
          ...widget.services.libraries,
          if (jellyfin) widget.services.watched,
        ],
        placeholder: const PosterSkeleton(),
        builder: (context, errors) {
          final items = _visible(widget.services.watchIndex);
          return PosterGrid(
            items: items,
            onOpen: widget.onOpen,
            library: true,
            // The filters scroll too: large text leaves them little room.
            header: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...controls,
                Errors(errors),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final MapEntry(:key, :value) in labels.entries)
                        Pill(
                          label: value,
                          selected: _show == key,
                          dense: true,
                          onTap: () => setState(() => _show = key),
                        ),
                    ],
                  ),
                ),
                if (items.isEmpty) ?_empty(),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Why no titles show and what to do about it; null while still loading.
  Widget? _empty() {
    final services = widget.services;
    final unset = switch (_kind) {
      Kind.movies when !services.radarr.configured => 'Radarr to see films',
      Kind.shows when !services.sonarr.configured => 'Sonarr to see shows',
      _ when services.libraries.isEmpty =>
        'Sonarr or Radarr to see your library',
      _ => null,
    };
    if (unset != null) return Message('Set up $unset in Settings.');
    final needed = [
      if (_kind != Kind.shows && services.radarr.configured)
        services.library(movies: true),
      if (_kind != Kind.movies && services.sonarr.configured)
        services.library(movies: false),
    ];
    if (needed.any((r) => r.data == null && r.error != null)) {
      return const Message(
        'Your library could not be loaded. Pull down to try again.',
      );
    }
    if (needed.any((r) => r.data == null)) return null;
    if (!services.owned.any(_kind.includes)) {
      return const Message(
        'Nothing in your library yet. Add titles from Search.',
      );
    }
    if (_show == _Show.unwatched && services.watched.data == null) {
      return const Message(
        'What is watched is not known yet. Pull down to refresh.',
      );
    }
    return Message(
      'Nothing matches these filters.',
      action: FilledButton(
        onPressed: () {
          _text.clear();
          setState(() {
            _filter = '';
            _kind = Kind.all;
            _show = _Show.everything;
          });
        },
        child: const Text('Clear filters'),
      ),
    );
  }

  /// Jobs done now and then, kept out of the way of the posters.
  Widget _tools() => PopupMenuButton<WidgetBuilder>(
    tooltip: 'Library tools',
    color: surface,
    onSelected: (page) => push(context, page),
    itemBuilder: (_) => [
      if (widget.services.radarr.configured)
        PopupMenuItem(
          value: (_) => CollectionsScreen(
            services: widget.services,
            onOpen: widget.onOpen,
          ),
          child: const Text('Collections'),
        ),
      PopupMenuItem(
        value: (_) =>
            FreeSpaceScreen(services: widget.services, onOpen: widget.onOpen),
        child: const Text('Free up space'),
      ),
    ],
  );
}
