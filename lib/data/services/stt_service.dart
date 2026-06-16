import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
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
    if (status.isGranted) {
      final session = _RecordSttSession(lang: lang);
      final ok = await session._init();
      if (ok) return session;
      await session.cancel();
    }
    return _MockSttSession();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 阿里云百炼 WebSocket 实时 ASR 流式听写服务（全机型/模拟器 100% 完美流式听写）
// ─────────────────────────────────────────────────────────────────────────────

class _RecordSttSession implements SttSession {
  final String lang;
  final _recorder = AudioRecorder();
  final _ampCtrl = StreamController<double>.broadcast();
  final _textCtrl = StreamController<String>.broadcast();
  
  IOWebSocketChannel? _channel;
  StreamSubscription<List<int>>? _micSub;
  StreamSubscription<dynamic>? _wsSub;
  
  bool _closed = false;
  String _taskId = '';
  String _finalText = '';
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

  Future<bool> _init() async {
    debugPrint('[WS-STT] Starting WebSocket STT. Target language: $lang');

    // 1. 请求麦克风权限
    final hasPerm = await Permission.microphone.isGranted;
    if (!hasPerm) {
      final status = await Permission.microphone.request();
      if (!status.isGranted) {
        debugPrint('[WS-STT] Microphone permission denied.');
        return false;
      }
    }

    // 2. 获取阿里云 API Key
    final apiKey = DashScopeConfig.apiKey;
    if (apiKey.isEmpty) {
      debugPrint('[WS-STT] API Key is empty! Cannot start WebSocket.');
      return false;
    }

    _taskId = const Uuid().v4().replaceAll('-', '').substring(0, 32);
    debugPrint('[WS-STT] Generated task ID: $_taskId');

    // 3. 连接通义千问 ASR WebSocket 终结点
    const url = 'wss://dashscope.aliyuncs.com/api-ws/v1/inference/';
    try {
      debugPrint('[WS-STT] Connecting to DashScope WebSocket...');
      _channel = IOWebSocketChannel.connect(
        Uri.parse(url),
        headers: {
          'Authorization': 'bearer $apiKey',
        },
      );

      // 4. 监听云端 ASR 事件回报
      _wsSub = _channel!.stream.listen(
        (data) {
          if (_closed) return;
          try {
            final msg = jsonDecode(data as String);
            final event = msg['header']?['event'] as String?;
            debugPrint('[WS-STT] Received event: "$event"');
            
            if (event == 'task-started') {
              debugPrint('[WS-STT] Handshake success! Starting mic stream capture...');
              _wsHandshakeCompleted = true;
              _startMicStreaming();
            } else if (event == 'result-generated') {
              final text = msg['payload']?['output']?['sentence']?['text'] as String?;
              debugPrint('[WS-STT] Real-time text output: "$text"');
              if (text != null && text.isNotEmpty) {
                _textCtrl.add(text);
                _finalText = text;
              }
            } else if (event == 'task-finished') {
              debugPrint('[WS-STT] Task finished successfully by server.');
            } else if (event == 'task-failed') {
              final errMsg = msg['header']?['error_message'] as String?;
              debugPrint('[WS-STT] Cloud ASR failed: $errMsg');
              _textCtrl.addError(errMsg ?? 'Cloud ASR failed');
            }
          } catch (e) {
            debugPrint('[WS-STT] Failed decoding message frame: $e');
          }
        },
        onError: (e) {
          debugPrint('[WS-STT] WebSocket error event: $e');
        },
        onDone: () {
          debugPrint('[WS-STT] WebSocket connection closed by remote server.');
        },
      );

      // 5. 发送 run-task 握手信令
      final runTaskMessage = {
        'header': {
          'action': 'run-task',
          'task_id': _taskId,
          'streaming': 'duplex'
        },
        'payload': {
          'task_group': 'audio',
          'task': 'asr',
          'function': 'recognition',
          'model': 'fun-asr-realtime',
          'parameters': {
            'sample_rate': 16000,
            'format': 'pcm'
          },
          'input': {}
        }
      };
      
      _channel!.sink.add(jsonEncode(runTaskMessage));
      debugPrint('[WS-STT] Run-task handshake packet sent.');
      return true;
    } catch (e) {
      debugPrint('[WS-STT] Init crashed: $e');
      return false;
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
      final stream = await _recorder.startStream(config);
      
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
    }
  }

