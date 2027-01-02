import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Poster shapes that breathe while a first list is on its way.
class PosterSkeleton extends StatefulWidget {
  const PosterSkeleton({super.key});

  @override
  State<PosterSkeleton> createState() => _PosterSkeletonState();
}

class _PosterSkeletonState extends State<PosterSkeleton>
    with SingleTickerProviderStateMixin {
  late final _breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    value: 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Still for those who ask the phone for no animation.
    if (MediaQuery.disableAnimationsOf(context)) {
      _breath.value = 1;
    } else if (!_breath.isAnimating) {
      _breath.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading',
    child: FadeTransition(
      opacity: Tween(begin: 0.45, end: 1.0).animate(_breath),
      child: GridView.count(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        crossAxisCount: 3,
        childAspectRatio: 2 / 3,
        crossAxisSpacing: 10,
        mainAxisSpacing: 16,
        children: [
          for (var i = 0; i < 9; i++)
            DecoratedBox(
              decoration: BoxDecoration(
                color: context.surface,
                borderRadius: BorderRadius.circular(12),
              ),
            ),
        ],
      ),
    ),
  );
}
