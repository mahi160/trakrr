import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../diagnostics.dart';
import '../media.dart';
import '../theme.dart';
import '../why.dart';
import '../widgets.dart';
import 'releases.dart';

/// "Why isn't it here?" on the page of a missing title, with what can be done.
class WhyCard extends StatefulWidget {
  const WhyCard({
    super.key,
    required this.media,
    required this.services,
    required this.changes,
    required this.onQuality,
  });

  final Media media;
  final Services services;
  final Changes changes;

  /// Opens the choice of quality profile, and waits for it.
  final Future<void> Function() onQuality;

  @override
  State<WhyCard> createState() => _WhyCardState();
}

class _WhyCardState extends State<WhyCard> {
  Diagnosis? _found;
  bool _asking = false;
  String? _error;

  Media get media => widget.media;

  @override
  void initState() {
    super.initState();
    _look();
  }

  Future<void> _look() async {
    try {
      final found = await findWhy(widget.services, media);
      if (mounted) setState(() => _found = found);
    } catch (e) {
      // The page says what it can without this.
      diagnose('why', e);
    }
  }

  Future<void> _ask() async {
    setState(() {
      _asking = true;
      _error = null;
    });
    try {
      final found = await askIndexers(widget.services, media, _found?.episode);
      if (mounted) setState(() => _found = found);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  Future<void> _monitor(List<int> episodes) async {
    final done = await widget.changes.run(
      () => episodes.isEmpty
          ? widget.services.setMonitored(media, true)
          : widget.services.monitorEpisodes(episodes),
      done: 'Monitored',
    );
    if (done && mounted) await _look();
  }

  Future<void> _download(Diagnosis found) async {
    final offer = found.offer!;
    final sure = await confirm(
      context,
      title: 'Download this release?',
      body: '${offer.title}\n\n${offer.detail}',
      action: 'Download',
    );
    if (!sure || !mounted) return;
    final done = await widget.changes.run(
      () => widget.services.grab(offer, movies: media.isMovie),
      done: 'Sent to the download client',
    );
    // The download shows on the page from here on.
    if (done && mounted) setState(() => _found = null);
  }

  Future<void> _choose(Diagnosis found) async {
    await push(
      context,
      (_) => ReleasesScreen(
        media: media,
        services: widget.services,
        episode: found.episode?.id,
        what: found.episode?.what,
      ),
    );
    if (mounted) await _look();
  }

  Future<void> _quality() async {
    await widget.onQuality();
    if (mounted) await _look();
  }

  Widget _button(Diagnosis found, Fix fix, {required bool first}) {
    final (label, act) = switch (fix) {
      Fix.monitor => ('Monitor', () => _monitor(found.unmonitored)),
      Fix.search => ('Find out why', _ask),
      Fix.download => ('Download it', () => _download(found)),
      Fix.choose => ('Choose a release', () => _choose(found)),
      Fix.quality => ('Change quality', _quality),
    };
    final onPressed = widget.changes.busy ? null : act;
    return first
        ? FilledButton.tonal(onPressed: onPressed, child: Text(label))
        : TextButton(onPressed: onPressed, child: Text(label));
  }

  @override
  Widget build(BuildContext context) {
    final found = _found;
    if (found == null) return const SizedBox.shrink();
    final episode = found.episode;
    return Container(
      margin: const EdgeInsets.fromLTRB(gutter, 12, gutter, 0),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: context.surface,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Why isn’t ${episode?.what ?? 'it'} here?',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(found.reason, style: const TextStyle(height: 1.4)),
          if (episode != null && episode.more > 0)
            Text(
              '${episode.more} more '
              '${episode.more == 1 ? 'episode is' : 'episodes are'} missing.',
              style: const TextStyle(color: muted, fontSize: 12),
            ),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (_asking) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(),
            const SizedBox(height: 8),
            const Text(
              'Asking your indexers. This can take a minute.',
              style: TextStyle(color: muted, fontSize: 12),
            ),
          ] else if (found.fixes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final (i, fix) in found.fixes.indexed)
                  _button(found, fix, first: i == 0),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
