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
  String _committedText = '';
  String _currentSegmentText = '';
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
              final text =
                  msg['payload']?['output']?['sentence']?['text'] as String?;
              debugPrint('[WS-STT] Real-time text output: "$text"');
              if (text != null && text.isNotEmpty) {
                final mergedText = _mergeResultText(text);
                if (mergedText.isNotEmpty) {
                  _textCtrl.add(mergedText);
                }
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
          'parameters': {'sample_rate': 16000, 'format': 'pcm'},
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

  String _mergeResultText(String rawText) {
    final text = rawText.trim();
    if (text.isEmpty) return _finalText;

    final combined = _combinedTranscript;
    if (combined.isEmpty) {
      _currentSegmentText = text;
      return _updateFinalText();
    }

    // Some ASR engines occasionally resend the whole transcript. Treat that as
    // the source of truth instead of appending it as a new sentence.
    if (text.startsWith(combined)) {
      _committedText = '';
      _currentSegmentText = text;
      return _updateFinalText();
    }

    // Shorter partials may arrive while the current segment is being corrected.
    // Keeping the richer transcript avoids text disappearing in the UI.
    if (combined.startsWith(text) || combined.endsWith(text)) {
      return _updateFinalText();
    }

    if (_currentSegmentText.isEmpty) {
      _currentSegmentText = text;
      return _updateFinalText();
    }

    if (text == _currentSegmentText || _currentSegmentText.startsWith(text)) {
      return _updateFinalText();
    }

    if (text.startsWith(_currentSegmentText)) {
      _currentSegmentText = text;
      return _updateFinalText();
    }

    if (_looksLikeSameSegmentCorrection(_currentSegmentText, text)) {
      _currentSegmentText = text;
      return _updateFinalText();
    }

    final overlap = _suffixPrefixOverlap(_currentSegmentText, text);
    if (overlap >= 2) {
      _currentSegmentText += text.substring(overlap);
      return _updateFinalText();
    }

    _commitCurrentSegment();
    _currentSegmentText = text;
    return _updateFinalText();
  }

  String get _combinedTranscript =>
      _joinTranscript(_committedText, _currentSegmentText);

  String _updateFinalText() {
    // 只净化输出（实时流 / _finalText），不触碰内部段合并状态
    // （_mergeResultText 仍用原始文本做纠错与拼接判定）。
    _finalText = _normalizeFillers(_dedupRepeated(_combinedTranscript)).trim();
    return _finalText;
  }

  /// 整句完全重复去重（最后一道防线）。
  ///
  /// 即便句段边界判别漏网，流式 ASR 偶发会把用户重复说的一整句拼成「A A」
  /// （如「今天吃火锅今天吃火锅」）。这里检测「整串恰好由同一单元重复 k 次
  /// （k≥2，单元≥2 字）」并收敛为一份，零误判地修复这种重复。
  /// 与 [_normalizeFillers] 互补：那层处理单字语气词，这层处理完整句重复。
  String _dedupRepeated(String text) {
    if (text.length < 4) return text;
    var current = text;
    for (var loop = 0; loop < 4; loop++) {
      final n = current.length;
      var changed = false;
      // 寻找最短重复单元 A（len>=2），使 current = A * k (k>=2)。
      for (var len = 1; len <= n ~/ 2; len++) {
        if (n % len != 0) continue;
        final unit = current.substring(0, len);
        var allSame = true;
        for (var i = len; i < n; i += len) {
          if (current.substring(i, i + len) != unit) {
            allSame = false;
            break;
          }
        }
        if (allSame && len >= 2) {
          current = unit;
          changed = true;
          break;
        }
      }
      if (!changed) break;
    }
    return current;
  }

  /// 收敛口语语气助词。
  ///
  /// 流式 ASR（fun-asr-realtime）会把思考时的拖音「嗯--」切成多个独立句段，
  /// 拼接后变成「嗯嗯嗯嗯嗯嗯」。这里在最终文本上做两件事：
  ///   1) 连续重复的同一语气助词收敛为一个（嗯嗯嗯 -> 嗯，那个那个 -> 那个）；
  ///   2) 若整段仅剩语气助词与标点/空白，视为无有效内容，返回空串——
  ///      调用方据此走「未检测到语音」分支，而非建一条全是语气词的废记事。
  ///
  /// 只净化输出（实时流 / [_finalText]）；段内合并比较仍使用原始文本，
  /// 因此不影响 [_mergeResultText] 的纠错与拼接判定。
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
      (m) => m.group(1)!,
    );
    if (_onlyFiller.hasMatch(collapsed)) return '';
    return collapsed;
  }

  void _commitCurrentSegment() {
    final segment = _currentSegmentText.trim();
    if (segment.isEmpty) return;
    _committedText = _joinTranscript(_committedText, segment);
    _currentSegmentText = '';
  }

  bool _looksLikeSameSegmentCorrection(String current, String next) {
    final prefixLength = _commonPrefixLength(current, next);
    if (prefixLength >= 4) return true;

    final shorterLength = math.min(current.length, next.length);
    if (shorterLength == 0) return false;
    return prefixLength >= 2 && prefixLength / shorterLength >= 0.6;
  }

  int _commonPrefixLength(String a, String b) {
    final max = math.min(a.length, b.length);
    for (var i = 0; i < max; i++) {
      if (a.codeUnitAt(i) != b.codeUnitAt(i)) return i;
    }
    return max;
  }

  int _suffixPrefixOverlap(String left, String right) {
    final max = math.min(left.length, right.length);
    for (var i = max; i > 0; i--) {
      if (left.endsWith(right.substring(0, i))) return i;
    }
    return 0;
  }

  String _joinTranscript(String first, String second) {
    final left = first.trim();
    final right = second.trim();
    if (left.isEmpty) return right;
    if (right.isEmpty) return left;

    if (_shouldInsertJoinSpace(left, right)) {
      return '$left $right';
    }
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