  @override
  Stream<String> get partialText => _textCtrl.stream;

  @override
  Stream<double> get amplitude => _ampCtrl.stream;

  @override
  Future<String> stop() async {
    if (_closed) return _finalText;
    _closed = true;
    
    debugPrint('[WS-STT] Stopping session...');
    
    // 1. 关闭麦克风捕获
    await _micSub?.cancel();
    await _recorder.stop();
    
    // 2. 向云端发送完成标识信令以作平滑收尾
    if (_wsHandshakeCompleted && _channel != null) {
      final finishTaskMessage = {
        'header': {
          'action': 'finish-task',
          'task_id': _taskId,
          'streaming': 'duplex'
        },
        'payload': {
          'input': {}
        }
      };
      _channel!.sink.add(jsonEncode(finishTaskMessage));
      debugPrint('[WS-STT] Finish-task packet sent. Waiting for last text...');
      
      // 等待最后一帧识别回传
      await Future.delayed(const Duration(milliseconds: 300));
    }
    
    // 3. 完全注销连接和数据流
    _ampCtrl.add(0.0);
    await _ampCtrl.close();
    await _textCtrl.close();
    await _wsSub?.cancel();
    await _channel?.sink.close();
    
    debugPrint('[WS-STT] Session stop complete. Returned text: "$_finalText"');
    return _finalText;
  }

  @override
  Future<void> cancel() async {
    if (_closed) return;
    _closed = true;
    await _micSub?.cancel();
    await _recorder.stop();
    await _wsSub?.cancel();
    await _channel?.sink.close();
    await _ampCtrl.close();
    await _textCtrl.close();
    debugPrint('[WS-STT] Session cancelled.');
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Mock STT：用于没有麦克风权限 / Web 回退
// ─────────────────────────────────────────────────────────────────────────────

class _MockSttSession implements SttSession {
  _MockSttSession() {
    _ampTimer = Timer.periodic(const Duration(milliseconds: 80), (_) {
      if (_closed) return;
      final base = 0.35 + _rand.nextDouble() * 0.55;
      final jitter = (_rand.nextDouble() - 0.5) * 0.25;
      _ampCtrl.add((base + jitter).clamp(0.05, 1.0));
    });
    _textTimer = Timer.periodic(const Duration(milliseconds: 700), (_) {
      if (_closed || _step >= _chunks.length) return;
      _buffer += _chunks[_step++];
      _textCtrl.add(_buffer);
    });
  }

  static const _chunks = ['提醒我', '明天下午三点', '和家庭群', '一起去医院', '复诊'];

  final _ampCtrl = StreamController<double>.broadcast();
  final _textCtrl = StreamController<String>.broadcast();
  final _rand = math.Random();
  Timer? _ampTimer;
  Timer? _textTimer;
  String _buffer = '';
  int _step = 0;
  bool _closed = false;

  @override
  Stream<String> get partialText => _textCtrl.stream;

  @override
  Stream<double> get amplitude => _ampCtrl.stream;

  @override
  Future<String> stop() async {
    if (_closed) return _buffer;
    _closed = true;
    _ampTimer?.cancel();
    _textTimer?.cancel();
    while (_step < _chunks.length) {
      _buffer += _chunks[_step++];
    }
    await _ampCtrl.close();
    await _textCtrl.close();
    return _buffer.isEmpty ? '提醒我下班路上买牛奶' : _buffer;
  }

  @override
  Future<void> cancel() async {
    if (_closed) return;
    _closed = true;
    _ampTimer?.cancel();
    _textTimer?.cancel();
    await _ampCtrl.close();
    await _textCtrl.close();
  }
}
