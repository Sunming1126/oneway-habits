import 'package:speech_to_text/speech_to_text.dart';
import 'package:flutter/foundation.dart';

class SpeechService {
  final SpeechToText _stt = SpeechToText();
  bool _isAvailable = false;

  bool get isListening => _stt.isListening;
  bool get isAvailable => _isAvailable;

  Future<bool> init() async {
    _isAvailable = await _stt.initialize(
      onError: (e) => debugPrint('STT error: $e'),
      debugLogging: false,
    );
    return _isAvailable;
  }

  void startListening({
    required void Function(String text) onResult,
    void Function()? onDone,
  }) {
    if (!_isAvailable) return;
    _stt.listen(
      onResult: (result) => onResult(result.recognizedWords),
      listenFor: const Duration(seconds: 30),
      pauseFor: const Duration(seconds: 3),
      localeId: 'en_US',
      listenOptions: SpeechListenOptions(partialResults: true),
    );
  }

  void stopListening() {
    if (_stt.isListening) _stt.stop();
  }

  /// 简单的时间意图解析
  DateTime? parseTimeIntent(String text) {
    final lower = text.toLowerCase();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    if (lower.contains('tomorrow')) {
      return today.add(const Duration(days: 1, hours: 9));
    }
    if (lower.contains('tonight') || lower.contains('this evening')) {
      return today.add(const Duration(hours: 20));
    }
    if (lower.contains('this morning') || lower.contains('this am')) {
      return today.add(const Duration(hours: 9));
    }
    if (lower.contains('noon') || lower.contains('lunchtime')) {
      return today.add(const Duration(hours: 12));
    }

    final timeRegex = RegExp(
      r'at (\d{1,2})(?::(\d{2}))?\s*(am|pm)?',
      caseSensitive: false,
    );
    final match = timeRegex.firstMatch(text);
    if (match != null) {
      int hour = int.parse(match.group(1)!);
      final min = int.tryParse(match.group(2) ?? '0') ?? 0;
      final period = match.group(3)?.toLowerCase();
      if (period == 'pm' && hour < 12) hour += 12;
      if (period == 'am' && hour == 12) hour = 0;
      return today.add(Duration(hours: hour, minutes: min));
    }

    return null;
  }
}
