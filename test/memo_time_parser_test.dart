import 'package:flutter_test/flutter_test.dart';
import 'package:chatbill/data/services/memo_time_parser.dart';

void main() {
  group('MemoTimeParser', () {
    final now = DateTime(2026, 6, 24, 8, 30, 45);

    test('parses half hour reminders from current local time', () {
      expect(
        MemoTimeParser.parseDueDate('半小时后提醒我收被子', now: now),
        DateTime(2026, 6, 24, 9),
      );
    });

    test('parses minute based reminders', () {
      expect(
        MemoTimeParser.parseDueDate('30分钟后提醒我收被子', now: now),
        DateTime(2026, 6, 24, 9),
      );
      expect(
        MemoTimeParser.parseDueDate('过二十分钟提醒我开会', now: now),
        DateTime(2026, 6, 24, 8, 50),
      );
    });

    test('parses hour and minute combinations', () {
      expect(
        MemoTimeParser.parseDueDate('1小时20分钟后提醒我出门', now: now),
        DateTime(2026, 6, 24, 9, 50),
      );
      expect(
        MemoTimeParser.parseDueDate('两个半小时后提醒我', now: now),
        DateTime(2026, 6, 24, 11),
      );
    });

    test('parses explicit Chinese clock times', () {
      expect(
        MemoTimeParser.parseDueDate('下午三点提醒我开会', now: now),
        DateTime(2026, 6, 24, 15),
      );
      expect(
        MemoTimeParser.parseDueDate('明天6:20提醒我去吃饭', now: now),
        DateTime(2026, 6, 25, 6, 20),
      );
    });

    test('uses the next upcoming half-day for ambiguous clock times', () {
      final evening = DateTime(2026, 6, 25, 17, 56);
      expect(
        MemoTimeParser.parseDueDate('6:20提醒我去吃饭', now: evening),
        DateTime(2026, 6, 25, 18, 20),
      );
    });
  });
}
