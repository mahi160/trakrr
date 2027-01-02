import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../media.dart';
import '../theme.dart';
import '../widgets.dart';
import '../glass.dart';

/// Searches Radarr and Sonarr together as you type.
class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    required this.services,
    required this.query,
    required this.focus,
    required this.kind,
    required this.onOpen,
    this.actions = const [],
  });

  final Services services;
  final TextEditingController query;
  final FocusNode focus;
  final ValueNotifier<Kind> kind;
  final void Function(Media) onOpen;
  final List<Widget> actions;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late String _term = widget.query.text.trim();
  Timer? _pause;
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    // Needed to mark results that are already in the library.
    for (final library in widget.services.libraries) {
      library.load();
    }
    widget.query.addListener(_typed);
    widget.kind.addListener(_filtered);
  }

  @override
  void dispose() {
    widget.query.removeListener(_typed);
    widget.kind.removeListener(_filtered);
    _pause?.cancel();
    super.dispose();
  }

  void _filtered() => setState(() {});

  void _typed() {
    _pause?.cancel();
    _pause = Timer(const Duration(milliseconds: 500), _search);
    setState(() {}); // Shows or hides the clear button.
  }

  void _search() {
    _pause?.cancel();
    final term = widget.query.text.trim();
    if (mounted && term != _term) setState(() => _term = term);
  }

  @override
  Widget build(BuildContext context) {
    // The results on screen are still those of what was typed before.
    final pending = _term.length >= 2 && widget.query.text.trim() != _term;
    return LitScaffold(
      extendBodyBehindAppBar: true,
      appBar: GlassBar(
        'Search',
        actions: widget.actions,
        // Stays put: it is what the page is for.
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(72),
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 8),
              child: TextField(
                controller: widget.query,
                focusNode: widget.focus,
                autofocus: widget.query.text.isEmpty,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _search(),
                decoration: InputDecoration(
                  hintText: 'Search shows and movies',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: widget.query.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            widget.query.clear();
                            _search();
                          },
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
      body: IgnorePointer(
        ignoring: pending,
        child: Opacity(
          opacity: pending ? 0.4 : 1,
          child: Builder(builder: _results),
        ),
      ),
    );
  }

  Widget _results(BuildContext context) {
    final kinds = KindBar(
      value: widget.kind.value,
      onChanged: (k) => widget.kind.value = k,
    );
    // The kinds scroll with what they filter, and are there before it is.
    Widget still(Widget child) => Padding(
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
      child: Column(
        children: [
          kinds,
          Expanded(child: child),
        ],
      ),
    );
    if (_term.length < 2) {
      return still(const Message('Type a title to find something to add.'));
    }
    return Loader<SearchResult>(
      key: ValueKey((_term, _attempt)),
      load: () => widget.services.search(_term),
      builder: (context, found) {
        final items = found.items.where(widget.kind.value.includes).toList();
        // Everything scrolls, as the keyboard leaves little room.
        return PosterGrid(
          items: items,
          onOpen: widget.onOpen,
          header: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              kinds,
              Errors(found.errors),
              if (found.away.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(gutter, 4, gutter, 0),
                  child: Text(
                    '${found.away.join(' and ')} out of reach. '
                    'These come from TMDB; what you add waits until '
                    'you are connected.',
                    style: const TextStyle(color: wanted, fontSize: 12),
                  ),
                ),
              if (found.errors.isNotEmpty || found.away.isNotEmpty)
                Center(
                  child: TextButton(
                    onPressed: () {
                      // Do not skip a server that has only just failed.
                      widget.services.reconnect();
                      setState(() => _attempt++);
                    },
                    child: const Text('Try again'),
                  ),
                ),
              // A server that failed may have had it.
              if (items.isEmpty && found.errors.isEmpty)
                const Message('No matches.'),
            ],
          ),
        );
      },
    );
  }
}
