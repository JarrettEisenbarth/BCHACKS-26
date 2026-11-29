/// Formats message timestamps using Discord's progression:
/// recent relative time (`Just now`, `2 mins ago`, `3 hrs ago`) ->
/// `1 day ago` -> full local date & time (`11/26/2026 4:13 PM`).
class MessageTimestampFormatter {
  const MessageTimestampFormatter._();

  static const List<String> _monthNames = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  /// Formats [timestamp] relative to [now] (defaults to `DateTime.now()`):
  /// - `< 1 min` (including minor forward clock skew `< 1 min`): `Just now`
  /// - `1..59 mins`: `1 min ago`, `2 mins ago`, ...
  /// - `1..23 hrs`: `1 hr ago`, `2 hrs ago`, ...
  /// - `24..47 hrs`: `1 day ago`
  /// - `>= 48 hrs` (or `>= 1 min` in the future): `MM/DD/YYYY h:mm AM/PM`
  static String formatDiscordTimestamp(DateTime timestamp, {DateTime? now}) {
    final localTime = timestamp.toLocal();
    final localNow = (now ?? DateTime.now()).toLocal();
    final diff = localNow.difference(localTime);

    if (diff.isNegative) {
      if (diff > const Duration(minutes: -1)) {
        return 'Just now';
      }
      return formatActualTimestamp(localTime);
    }

    if (diff.inMinutes < 1) {
      return 'Just now';
    }
    if (diff.inMinutes == 1) {
      return '1 min ago';
    }
    if (diff.inMinutes < 60) {
      return '${diff.inMinutes} mins ago';
    }
    if (diff.inHours == 1) {
      return '1 hr ago';
    }
    if (diff.inHours < 24) {
      return '${diff.inHours} hrs ago';
    }
    if (diff.inHours < 48) {
      return '1 day ago';
    }

    return formatActualTimestamp(localTime);
  }

  /// Formats [timestamp] as an explicit local date and 12-hour clock time
  /// matching Discord's timestamp style (`MM/DD/YYYY h:mm AM/PM`).
  static String formatActualTimestamp(DateTime timestamp) {
    final local = timestamp.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final year = local.year.toString().padLeft(4, '0');
    final modHour = local.hour % 12;
    final hour12 = modHour == 0 ? 12 : modHour;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour >= 12 ? 'PM' : 'AM';
    return '$month/$day/$year $hour12:$minute $period';
  }

  /// Formats a calendar date divider header (`Month D, YYYY`) for chat threads.
  static String formatDateDivider(DateTime timestamp) {
    final local = timestamp.toLocal();
    final monthName = _monthNames[local.month - 1];
    return '$monthName ${local.day}, ${local.year}';
  }

  /// Returns `true` when [a] and [b] fall on the same local calendar date.
  static bool isSameLocalDay(DateTime a, DateTime b) {
    final la = a.toLocal();
    final lb = b.toLocal();
    return la.year == lb.year && la.month == lb.month && la.day == lb.day;
  }

  /// Computes the shortest delay until any of [timestamps] transitions to its
  /// next relative label (`Just now` -> `1 min ago` -> `2 mins ago` -> `1 hr ago`
  /// -> `1 day ago` -> actual timestamp), or `null` when all timestamps have
  /// already reached their permanent formatted representation.
  static Duration? nextRefreshDelay(
    Iterable<DateTime> timestamps, {
    DateTime? now,
  }) {
    final localNow = (now ?? DateTime.now()).toLocal();
    Duration? shortest;

    for (final raw in timestamps) {
      final localTime = raw.toLocal();
      final diff = localNow.difference(localTime);

      Duration? candidate;
      if (diff <= const Duration(minutes: -1) ||
          diff >= const Duration(hours: 48)) {
        candidate = null;
      } else if (diff.isNegative) {
        candidate = const Duration(minutes: 1) - diff;
      } else if (diff < const Duration(hours: 1)) {
        candidate = Duration(minutes: diff.inMinutes + 1) - diff;
      } else if (diff < const Duration(hours: 24)) {
        candidate = Duration(hours: diff.inHours + 1) - diff;
      } else {
        candidate = const Duration(hours: 48) - diff;
      }

      if (candidate != null) {
        if (candidate < const Duration(seconds: 1)) {
          candidate = const Duration(seconds: 1);
        }
        if (shortest == null || candidate < shortest) {
          shortest = candidate;
        }
      }
    }

    return shortest;
  }
}
