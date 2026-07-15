import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:web_socket_channel/io.dart';
import 'package:uuid/uuid.dart';
import 'dashscope_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// 公共接口
// ─────────────────────────────────────────────────────────────────────────────

abstract class SttSession {
  Stream<String> get partialText;
  Stream<double> get amplitude;
  Future<String> stop();
  Future<void> cancel();
}

abstract class SttService {
  Future<SttSession> start(String lang);
}

// ─────────────────────────────────────────────────────────────────────────────

class DefaultSttService implements SttService {
  DefaultSttService._();
  static final DefaultSttService instance = DefaultSttService._();

  @override
  Future<SttSession> start(String lang) async {
    final status = await Permission.microphone.request();
    if (!status.isGranted) {
      throw StateError(
        'Microphone permission is required for speech recognition',
      );
    }

    final session = _RecordSttSession(lang: lang);
    try {
      await session._init();
      return session;
    } catch (_) {
      await session.cancel();
      rethrow;
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 阿里云百炼 WebSocket 实时 ASR 流式听写服务
// ─────────────────────────────────────────────────────────────────────────────

class _RecordSttSession implements SttSession {
  final String lang;
  final _recorder = AudioRecorder();
  final _ampCtrl = StreamController<double>.broadcast();
  final _textCtrl = StreamController<String>.broadcast();

  IOWebSocketChannel? _channel;
  StreamSubscription<List<int>>? _micSub;
  StreamSubscription<dynamic>? _wsSub;

  final _taskStarted = Completer<void>();
  final _taskFinished = Completer<void>();
  bool _closed = false;
  Future<String>? _stopFuture;
  Object? _terminalError;
  String _taskId = '';
  String _finalText = '';
  final _transcriptAssembler = SttTranscriptAssembler();
  bool _wsHandshakeCompleted = false;

  _RecordSttSession({required this.lang});

  double _calculatePcmAmplitude(List<int> bytes) {
    if (bytes.isEmpty) return 0.05;
    double sum = 0;
    final int count = bytes.length ~/ 2;
    if (count == 0) return 0.05;

    for (int i = 0; i < count; i++) {
      // PCM 16-bit little-endian
      final int b1 = bytes[i * 2];
      final int b2 = bytes[i * 2 + 1];
      int sample = (b2 << 8) | (b1 & 0xFF);
      if (sample >= 32768) {
        sample -= 65536;
      }
      sum += sample * sample;
    }

    final double rms = math.sqrt(sum / count);
    // 归一化 RMS（0 - 32767）到美观波纹比例 0.04 - 1.0
    final double norm = (rms / 3200.0).clamp(0.04, 1.0);
    return norm;
  }

  Future<void> _init() async {
    debugPrint('[WS-STT] Starting WebSocket STT. Target language: $lang');

    // 1. 请求麦克风权限
    final hasPerm = await Permission.microphone.isGranted;
    if (!hasPerm) {
      final status = await Permission.microphone.request();
      if (!status.isGranted) {
        debugPrint('[WS-STT] Microphone permission denied.');
        throw StateError('Microphone permission denied');
      }
    }

    // 2. 获取阿里云 API Key
    final apiKey = DashScopeConfig.apiKey;
    if (apiKey.isEmpty) {
      debugPrint('[WS-STT] API Key is empty! Cannot start WebSocket.');
      throw StateError('DashScope API key is empty');
    }

    _taskId = const Uuid().v4().replaceAll('-', '').substring(0, 32);
    debugPrint('[WS-STT] Generated task ID: $_taskId');

    // 3. 连接通义千问 ASR WebSocket 终结点
    const url = 'wss://dashscope.aliyuncs.com/api-ws/v1/inference/';
    try {
      debugPrint('[WS-STT] Connecting to DashScope WebSocket...');
      _channel = IOWebSocketChannel.connect(
        Uri.parse(url),
        headers: {'Authorization': 'Bearer $apiKey'},
      );

      // 4. 监听云端 ASR 事件回报
      _wsSub = _channel!.stream.listen(
        (data) async {
          if (_closed) return;
          try {
            final msg = jsonDecode(data as String);
            final event = msg['header']?['event'] as String?;
            debugPrint('[WS-STT] Received event: "$event"');

            if (event == 'task-started') {
              if (_wsHandshakeCompleted) return;
              debugPrint(
                '[WS-STT] Handshake success! Starting mic stream capture...',
              );
              _wsHandshakeCompleted = true;
              try {
                await _startMicStreaming();
                if (!_taskStarted.isCompleted) _taskStarted.complete();
              } catch (e, stackTrace) {
                if (!_taskStarted.isCompleted) {
                  _taskStarted.completeError(e, stackTrace);
                }
              }
            } else if (event == 'result-generated') {
              final sentence = msg['payload']?['output']?['sentence'];
              if (sentence is! Map<String, dynamic>) return;

              final text = sentence['text'] as String? ?? '';
              final sentenceId = (sentence['sentence_id'] as num?)?.toInt();
              final sentenceEnd = sentence['sentence_end'] == true;
              final heartbeat = sentence['heartbeat'] == true;
              debugPrint(
                '[WS-STT] Real-time text output: id=$sentenceId, '
                'final=$sentenceEnd, heartbeat=$heartbeat, text="$text"',
              );

              if (!heartbeat) {
                _finalText = _transcriptAssembler.addResult(
                  sentenceId: sentenceId,
                  text: text,
                  isFinal: sentenceEnd,
                );
                _textCtrl.add(_finalText);
              }
            } else if (event == 'task-finished') {
              debugPrint('[WS-STT] Task finished successfully by server.');
              if (!_taskFinished.isCompleted) _taskFinished.complete();
            } else if (event == 'task-failed') {
              final errMsg = msg['header']?['error_message'] as String?;
              debugPrint('[WS-STT] Cloud ASR failed: $errMsg');
              final error = StateError(errMsg ?? 'Cloud ASR failed');
              _recordTerminalError(error);
            }
          } catch (e) {
            debugPrint('[WS-STT] Failed decoding message frame: $e');
          }
        },
        onError: (e) {
          debugPrint('[WS-STT] WebSocket error event: $e');
          _recordTerminalError(e);
        },
        onDone: () {
          debugPrint('[WS-STT] WebSocket connection closed by remote server.');
          if (_closed || _taskFinished.isCompleted) return;
          final error = StateError(
            'Speech recognition connection closed unexpectedly',
          );
          _recordTerminalError(error);
        },
      );

      // 5. 发送 run-task 握手信令
      final runTaskMessage = {
        'header': {
          'action': 'run-task',
          'task_id': _taskId,
          'streaming': 'duplex',
        },
        'payload': {
          'task_group': 'audio',
          'task': 'asr',
          'function': 'recognition',
          'model': 'fun-asr-realtime',
          'parameters': {
            'sample_rate': 16000,
            'format': 'pcm',
            if (_languageHint case final language?)
              'language_hints': [language],
          },
          'input': {},
        },
      };

      _channel!.sink.add(jsonEncode(runTaskMessage));
      debugPrint('[WS-STT] Run-task handshake packet sent.');
      await _taskStarted.future.timeout(
        const Duration(seconds: 10),
        onTimeout: () =>
            throw TimeoutException('Speech recognition handshake timed out'),
      );
    } catch (e) {
      debugPrint('[WS-STT] Init crashed: $e');
      rethrow;
    }
  }

  Future<void> _startMicStreaming() async {
    try {
      final config = const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
      );
      debugPrint('[WS-STT] Opening raw mic stream via startStream()...');
      final stream = await _recorder
          .startStream(config)
          .timeout(
            const Duration(seconds: 6),
            onTimeout: () {
              throw TimeoutException('Microphone stream start timed out');
            },
          );

      _micSub = stream.listen((bytes) {
        if (_closed) return;

        // 1. 实时计算 PCM 16-bit 振幅
        final amp = _calculatePcmAmplitude(bytes);
        _ampCtrl.add(amp);

        // 2. 实时泵送二进制音频包
        if (_wsHandshakeCompleted && _channel != null) {
          _channel!.sink.add(bytes);
        }
      });
      debugPrint('[WS-STT] PCM capturing active and piping audio to cloud.');
    } catch (e) {
      debugPrint('[WS-STT] Failed starting mic capture stream: $e');
      rethrow;
    }
  }

  @override
  Stream<String> get partialText => _textCtrl.stream;

  @override
  Stream<double> get amplitude => _ampCtrl.stream;

  @override
  Future<String> stop() => _stopFuture ??= _stop();

  String? get _languageHint {
    final code = lang.toLowerCase().split(RegExp('[-_]')).first;
    const supported = {'zh', 'en', 'ja', 'es'};
    return supported.contains(code) ? code : null;
  }

  Future<String> _stop() async {
    if (_closed) return _finalText;

    debugPrint('[WS-STT] Stopping session...');

    try {
      // Stop producing audio before asking the server to finalize the sentence.
      await _micSub?.cancel();
      await _stopRecorderWithTimeout('stop');

      if (_wsHandshakeCompleted && _channel != null) {
        final finishTaskMessage = {
          'header': {
            'action': 'finish-task',
            'task_id': _taskId,
            'streaming': 'duplex',
          },
          'payload': {'input': {}},
        };
        _channel!.sink.add(jsonEncode(finishTaskMessage));
        debugPrint(
          '[WS-STT] Finish-task packet sent. Waiting for final result...',
        );

        try {
          await _taskFinished.future.timeout(const Duration(seconds: 5));
        } on TimeoutException {
          // A partial result is still useful when the server omits task-finished.
          if (_finalText.isEmpty) rethrow;
          debugPrint(
            '[WS-STT] Final event timed out; returning latest partial text.',
          );
        }
        if (_terminalError case final error?) throw error;
      }

      debugPrint(
        '[WS-STT] Session stop complete. Returned text: "$_finalText"',
      );
      return _finalText;
    } finally {
      await _dispose();
    }
  }

  @override
  Future<void> cancel() async {
    if (_closed) return;
    await _dispose();
    debugPrint('[WS-STT] Session cancelled.');
  }

  void _recordTerminalError(Object error) {
    _terminalError ??= error;
    if (!_taskStarted.isCompleted) {
      _taskStarted.completeError(error);
    } else if (!_taskFinished.isCompleted) {
      // Complete normally here so an error cannot become unhandled before
      // stop() starts awaiting the terminal event. stop() throws the stored error.
      _taskFinished.complete();
    }
  }

  Future<void> _dispose() async {
    if (_closed) return;
    _closed = true;
    await _micSub?.cancel();
    await _stopRecorderWithTimeout('dispose');
    await _wsSub?.cancel();
    await _channel?.sink.close();
    if (!_ampCtrl.isClosed) {
      _ampCtrl.add(0.0);
      await _ampCtrl.close();
    }
    if (!_textCtrl.isClosed) await _textCtrl.close();
    await _recorder.dispose();
  }

  Future<void> _stopRecorderWithTimeout(String reason) async {
    try {
      await _recorder.stop().timeout(const Duration(seconds: 3));
    } on TimeoutException {
      debugPrint('[WS-STT] Recorder stop timed out during $reason.');
    } catch (e) {
      debugPrint('[WS-STT] Recorder stop ignored during $reason: $e');
    }
  }
}

/// Builds one transcript from Fun-ASR realtime sentence events.
///
/// Fun-ASR can revise the text of a sentence several times before emitting its
/// final form. [sentenceId] is the stable identity of that sentence, so every
/// update replaces the previous text for that ID instead of being appended.
class SttTranscriptAssembler {
  final Map<int, _SttSentence> _sentences = {};
  int? _fallbackActiveSentenceId;

  String addResult({
    required int? sentenceId,
    required String text,
    required bool isFinal,
  }) {
    final id = _resolveSentenceId(sentenceId, isFinal: isFinal);
    final normalizedText = text.trim();
    final existing = _sentences[id];

    // A final sentence is authoritative. Ignore a late interim packet for the
    // same ID, but allow a repeated final packet to replace it idempotently.
    if (existing?.isFinal == true && !isFinal) return transcript;

    if (normalizedText.isNotEmpty) {
      _sentences[id] = _SttSentence(text: normalizedText, isFinal: isFinal);
    } else if (existing != null && isFinal) {
      _sentences[id] = _SttSentence(text: existing.text, isFinal: true);
    }

    return transcript;
  }

  String get transcript {
    final entries = _sentences.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    var result = '';
    for (final entry in entries) {
      result = _joinTranscript(result, entry.value.text);
    }
    return _normalizeFillers(result).trim();
  }

  int _resolveSentenceId(int? sentenceId, {required bool isFinal}) {
    if (sentenceId != null && sentenceId > 0) return sentenceId;

    final id = _fallbackActiveSentenceId ??= _nextSentenceId();
    if (isFinal) _fallbackActiveSentenceId = null;
    return id;
  }

  int _nextSentenceId() {
    if (_sentences.isEmpty) return 1;
    return _sentences.keys.reduce(math.max) + 1;
  }

  static final _fillerRepetition = RegExp(
    r'(嗯|呃|额|啊|哈|哦|噢|喔|唉|哎|诶|嘛|呢|呀|哟|嗨|咳|那个|这个|然后)\1+',
  );
  static final _onlyFiller = RegExp(
    r'^[\s，,。；;！!？?、~～…·]*'
    r'(?:嗯|呃|额|啊|哈|哦|噢|喔|唉|哎|诶|嘛|呢|呀|哟|嗨|咳|那个|这个|然后)'
    r'(?:[\s，,。；;！!？?、~～…·]*'
    r'(?:嗯|呃|额|啊|哈|哦|噢|喔|唉|哎|诶|嘛|呢|呀|哟|嗨|咳|那个|这个|然后))*'
    r'[\s，,。；;！!？?、~～…·]*$',
  );

  String _normalizeFillers(String text) {
    if (text.isEmpty) return text;
    final collapsed = text.replaceAllMapped(
      _fillerRepetition,
      (match) => match.group(1)!,
    );
    return _onlyFiller.hasMatch(collapsed) ? '' : collapsed;
  }

  String _joinTranscript(String first, String second) {
    final left = first.trim();
    final right = second.trim();
    if (left.isEmpty) return right;
    if (right.isEmpty) return left;

    if (_shouldInsertJoinSpace(left, right)) return '$left $right';
    return '$left$right';
  }

  bool _shouldInsertJoinSpace(String left, String right) {
    final leftCode = left.runes.last;
    final rightCode = right.runes.first;
    if (_isCjkCode(leftCode) || _isCjkCode(rightCode)) return false;
    if (_isLeadingPunctuation(rightCode) || _isTrailingPunctuation(leftCode)) {
      return false;
    }
    return true;
  }

  bool _isCjkCode(int code) =>
      (code >= 0x3400 && code <= 0x9FFF) || (code >= 0xF900 && code <= 0xFAFF);

  bool _isLeadingPunctuation(int code) {
    const chars = '，。！？；：、,.!?;:)]}）】》」』';
    return chars.contains(String.fromCharCode(code));
  }

  bool _isTrailingPunctuation(int code) {
    const chars = '([{（【《「『';
    return chars.contains(String.fromCharCode(code));
  }
}

class _SttSentence {
  final String text;
  final bool isFinal;

  const _SttSentence({required this.text, required this.isFinal});
}
