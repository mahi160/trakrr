import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../extras.dart';
import '../theme.dart';
import '../widgets.dart';

/// The poster blurred past recognition: only its colours, fading into the page.
class Backdrop extends StatelessWidget {
  const Backdrop({
    super.key,
    required this.url,
    required this.height,
    this.under,
  });

  final double height;
  final String url;
  final ImageProvider? under;

  @override
  Widget build(BuildContext context) {
    // Its own layer, so scrolling does not blur it again.
    return RepaintBoundary(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: ExcludeSemantics(
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Ends short of the fade, so no line of it shows along the edge.
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: ClipRect(
                  child: ImageFiltered(
                    imageFilter: ImageFilter.blur(
                      sigmaX: 50,
                      sigmaY: 50,
                      tileMode: TileMode.mirror,
                    ),
                    child: Opacity(
                      opacity: 0.75,
                      child: Artwork(
                        url: url,
                        under: under,
                        title: '',
                        width: 60,
                        radius: 0,
                      ),
                    ),
                  ),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.35, 1],
                    colors: [
                      context.background.withValues(alpha: 0),
                      context.background,
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FactTag extends StatelessWidget {
  const FactTag(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: context.surface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(text, style: const TextStyle(fontSize: 12)),
    );
  }
}

class CastRail extends StatelessWidget {
  const CastRail(this.cast, {super.key});

  final List<Person> cast;

  @override
  Widget build(BuildContext context) {
    final text = MediaQuery.textScalerOf(context);
    return SizedBox(
      height: 82 + (text.scale(12) + text.scale(11)) * 1.7,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: gutter),
        itemCount: cast.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final person = cast[i];
          return SizedBox(
            width: 82,
            child: Column(
              children: [
                SizedBox(
                  width: 74,
                  height: 74,
                  child: Artwork(
                    url: person.photo,
                    title: person.name.characters.take(1).string,
                    decorative: true,
                    width: 74,
                    size: 'w185',
                    radius: 37,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  person.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (person.role != null)
                  Text(
                    person.role!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: muted),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class ProviderRail extends StatelessWidget {
  const ProviderRail(this.providers, {super.key});

  final List<Provider> providers;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 62 + MediaQuery.textScalerOf(context).scale(11) * 2,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: gutter),
        itemCount: providers.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final provider = providers[i];
          return SizedBox(
            width: 72,
            child: Column(
              children: [
                SizedBox(
                  width: 52,
                  height: 52,
                  child: Artwork(
                    url: provider.logo,
                    title: provider.name,
                    width: 52,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  provider.how,
                  maxLines: 1,
                  style: const TextStyle(fontSize: 11, color: muted),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class AboutTable extends StatelessWidget {
  const AboutTable(this.rows, {super.key});

  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final (label, value) in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 110,
                  child: Text(
                    label,
                    style: const TextStyle(color: muted, fontSize: 13),
                  ),
                ),
                Expanded(
                  child: Text(value, style: const TextStyle(fontSize: 13)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
