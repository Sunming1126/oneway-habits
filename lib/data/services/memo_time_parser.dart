class MemoTimeParser {
  MemoTimeParser._();

  static DateTime? parseDueDate(String transcript, {DateTime? now}) {
    final reference = _minutePrecision(now ?? DateTime.now());
    final text = _normalizeDigits(transcript.trim());
    if (text.isEmpty) return null;

    return _parseChineseRelative(text, reference) ??
        _parseChineseExplicitTime(text, reference) ??
        _parseEnglishRelative(text, reference);
  }

  static DateTime _minutePrecision(DateTime value) {
    return DateTime(
      value.year,
      value.month,
      value.day,
      value.hour,
      value.minute,
    );
  }

  static DateTime _add(DateTime base, Duration duration) {
    final due = base.add(duration);
    return DateTime(due.year, due.month, due.day, due.hour, due.minute);
  }

  static DateTime? _parseChineseRelative(String text, DateTime base) {
    const number = r'[0-9一二两三四五六七八九十百零〇]+';
    const suffix = r'(?:后|以后|之后)';
    const prefix = r'(?:过|再过)';

    final hourMinute = RegExp(
      '($number)\\s*(?:个)?\\s*(?:小时|钟头)\\s*'
      '($number)\\s*(?:分钟|分)\\s*$suffix',
    ).firstMatch(text);
    if (hourMinute != null) {
      final hours = _parseNumber(hourMinute.group(1)!);
      final minutes = _parseNumber(hourMinute.group(2)!);
      if (hours != null && minutes != null) {
        return _add(base, Duration(hours: hours, minutes: minutes));
      }
    }

    final prefixHourMinute = RegExp(
      '$prefix\\s*($number)\\s*(?:个)?\\s*(?:小时|钟头)\\s*'
      '($number)\\s*(?:分钟|分)',
    ).firstMatch(text);
    if (prefixHourMinute != null) {
      final hours = _parseNumber(prefixHourMinute.group(1)!);
      final minutes = _parseNumber(prefixHourMinute.group(2)!);
      if (hours != null && minutes != null) {
        return _add(base, Duration(hours: hours, minutes: minutes));
      }
    }

    final hourAndHalf = RegExp(
      '($number)\\s*(?:个)?半\\s*(?:小时|钟头)\\s*$suffix',
    ).firstMatch(text);
    if (hourAndHalf != null) {
      final hours = _parseNumber(hourAndHalf.group(1)!);
      if (hours != null) {
        return _add(base, Duration(hours: hours, minutes: 30));
      }
    }

    final prefixHourAndHalf = RegExp(
      '$prefix\\s*($number)\\s*(?:个)?半\\s*(?:小时|钟头)',
    ).firstMatch(text);
    if (prefixHourAndHalf != null) {
      final hours = _parseNumber(prefixHourAndHalf.group(1)!);
      if (hours != null) {
        return _add(base, Duration(hours: hours, minutes: 30));
      }
    }

    final halfHour = RegExp('(?:半|半个)\\s*(?:小时|钟头)\\s*$suffix').hasMatch(text);
    final prefixHalfHour = RegExp(
      '$prefix\\s*(?:半|半个)\\s*(?:小时|钟头)',
    ).hasMatch(text);
    if (halfHour || prefixHalfHour) {
      return _add(base, const Duration(minutes: 30));
    }

    final hoursAfter = RegExp(
      '($number)\\s*(?:个)?\\s*(?:小时|钟头)\\s*$suffix',
    ).firstMatch(text);
    if (hoursAfter != null) {
      final hours = _parseNumber(hoursAfter.group(1)!);
      if (hours != null) return _add(base, Duration(hours: hours));
    }

    final prefixHours = RegExp(
      '$prefix\\s*($number)\\s*(?:个)?\\s*(?:小时|钟头)',
    ).firstMatch(text);
    if (prefixHours != null) {
      final hours = _parseNumber(prefixHours.group(1)!);
      if (hours != null) return _add(base, Duration(hours: hours));
    }

    final minutesAfter = RegExp(
      '($number)\\s*(?:分钟|分)\\s*$suffix',
    ).firstMatch(text);
    if (minutesAfter != null) {
      final minutes = _parseNumber(minutesAfter.group(1)!);
      if (minutes != null) return _add(base, Duration(minutes: minutes));
    }

    final prefixMinutes = RegExp(
      '$prefix\\s*($number)\\s*(?:分钟|分)',
    ).firstMatch(text);
    if (prefixMinutes != null) {
      final minutes = _parseNumber(prefixMinutes.group(1)!);
      if (minutes != null) return _add(base, Duration(minutes: minutes));
    }

    final quarterHour =
        RegExp('一刻钟\\s*$suffix').hasMatch(text) ||
        RegExp('$prefix\\s*一刻钟').hasMatch(text);
    if (quarterHour) {
      return _add(base, const Duration(minutes: 15));
    }

    return null;
  }

  static DateTime? _parseChineseExplicitTime(String text, DateTime base) {
    const number = r'[0-9一二两三四五六七八九十百零〇]+';
    const day = r'(今天|今日|明天|后天|大后天)';
    const period = r'(凌晨|早上|上午|中午|下午|傍晚|晚上|今晚|明早)';

    final match = RegExp(
      '(?:$day\\s*)?'
      '(?:$period\\s*)?'
      '($number)\\s*(?:点|:|：)\\s*'
      '(?:(半|一刻|三刻)|($number)\\s*(?:分|分钟)?)?',
    ).firstMatch(text);
    if (match == null) return null;

    final dayToken = match.group(1);
    final periodToken = match.group(2);
    final rawHour = _parseNumber(match.group(3)!);
    if (rawHour == null) return null;

    final minute = _parseMinute(
      marker: match.group(4),
      rawMinute: match.group(5),
    );
    if (minute == null) return null;

    final hour = _normalizeExplicitHour(rawHour, periodToken);
    if (hour == null) return null;

    final offset = _dayOffset(dayToken, periodToken);
    final date = DateTime(
      base.year,
      base.month,
      base.day,
    ).add(Duration(days: offset));
    var due = DateTime(date.year, date.month, date.day, hour, minute);

    if (dayToken == null && due.isBefore(base)) {
      if (periodToken == null && rawHour > 0 && rawHour <= 11) {
        final afternoon = DateTime(
          date.year,
          date.month,
          date.day,
          rawHour + 12,
          minute,
        );
        if (afternoon.isAfter(base)) return afternoon;
      }
      due = due.add(const Duration(days: 1));
    }

    return due;
  }

  static DateTime? _parseEnglishRelative(String text, DateTime base) {
    final lower = text.toLowerCase();
    if (RegExp(r'\b(?:in\s+)?half\s+(?:an\s+)?hour\b').hasMatch(lower)) {
      return _add(base, const Duration(minutes: 30));
    }

    final hourMinute = RegExp(
      r'\b(?:in\s+)?(\d+)\s*(?:hours?|hrs?)\s*(\d+)\s*(?:minutes?|mins?)'
      r'(?:\s*(?:later|from now))?\b',
    ).firstMatch(lower);
    if (hourMinute != null) {
      final hours = int.tryParse(hourMinute.group(1)!);
      final minutes = int.tryParse(hourMinute.group(2)!);
      if (hours != null && minutes != null) {
        return _add(base, Duration(hours: hours, minutes: minutes));
      }
    }

    final minutes = RegExp(
      r'\b(?:in\s+)?(\d+)\s*(?:minutes?|mins?)'
      r'(?:\s*(?:later|from now))?\b',
    ).firstMatch(lower);
    if (minutes != null && _looksRelativeEnglish(lower, minutes)) {
      final value = int.tryParse(minutes.group(1)!);
      if (value != null) return _add(base, Duration(minutes: value));
    }

    final hours = RegExp(
      r'\b(?:in\s+)?(\d+)\s*(?:hours?|hrs?)'
      r'(?:\s*(?:later|from now))?\b',
    ).firstMatch(lower);
    if (hours != null && _looksRelativeEnglish(lower, hours)) {
      final value = int.tryParse(hours.group(1)!);
      if (value != null) return _add(base, Duration(hours: value));
    }

    return null;
  }

  static bool _looksRelativeEnglish(String text, RegExpMatch match) {
    final matched = match.group(0)?.trimLeft() ?? '';
    final before = text.substring(0, match.start).trimRight();
    final after = text.substring(match.end).trimLeft();
    return matched.startsWith('in ') ||
        before.endsWith('in') ||
        after.startsWith('later') ||
        after.startsWith('from now');
  }

  static int? _parseMinute({String? marker, String? rawMinute}) {
    if (marker == '半') return 30;
    if (marker == '一刻') return 15;
    if (marker == '三刻') return 45;
    if (rawMinute == null || rawMinute.trim().isEmpty) return 0;
    final minute = _parseNumber(rawMinute);
    if (minute == null || minute < 0 || minute > 59) return null;
    return minute;
  }

  static int? _normalizeExplicitHour(int hour, String? period) {
    if (hour < 0 || hour > 23) return null;
    switch (period) {
      case '凌晨':
        if (hour == 12) return 0;
        return hour <= 5 ? hour : null;
      case '早上':
      case '上午':
      case '明早':
        if (hour == 12) return 0;
        return hour <= 11 ? hour : null;
      case '中午':
        if (hour == 12) return 12;
        return hour >= 1 && hour <= 2 ? hour + 12 : hour;
      case '下午':
      case '傍晚':
      case '晚上':
      case '今晚':
        if (hour == 12) return 12;
        return hour <= 11 ? hour + 12 : hour;
      default:
        return hour;
    }
  }

  static int _dayOffset(String? dayToken, String? periodToken) {
    if (periodToken == '明早') return 1;
    switch (dayToken) {
      case '明天':
        return 1;
      case '后天':
        return 2;
      case '大后天':
        return 3;
      default:
        return 0;
    }
  }

  static int? _parseNumber(String raw) {
    final normalized = _normalizeDigits(
      raw,
    ).replaceAll('个', '').replaceAll('兩', '两').trim();
    final digitValue = int.tryParse(normalized);
    if (digitValue != null) return digitValue;
    return _parseChineseInteger(normalized);
  }

  static int? _parseChineseInteger(String raw) {
    final text = raw
        .replaceAll('两', '二')
        .replaceAll('〇', '零')
        .replaceAll('幺', '一')
        .trim();
    if (text.isEmpty) return null;

    const digits = {
      '零': 0,
      '一': 1,
      '二': 2,
      '三': 3,
      '四': 4,
      '五': 5,
      '六': 6,
      '七': 7,
      '八': 8,
      '九': 9,
    };
    const units = {'十': 10, '百': 100};

    var result = 0;
    var current = 0;
    var matched = false;
    for (final rune in text.runes) {
      final char = String.fromCharCode(rune);
      final digit = digits[char];
      if (digit != null) {
        current = digit;
        matched = true;
        continue;
      }
      final unit = units[char];
      if (unit != null) {
        result += (current == 0 ? 1 : current) * unit;
        current = 0;
        matched = true;
        continue;
      }
      return null;
    }

    if (!matched) return null;
    return result + current;
  }

  static String _normalizeDigits(String input) {
    var output = input;
    for (var i = 0; i <= 9; i++) {
      output = output.replaceAll(String.fromCharCode(0xFF10 + i), '$i');
    }
    return output.replaceAll('．', '.');
  }
}
