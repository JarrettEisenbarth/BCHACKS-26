import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_quickstart/message_timestamp_formatter.dart';

void main() {
  group('MessageTimestampFormatter', () {
    final anchor = DateTime(2026, 11, 28, 16, 13, 30);

    test('formats sub-minute and minor clock-skew timestamps as Just now', () {
      expect(
        MessageTimestampFormatter.formatDiscordTimestamp(anchor, now: anchor),
        'Just now',
      );
      expect(
        MessageTimestampFormatter.formatDiscordTimestamp(
          anchor.subtract(const Duration(seconds: 45)),
          now: anchor,
        ),
        'Just now',
      );
      expect(
        MessageTimestampFormatter.formatDiscordTimestamp(
          anchor.add(const Duration(seconds: 20)),
          now: anchor,
        ),
        'Just now',
      );
    });

    test('formats minute and hour offsets cleanly', () {
      expect(
        MessageTimestampFormatter.formatDiscordTimestamp(
          anchor.subtract(const Duration(minutes: 1)),
          now: anchor,
        ),
        '1 min ago',
      );
      expect(
        MessageTimestampFormatter.formatDiscordTimestamp(
          anchor.subtract(const Duration(minutes: 2)),
          now: anchor,
        ),
        '2 mins ago',
      );
      expect(
        MessageTimestampFormatter.formatDiscordTimestamp(
          anchor.subtract(const Duration(minutes: 59)),
          now: anchor,
        ),
        '59 mins ago',
      );
      expect(
        MessageTimestampFormatter.formatDiscordTimestamp(
          anchor.subtract(const Duration(hours: 1, minutes: 12)),
          now: anchor,
        ),
        '1 hr ago',
      );
      expect(
        MessageTimestampFormatter.formatDiscordTimestamp(
          anchor.subtract(const Duration(hours: 5)),
          now: anchor,
        ),
        '5 hrs ago',
      );
    });

    test('transitions from 1 day ago to actual timestamp at 48 hours', () {
      expect(
        MessageTimestampFormatter.formatDiscordTimestamp(
          anchor.subtract(const Duration(hours: 24)),
          now: anchor,
        ),
        '1 day ago',
      );
      expect(
        MessageTimestampFormatter.formatDiscordTimestamp(
          anchor.subtract(const Duration(hours: 47, minutes: 59)),
          now: anchor,
        ),
        '1 day ago',
      );

      final threeDaysEarlier = DateTime(2026, 11, 25, 16, 13);
      expect(
        MessageTimestampFormatter.formatDiscordTimestamp(
          threeDaysEarlier,
          now: anchor,
        ),
        '11/25/2026 4:13 PM',
      );
    });

    test('handles midnight and noon 12-hour clock formatting', () {
      expect(
        MessageTimestampFormatter.formatActualTimestamp(
          DateTime(2026, 3, 5, 0, 5),
        ),
        '03/05/2026 12:05 AM',
      );
      expect(
        MessageTimestampFormatter.formatActualTimestamp(
          DateTime(2026, 3, 5, 12, 30),
        ),
        '03/05/2026 12:30 PM',
      );
    });

    test('formats date dividers and detects local calendar day boundaries', () {
      final d1 = DateTime(2026, 11, 27, 23, 55);
      final d2 = DateTime(2026, 11, 28, 0, 5);
      final d3 = DateTime(2026, 11, 28, 18, 0);

      expect(MessageTimestampFormatter.isSameLocalDay(d1, d2), isFalse);
      expect(MessageTimestampFormatter.isSameLocalDay(d2, d3), isTrue);
      expect(
        MessageTimestampFormatter.formatDateDivider(d2),
        'November 28, 2026',
      );
    });

    test('computes nextRefreshDelay across minute, hour, day, and permanent buckets',
        () {
      expect(MessageTimestampFormatter.nextRefreshDelay(const [], now: anchor), isNull);
      expect(
        MessageTimestampFormatter.nextRefreshDelay(
          [anchor.subtract(const Duration(days: 3))],
          now: anchor,
        ),
        isNull,
      );
      expect(
        MessageTimestampFormatter.nextRefreshDelay(
          [anchor.subtract(const Duration(seconds: 20))],
          now: anchor,
        ),
        const Duration(seconds: 40),
      );
      expect(
        MessageTimestampFormatter.nextRefreshDelay(
          [anchor.subtract(const Duration(hours: 2, minutes: 15))],
          now: anchor,
        ),
        const Duration(minutes: 45),
      );
      expect(
        MessageTimestampFormatter.nextRefreshDelay(
          [anchor.subtract(const Duration(hours: 30))],
          now: anchor,
        ),
        const Duration(hours: 18),
      );
    });
  });
}
