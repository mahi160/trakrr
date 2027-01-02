import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../diagnostics.dart';
import '../forecast.dart';
import '../media.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'downloads.dart';
import 'free_space.dart';
import '../glass.dart';
import '../motion.dart';
import 'history.dart';

/// What the servers are doing, what is wrong with them and how full they are.
class ActivityScreen extends StatefulWidget {
  const ActivityScreen({
    super.key,
    required this.services,
    required this.onOpen,
  });

  final Services services;
  final void Function(Media) onOpen;

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> with Polling {
  final _changes = Changes();
  List<Disk> _disks = const [];
  List<String> _diskErrors = const [];
  List<Map<String, dynamic>> _history = const [];

  Services get services => widget.services;

  @override
  Duration get every => const Duration(seconds: 5);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _changes.messenger = ScaffoldMessenger.of(context);
  }

  @override
  void initState() {
    super.initState();
    _loadDisks();
    // Only the forecast and the size of what is watched need these.
    for (final library in services.libraries) {
      library.load();
    }
    if (services.jellyfin.configured) services.watched.load();
  }

  @override
  void dispose() {
    _changes.dispose();
    super.dispose();
  }

  @override
  Future<void> poll() async {
    await Future.wait([for (final q in services.queues) q.load(force: true)]);
  }

  Future<void> _loadDisks() async {
    final (:disks, :errors) = await services.disks();
    if (!mounted) return;
    setState(() {
      _disks = disks;
      _diskErrors = errors;
    });
    try {
      final history = await services.historySince(
        services.now().subtract(const Duration(days: forecastDays)),
      );
      if (mounted) setState(() => _history = history);
    } catch (e) {
      // The page says what it can without a forecast.
      diagnose('forecast', e);
    }
  }

  /// Bytes on disk that have been watched to the end.
  int get _watchedSize => [
    for (final m in services.biggest)
      if (services.watchIndex.certain(m)?.played ?? false) m.sizeOnDisk,
  ].fold(0, (sum, size) => sum + size);

