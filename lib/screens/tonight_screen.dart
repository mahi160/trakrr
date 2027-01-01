import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../media.dart';
import '../motion.dart';
import '../theme.dart';
import '../tonight.dart';
import '../widgets.dart';
import '../glass.dart';
import 'watching.dart';

/// One thing to watch, from what is downloaded and not yet seen.
class TonightScreen extends StatefulWidget {
  const TonightScreen({
    super.key,
    required this.services,
    required this.onOpen,
  });

  final Services services;
  final void Function(Media) onOpen;

  @override
  State<TonightScreen> createState() => _TonightScreenState();
}

class _TonightScreenState extends State<TonightScreen> {
  static const _times = <(String, Duration?)>[
    ('30 min', Duration(minutes: 35)),
    ('1 hour', Duration(minutes: 65)),
    ('2 hours', Duration(minutes: 130)),
    ('Any', null),
  ];

  /// The same order until the page is left, so going on does not repeat.
  final _seed = Random().nextInt(1 << 30);
  var _time = _times.last;
  int _at = 0;

  Services get services => widget.services;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const GlassBar('Tonight'),
      body: Synced(
        resources: [...services.watching, ...services.libraries],
        builder: (context, errors) {
          final picks = tonight(
            resume: services.resume.data ?? const [],
            nextUp: services.nextUp.data ?? const [],
            all: services.watchIndex.items,
            within: _time.$2,
            random: Random(_seed),
          );
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: pagePadding(context),
            children: [
              Errors(errors),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final time in _times)
                      Pill(
                        label: time.$1,
                        selected: _time == time,
                        onTap: () => setState(() {
                          _time = time;
                          _at = 0;
                        }),
                      ),
                  ],
                ),
              ),
              if (picks.isEmpty)
                const Message('Nothing unwatched fits.')
              else
                ..._pick(context, picks[_at % picks.length], picks.length),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _pick(BuildContext context, Pick pick, int count) {
    final item = pick.item;
    final media = services.mediaFor(item);
    final width = (MediaQuery.sizeOf(context).width * 0.55).clamp(160.0, 260.0);
    final minutes = pick.left.inMinutes;
    final length = minutes >= 60
        ? '${minutes ~/ 60}h ${minutes % 60}m'
        : '$minutes min';
    return [
      Center(
        child: Pressable(
          onTap: () => media != null
              ? widget.onOpen(media)
              : openInJellyfin(context, services, item.id),
          child: SizedBox(
            width: width,
            height: width * 1.5,
            child: Artwork(
              url:
                  media?.poster ??
                  '${services.jellyfin.base}/Items/${item.id}/Images/Primary'
                      '?fillWidth=480&quality=90',
              title: item.title,
              width: width,
              size: 'w780',
              radius: 24,
            ),
          ),
        ),
      ),
      const SizedBox(height: 16),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          children: [
            Text(
              item.title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              [
                item.detail,
                if (minutes > 0) item.progress > 0 ? '$length left' : length,
              ].where((part) => part.isNotEmpty).join(' • '),
              textAlign: TextAlign.center,
              style: const TextStyle(color: muted, fontSize: 13),
            ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          FilledButton.icon(
            onPressed: () => openInJellyfin(context, services, item.id),
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Play'),
          ),
          if (count > 1)
            TextButton.icon(
              onPressed: () => setState(() => _at++),
              icon: const Icon(Icons.refresh),
              label: const Text('Something else'),
            ),
        ],
      ),
    ];
  }
}
