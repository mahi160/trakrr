import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../media.dart';
import '../theme.dart';
import '../widgets.dart';
import 'activity.dart';

/// Activity and Settings, in the header of every tab.
List<Widget> tabActions({
  required Services services,
  required void Function(Media) onOpen,
  required VoidCallback onSettings,
}) => [
  ListenableBuilder(
    listenable: Listenable.merge([...services.queues, ...services.healths]),
    builder: (context, _) {
      // Counts what needs a look, or else what is downloading.
      final downloads = services.downloads;
      final problems =
          services.problems.length + downloads.where((d) => d.stuck).length;
      final downloading = downloads.where((d) => d.active).length;
      final count = problems > 0 ? problems : downloading;
      return IconButton(
        tooltip: 'Activity',
        onPressed: () => push(
          context,
          (_) => ActivityScreen(services: services, onOpen: onOpen),
        ),
        icon: Badge(
          isLabelVisible: count > 0,
          backgroundColor: problems > 0 ? wanted : context.accent,
          textColor: problems > 0 ? Colors.black : Colors.white,
          label: Text(
            '$count',
            semanticsLabel: problems > 0
                ? '$count ${count == 1 ? 'problem' : 'problems'}'
                : '$count downloading',
          ),
          child: const Icon(Icons.downloading),
        ),
      );
    },
  ),
  IconButton(
    tooltip: 'Settings',
    icon: const Icon(Icons.settings_outlined),
    onPressed: onSettings,
  ),
];