  @override
  Widget build(BuildContext context) {
    return LitScaffold(
      extendBodyBehindAppBar: true,
      appBar: GlassBar(
        'Activity',
        actions: [
          if (services.jellyfin.configured)
            IconButton(
              tooltip: 'History',
              icon: const Icon(Icons.history),
              onPressed: () => push(
                context,
                (_) => HistoryScreen(services: services, onOpen: widget.onOpen),
              ),
            ),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([
          ...services.libraries,
          if (services.jellyfin.configured) services.watched,
        ]),
        builder: (context, _) => _body(),
      ),
    );
  }

  Widget _body() => Synced(
    resources: [...services.queues, ...services.healths],
    onRefresh: _loadDisks,
    builder: (context, errors) {
      final downloads = services.downloads
        ..sort((a, b) => a.stuck == b.stuck ? 0 : (a.stuck ? -1 : 1));
      final problems = services.problems;
      const quiet = EdgeInsets.symmetric(horizontal: gutter);
      final above = [
        ?_headline(downloads, problems.length),
        Errors(errors),
        const SectionHeader('Downloads'),
        if (downloads.isEmpty)
          Padding(
            padding: quiet,
            child: Text(_noDownloads, style: const TextStyle(color: muted)),
          ),
      ];
      final below = [
        if (problems.isNotEmpty) ...[
          const SectionHeader('Problems'),
          for (final p in problems) _problem(p),
        ],
        if (_disks.isNotEmpty || _diskErrors.isNotEmpty) ...[
          const SectionHeader('Storage'),
          Errors(_diskErrors),
          for (final disk in _disks) _disk(disk),
          if (_watchedSize case final size when size > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 8),
              child: Text('Watched titles take ${formatSize(size)}.'),
            ),
          Padding(
            padding: quiet,
            child: OutlinedButton.icon(
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => FreeSpaceScreen(
                      services: services,
                      onOpen: widget.onOpen,
                    ),
                  ),
                );
                if (mounted) await _loadDisks();
              },
              icon: const Icon(Icons.cleaning_services_outlined),
              label: const Text('Free up space'),
            ),
          ),
        ],
      ];
      // A long queue only builds the cards near the screen.
      return ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: pagePadding(context),
        itemCount: above.length + downloads.length + below.length,
        itemBuilder: (context, i) {
          if (i < above.length) return Enter(order: i, child: above[i]);
          final row = i - above.length;
          if (row >= downloads.length) {
            return Enter(order: i, child: below[row - downloads.length]);
          }
          final d = downloads[row];
          return Enter(
            order: i,
            child: ListenableBuilder(
              listenable: _changes,
              builder: (context, _) => DownloadCard(
                d,
                art: true,
                poster: _poster(d),
                removing: _changes.item == (d.isMovie, d.key),
                onTap: _changes.busy
                    ? null
                    : () => manageDownload(context, services, _changes, d),
              ),
            ),
          );
        },
      );
    },
  );

  String? _poster(Download d) => services
      .library(movies: d.isMovie)
      .data
      ?.where((m) => d.titleIds.contains(m.id))
      .firstOrNull
      ?.poster;

  /// What the page comes to, in a few large words; null until it is known.
  Widget? _headline(List<Download> downloads, int problems) {
    if (services.queues.isEmpty ||
        services.queues.any((q) => q.data == null || q.error != null)) {
      return null;
    }
    final look = problems + downloads.where((d) => d.stuck).length;
    final coming = downloads.where((d) => d.active).length;
    final (text, colour) = look > 0
        ? ('$look ${look == 1 ? 'needs' : 'need'} a look', wanted)
        : coming > 0
        ? ('$coming on the way', busy)
        : ('All quiet', good);
    return Padding(
      padding: const EdgeInsets.fromLTRB(gutter, 16, gutter, 0),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: Text(
          text,
          style: TextStyle(
            fontFamily: display,
            fontSize: 48,
            height: 1.05,
            color: colour,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  /// Why the list is empty, which is not always that nothing is downloading.
  String get _noDownloads {
    final queues = services.queues;
    if (queues.isEmpty) {
      return 'Set up Sonarr or Radarr in Settings to see downloads.';
    }
    if (queues.any((q) => q.error != null)) {
      return 'Downloads could not be checked. Pull down to try again.';
    }
    if (queues.any((q) => q.data == null)) return 'Checking downloads…';
    return 'Nothing is downloading.';
  }

  Widget _problem(Problem p) => Padding(
    padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 8),
    child: Material(
      color: context.surface,
      borderRadius: BorderRadius.circular(20),
      child: ListTile(
        leading: const Icon(Icons.warning_amber_rounded, color: wanted),
        title: Text(
          p.message,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13),
        ),
        subtitle: Text(
          '${p.server} • Tap for more',
          style: const TextStyle(color: muted, fontSize: 12),
        ),
        onTap: () => showOptions<void>(
          context,
          (_) => [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text(p.message),
            ),
            if (p.help != null)
              ListTile(
                leading: const Icon(Icons.open_in_new),
                title: const Text('How to fix this'),
                onTap: () => openLink(context, p.help!),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _disk(Disk disk) {
    final used = disk.total > 0 ? 1 - disk.free / disk.total : 0.0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: formatSize(disk.free),
                  style: const TextStyle(
                    fontFamily: display,
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                TextSpan(text: ' free of ${formatSize(disk.total)}'),
              ],
            ),
          ),
          const SizedBox(height: 6),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: used),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (context, filled, _) => LinearProgressIndicator(
              value: filled,
              minHeight: 10,
              borderRadius: BorderRadius.circular(5),
              color: used > 0.9 ? wanted : good,
              backgroundColor: context.outline,
            ),
          ),
          if (fullIn(disk.free, grown(_history, disk.folders)) case final full?)
            Padding(padding: const EdgeInsets.only(top: 6), child: Text(full)),
          const SizedBox(height: 4),
          Text(
            // The top folders say which disk this is; all of them are noise.
            {
              for (final f in disk.folders)
                f.replaceAll('\\', '/').split('/').take(2).join('/'),
            }.join('  '),
            style: const TextStyle(color: muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
