/// Helpers for deterministic local calendar day keys.
abstract final class DateKey {
  /// Formats a [DateTime] in local time as `yyyy-MM-dd` (matches `DATA_MODEL.md`).
  static String fromLocalDate(DateTime dateTime) {
    final local = dateTime.toLocal();
    final year = local.year.toString().padLeft(4, '0');
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  /// Formats a [DateTime] in local time as `yyyyMMdd` for compact document IDs.
  static String compactFromLocalDate(DateTime dateTime) {
    return fromLocalDate(dateTime).replaceAll('-', '');
  }

  /// Produces a stable non-negative integer seed from a string key.
  ///
  /// Uses FNV-1a 32-bit hashing so results are deterministic across runs and
  /// platforms (unlike Dart's `String.hashCode`).
  static int stableHash(String key) {
    var hash = 0x811c9dc5;
    for (final unit in key.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash;
  }
}
