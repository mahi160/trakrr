/// The window the forecast looks back over.
const forecastDays = 30;

/// Bytes the libraries in [folders] have grown by, from both servers' history:
/// what was imported, less what was deleted, upgrades included.
int grown(Iterable<Map<String, dynamic>> events, List<String> folders) {
  final roots = [for (final f in folders) '${_plain(f)}/'];
  (Object?, Object?) title(Map<String, dynamic> e) =>
      (e['movieId'], e['seriesId']);
  String imported(Map<String, dynamic> e) =>
      _plain('${(e['data'] as Map?)?['importedPath'] ?? ''}');
  final homes = {
    for (final e in events)
      if (e['eventType'] == 'downloadFolderImported') title(e): imported(e),
  };
  // A file holding two episodes is listed once for each.
  final counted = <(bool, (Object?, Object?), String)>{};
  var total = 0;
  for (final e in events) {
    final type = e['eventType'] as String? ?? '';
    final added = type == 'downloadFolderImported';
    if (!added && !type.endsWith('FileDeleted')) continue;
    final path = added ? imported(e) : _plain('${e['sourceTitle'] ?? ''}');
    // A deleted file may be named without its folder; the title's newest
    // copy says which disk it was on.
    final whole = path.startsWith('/') || path.contains(':');
    final at = whole ? path : homes[title(e)] ?? '';
    final size = int.tryParse('${(e['data'] as Map?)?['size'] ?? ''}') ?? 0;
    if (!roots.any(at.startsWith) || !counted.add((added, title(e), path))) {
      continue;
    }
    total += added ? size : -size;
  }
  return total;
}

String _plain(String path) =>
    path.replaceAll('\\', '/').replaceFirst(RegExp(r'/+$'), '');

/// When a disk with [free] bytes fills if it goes on growing as it did; null
/// when it hardly grows, or that is too far off to matter.
String? fullIn(int free, int growth) {
  if (growth < 1 << 30) return null;
  final days = free * forecastDays ~/ growth;
  if (days > 180) return null;
  final time = days < 2
      ? 'a day or so'
      : days < 14
      ? '$days days'
      : days < 60
      ? '${(days / 7).round()} weeks'
      : '${(days / 30).round()} months';
  return 'Full in about $time, going by the last $forecastDays days.';
}
