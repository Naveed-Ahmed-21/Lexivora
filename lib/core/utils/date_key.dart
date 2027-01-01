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

  /// Strictly parses a `yyyy-MM-dd` key into a local midnight [DateTime], or
  /// returns `null` when malformed or representing an invalid calendar date
  /// (for example `2026-02-30`).
  static DateTime? tryParseLocalDate(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(trimmed);
    if (match == null) return null;

    final year = int.tryParse(match.group(1)!);
    final month = int.tryParse(match.group(2)!);
    final day = int.tryParse(match.group(3)!);
    if (year == null || month == null || day == null) return null;
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;

    final candidate = DateTime(year, month, day);
    if (candidate.year != year ||
        candidate.month != month ||
        candidate.day != day) {
      return null;
    }
    return candidate;
  }

  /// Computes exact signed calendar-day difference (`a - b`) ignoring DST hour
  /// shifts by comparing UTC-normalized calendar midnights.
  static int calendarDayDifference(DateTime a, DateTime b) {
    final localA = a.toLocal();
    final localB = b.toLocal();
    final utcA = DateTime.utc(localA.year, localA.month, localA.day);
    final utcB = DateTime.utc(localB.year, localB.month, localB.day);
    return utcA.difference(utcB).inDays;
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
