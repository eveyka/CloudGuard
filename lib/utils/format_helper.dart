class FormatHelper {
  /// Converts counts into clean, compact human-readable strings.
  /// Examples:
  ///   0 -> "0"
  ///   1 -> "1"
  ///   999 -> "999"
  ///   1000 -> "1k"
  ///   1200 -> "1.2k"
  ///   10000 -> "10k"
  ///   150000 -> "150k"
  ///   1000000 -> "1M"
  ///   1500000 -> "1.5M"
  static String formatCompact(int count) {
    if (count < 1000) return count.toString();

    if (count < 1000000) {
      final double k = count / 1000.0;
      final bool hasDecimal = (count % 1000 != 0) && (k < 10);
      final str = k.toStringAsFixed(hasDecimal ? 1 : 0);
      return '${str.replaceAll(RegExp(r'\.0$'), '')}k';
    }

    final double m = count / 1000000.0;
    final bool hasDecimal = (count % 1000000 != 0) && (m < 10);
    final str = m.toStringAsFixed(hasDecimal ? 1 : 0);
    return '${str.replaceAll(RegExp(r'\.0$'), '')}M';
  }

  /// Formats count with a label: e.g. "1 item", "1k items", "5 items"
  static String formatItemCount(
    int count, {
    String singular = 'item',
    String plural = 'items',
  }) {
    if (count == 1) return '1 $singular';
    return '${formatCompact(count)} $plural';
  }

  /// Converts bytes into human-readable size strings (e.g. 1.2 MB, 450 KB).
  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const suffixes = ['B', 'KB', 'MB', 'GB', 'TB'];
    int i = 0;
    double size = bytes.toDouble();
    while (size >= 1024 && i < suffixes.length - 1) {
      size /= 1024;
      i++;
    }
    return '${size.toStringAsFixed(size < 10 && i > 0 ? 1 : 0)} ${suffixes[i]}';
  }
}
