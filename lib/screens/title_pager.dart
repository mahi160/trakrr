import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../glass.dart';
import '../media.dart';
import '../motion.dart';
import '../widgets.dart';
import 'details.dart';
import 'details_widgets.dart';

/// Title pages side by side: a swipe goes to the next one of the row that was
/// tapped. A swipe along a row inside a page scrolls that row instead.
class TitlePager extends StatefulWidget {
  const TitlePager({
    super.key,
    required this.items,
    required this.index,
    required this.media,
    required this.services,
    required this.onOpen,
    this.flight,
  });

  final List<Media> items;

  /// The one that was tapped, and [media] the server's copy of it.
  final int index;
  final Media media;

  final Services services;
  final Future<void> Function(Media) onOpen;
  final Tapped? flight;

  @override
  State<TitlePager> createState() => _TitlePagerState();
}

class _TitlePagerState extends State<TitlePager> {
  late final _pages = PageController(initialPage: widget.index);

  /// The server's copies, asked once each.
  late final _found = <int, Future<Media?>>{
    widget.index: Future.value(widget.media),
  };

  @override
  void initState() {
    super.initState();
    _askAhead(widget.index);
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<Media?> _find(int i) => _found.putIfAbsent(
    i,
    // A failure is shown by the page, if it is ever swiped to.
    () => widget.services.resolve(widget.items[i])..ignore(),
  );

  /// The neighbours, so that they are there when swiped to.
  void _askAhead(int i) {
    for (final next in [i - 1, i + 1]) {
      if (next >= 0 && next < widget.items.length) _find(next);
    }
  }

  @override
  Widget build(BuildContext context) => PageView.builder(
    controller: _pages,
    onPageChanged: _askAhead,
    itemCount: widget.items.length,
    itemBuilder: (context, i) => KeyedSubtree(
      // Each title keeps its own place on its page.
      key: PageStorageKey(i),
      child: i == widget.index
          ? _page(widget.media, widget.flight)
          : FutureBuilder<Media?>(
              future: _find(i),
              builder: (context, answer) {
                final item = widget.items[i];
                if (answer.data case final media?) {
                  // The picture seen in the row and while waiting.
                  return _page(media, (
                    tag: null,
                    url: item.poster,
                    image: null,
                    among: null,
                  ));
                }
                return _Waiting(
                  item,
                  failed: answer.connectionState != ConnectionState.done
                      ? null
                      : answer.hasError
                      ? '${answer.error}'
                      : '${widget.services.arr(movies: item.isMovie).name} '
                            'does not know this title.',
                  action: answer.hasError
                      ? FilledButton(
                          onPressed: () => setState(() => _found.remove(i)),
                          child: const Text('Try again'),
                        )
                      : FilledButton(
                          onPressed: () => widget.onOpen(item),
                          child: const Text('Search for it'),
                        ),
                );
              },
            ),
    ),
  );

  Widget _page(Media media, Tapped? flight) => DetailsScreen(
    media: media,
    services: widget.services,
    onOpen: widget.onOpen,
    flight: flight,
  );
}

/// A title page while the server is asked, laid out as the page will be.
class _Waiting extends StatelessWidget {
  const _Waiting(this.item, {required this.failed, required this.action});

  final Media item;

  /// Why there is no page to come; null while asking.
  final String? failed;
  final Widget action;

  @override
  Widget build(BuildContext context) => Scaffold(
    extendBodyBehindAppBar: true,
    appBar: GlassBar(item.title, frost: 0),
    body: Builder(
      builder: (context) => Stack(
        children: [
          if (item.poster case final url?) Backdrop(url: url),
          ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              MediaQuery.paddingOf(context).top + 4,
              16,
              24,
            ),
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 120,
                    height: 180,
                    child: Artwork(
                      url: item.poster,
                      title: item.title,
                      decorative: true,
                      width: 120,
                      size: 'w780',
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      item.title,
                      style: const TextStyle(
                        fontSize: 22,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              if (failed case final why?)
                Message(why, action: action)
              else
                const Padding(
                  padding: EdgeInsets.all(48),
                  child: Center(child: CircularProgressIndicator()),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}
