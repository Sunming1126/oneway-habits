import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../../core/constants/app_colors.dart';
import '../../core/locale/l10n_extension.dart';
import '../../core/locale/locale_service.dart';
import '../../core/locale/task_format.dart';
import '../../l10n/app_localizations.dart';
import '../../data/models/task_model.dart';
import '../../data/models/journal_model.dart';
import '../../data/services/cloud_service.dart';
import '../../data/services/database_service.dart';
import '../../data/services/notification_service.dart';
import '../../data/services/session_service.dart';
import '../../data/services/stt_service.dart';
import '../../data/services/dashscope_service.dart';
import '../../data/services/llm_service.dart';
import '../../data/services/quota_service.dart';
import '../../data/services/subscription_manager.dart';
import '../../data/services/theme_service.dart';
import '../widgets/memo_confirm_sheet.dart';
import '../widgets/add_task_sheet.dart';
import '../widgets/expense_confirm_sheet.dart';
import '../widgets/journal_confirm_sheet.dart';
import '../widgets/app_toast.dart';
import '../widgets/mood_picker.dart';
import '../widgets/sheet_surface.dart';
import '../widgets/paywall_dialog.dart';
import '../widgets/guide_overlay.dart';
import '../widgets/glass_container.dart';
import '../widgets/liquid_glass_navigation_bar.dart';
import 'home/home_screen.dart';
import 'habits/habit_dashboard_screen.dart';
import 'profile/profile_screen.dart';

const _journalMediaChannel = MethodChannel('com.screenremind/journal_media');

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final _db = DatabaseService.instance;
  final _homeReloadNotifier = ValueNotifier<int>(0);
  final _journalReloadNotifier = ValueNotifier<int>(0);
  // Tab 1 是「习惯」仪表盘；这两个 notifier 驱动它的刷新/添加。
  // 旧名 _expense* 保留语义历史：语音分类若命中 expense 仍会 bump reload，
  // 只是触发的页面已由记账改为习惯（harmless，记账数据保留在本地/云端）。
  final _habitReloadNotifier = ValueNotifier<int>(0);
  final _habitAddNotifier = ValueNotifier<int>(0);
  int _index = 0;
  int _recordTabIndex = 0;

  // Voice recording state
  bool _recording = false;
  bool _startingRecording = false;
  bool _finishRequested = false;
  bool _cancelRequested = false;
  bool _stoppingRecording = false;
  bool _isCancelZone = false;
  bool _processing = false;
  double _amp = 0.2;
  String _recText = '';
  String _finalRecText = '';
  String? _recError;
  int _recSeconds = 0;
  DateTime _recStartTime = DateTime.now();
  DateTime? _recordingEndedAt;
  SttSession? _session;
  StreamSubscription<double>? _ampSub;
  StreamSubscription<String>? _textSub;
  Timer? _countdownTimer;
  Timer? _recordingStartupTimer;
  int _recordingToken = 0;

  static const _quickRecordChannel = MethodChannel(
    'com.screenremind/quick_record',
  );

  void _initQuickRecord() {
    _quickRecordChannel.setMethodCallHandler((call) async {
      if (call.method == 'trigger') {
        _triggerQuickRecord();
      }
    });
    // 延迟 600ms 避开启动过渡动画冷启动检测
    Future.delayed(const Duration(milliseconds: 600), () {
      _quickRecordChannel
          .invokeMethod<bool>('check')
          .then((val) {
            if (val == true) {
              _triggerQuickRecord();
            }
          })
          // iOS 端未实现此 channel 时会抛 MissingPluginException；忽略即可，
          // 不要让它变成 unhandled future error 污染日志。
          .catchError((Object _) {});
    });
  }

  void _triggerQuickRecord() {
    if (mounted && !_recording && !_processing) {
      _startRecording();
    }
  }

  void _showQuotaPaywall() {
    PaywallDialog.show(
      context,
      SubscriptionManager.instance,
      QuotaService.instance.status,
      reason: PaywallEntryReason.quotaExceeded,
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initQuickRecord();
    // Start Dart-side reminder polling — much more reliable than AlarmManager
    // on MIUI/HyperOS. Fires every 30 s and shows immediate notifications.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      NotificationService.instance.startReminderPolling();
      DatabaseService.instance.refreshLockScreenLiveActivity();
      GuideOverlay.checkAndShow(context);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    NotificationService.instance.stopReminderPolling();
    _homeReloadNotifier.dispose();
    _journalReloadNotifier.dispose();
    _habitReloadNotifier.dispose();
    _habitAddNotifier.dispose();
    _countdownTimer?.cancel();
    _recordingStartupTimer?.cancel();
    _ampSub?.cancel();
    _textSub?.cancel();
    _session?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        SessionService.instance.isLoggedIn) {
      // Renewals and expirations may happen while the app is backgrounded.
      unawaited(QuotaService.instance.refreshForCurrentUser());
    }
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      if (_recording) {
        _cancelRecording();
      }
    }
  }

  List<Widget> _buildScreens() {
    final user = SessionService.instance.currentUser;
    final isLoggedIn = SessionService.instance.isLoggedIn;
    final userId = user?.id ?? 'anonymous';
    return [
      HomeScreen(
        key: ValueKey('home-$userId'),
        reloadTrigger: _homeReloadNotifier,
      ),
      HabitDashboardScreen(
        key: ValueKey('habits-$userId'),
        reloadTrigger: _habitReloadNotifier,
        addTrigger: _habitAddNotifier,
      ),
      _RecordScreen(
        key: ValueKey('record-$userId'),
        initialTab: _recordTabIndex,
        onTabChanged: (tab) {
          setState(() => _recordTabIndex = tab);
        },
        journalReloadNotifier: _journalReloadNotifier,
      ),
      ProfileScreen(
        key: ValueKey('profile-$userId'),
        user: user,
        isLoggedIn: isLoggedIn,
        onLogin: () async {
          if (SessionService.instance.isLoggedIn) {
            await SessionService.instance.logout();
          }
          if (!mounted) return;
          Navigator.of(context).pushReplacementNamed('/welcome');
        },
        onProfileUpdated: () => setState(() {}),
      ),
    ];
  }

  // ─── Voice Recording ──────────────────────────────────────

  static const _maxRecordSeconds = 60;

  Future<bool> _hasVoiceNetwork() async {
    try {
      final addresses = await InternetAddress.lookup(
        'dashscope.aliyuncs.com',
      ).timeout(const Duration(milliseconds: 1800));
      return addresses.any((address) => address.rawAddress.isNotEmpty);
    } on SocketException {
      return false;
    } on TimeoutException {
      return true;
    } catch (_) {
      return true;
    }
  }

  bool _looksLikeNetworkError(Object error) {
    final text = error.toString().toLowerCase();
    return text.contains('socketexception') ||
        text.contains('failed host lookup') ||
        text.contains('network is unreachable') ||
        text.contains('network unreachable') ||
        text.contains('connection refused') ||
        text.contains('connection failed') ||
        text.contains('connection closed') ||
        text.contains('websocket');
  }

  void _showVoiceProblemToast({
    required String message,
    IconData icon = Icons.error_outline_rounded,
    Duration duration = const Duration(milliseconds: 2200),
  }) {
    if (!mounted) return;
    showAppToast(context, message: message, icon: icon, duration: duration);
  }

  void _showVoiceNoNetworkToast() {
    _showVoiceProblemToast(
      message: context.l10n.voiceNoNetwork,
      icon: Icons.wifi_off_rounded,
    );
  }

  void _showRecognitionFailedToast() {
    _showVoiceProblemToast(
      message: context.l10n.recognitionFailed,
      icon: Icons.error_outline_rounded,
    );
  }

  Future<void> _startRecording() async {
    if (!SessionService.instance.isLoggedIn) {
      HapticFeedback.lightImpact();
      _showVoiceProblemToast(
        message: context.l10n.voiceLoginRequired,
        icon: Icons.lock_outline_rounded,
      );
      return;
    }
    final status = QuotaService.instance.status;
    if (!status.canRecord) {
      _showQuotaPaywall();
      return;
    }

    if (!await _hasVoiceNetwork()) {
      HapticFeedback.lightImpact();
      if (mounted) _showVoiceNoNetworkToast();
      return;
    }

    HapticFeedback.mediumImpact();
    _recStartTime = DateTime.now();
    _recordingEndedAt = null;
    _finishRequested = false;
    _cancelRequested = false;
    _stoppingRecording = false;
    _startingRecording = true;
    final token = ++_recordingToken;
    setState(() {
      _recording = true;
      _recText = '';
      _finalRecText = '';
      _recError = null;
    });
    _recordingStartupTimer?.cancel();
    _recordingStartupTimer = Timer(const Duration(seconds: 12), () async {
      if (!mounted || token != _recordingToken || !_startingRecording) return;
      debugPrint('[Voice] STT startup timed out.');
      _cancelRequested = true;
      _startingRecording = false;
      _resetRecording();
      if (!mounted) return;
      if (await _hasVoiceNetwork()) {
        if (mounted) _showRecognitionFailedToast();
      } else if (mounted) {
        _showVoiceNoNetworkToast();
      }
    });

    final locale = LocaleService.instance.localeCode;
    try {
      final s = await DefaultSttService.instance.start(locale);
      _recordingStartupTimer?.cancel();
      if (!mounted) {
        await s.cancel();
        return;
      }
      if (token != _recordingToken || _cancelRequested || !_recording) {
        await s.cancel();
        return;
      }

      _session = s;
      _startingRecording = false;
      _ampSub = s.amplitude.listen((v) {
        if (mounted) {
          setState(() => _amp = v);
        }
      });
      _textSub = s.partialText.listen((v) {
        if (!mounted) return;
        if (_stoppingRecording) {
          if (v != '[processing]') {
            setState(() => _recText = v);
          }
          return;
        }
        if (v == '[processing]') {
          setState(() => _processing = true);
        } else {
          setState(() {
            _recText = v;
            _processing = false;
          });
        }
      });

      if (_cancelRequested) {
        await _cancelRecording();
        return;
      }

      _recSeconds = 0;
      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _processing) return;
        setState(() {
          if (_recSeconds < _maxRecordSeconds) _recSeconds++;
        });
        if (_recSeconds >= _maxRecordSeconds) {
          _countdownTimer?.cancel();
          _finishRecording();
        }
      });

      if (_finishRequested) {
        await _finishRecording();
      }
    } catch (e) {
      debugPrint('[Voice] STT start error: $e');
      _recordingStartupTimer?.cancel();
      if (token != _recordingToken) return;
      final wasCancelled = _cancelRequested;
      _startingRecording = false;
      if (!mounted) return;
      _resetRecording();
      if (!wasCancelled) {
        final isNetworkError =
            _looksLikeNetworkError(e) || !await _hasVoiceNetwork();
        if (!mounted) return;
        if (isNetworkError) {
          _showVoiceNoNetworkToast();
        } else {
          _showRecognitionFailedToast();
        }
      }
    }
  }

  void _onMicDrag(double verticalRatio) {
    setState(() => _isCancelZone = verticalRatio > 0.25);
  }

  Future<void> _finishRecording() async {
    if (_startingRecording) {
      _finishRequested = true;
      _recordingEndedAt ??= DateTime.now();
      return;
    }
    if (_session == null) {
      _resetRecording();
      return;
    }
    if (_stoppingRecording) return;
    _stoppingRecording = true;
    _countdownTimer?.cancel();

    // 校验按压时长防止误触 (低于 600 毫秒判定为说话时间太短)
    final endedAt = _recordingEndedAt ?? DateTime.now();
    final durationMs = endedAt.difference(_recStartTime).inMilliseconds;
    if (durationMs < 600) {
      await _safeCancelSession();
      await _ampSub?.cancel();
      await _textSub?.cancel();
      HapticFeedback.lightImpact(); // 轻微物理震动反馈
      _resetRecording();

      if (mounted) {
        final l10n = AppLocalizations.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.transparent,
            elevation: 0,
            padding: EdgeInsets.zero,
            margin: EdgeInsets.fromLTRB(
              22,
              0,
              22,
              MediaQuery.of(context).padding.bottom + 96,
            ),
            duration: const Duration(milliseconds: 1700),
            content: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 13,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: AppColors.accent.withValues(alpha: 0.20),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.accent.withValues(alpha: 0.12),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.accent.withValues(alpha: 0.12),
                        ),
                        child: Icon(
                          Icons.touch_app_rounded,
                          color: AppColors.accent,
                          size: 19,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          l10n.speakTooShort,
                          style: const TextStyle(
                            color: AppColors.fg,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }
      return;
    }

    setState(() {
      _processing = true;
      _isCancelZone = false;
      _amp = 0.2;
    });
    final voiceTarget = _voiceParseTargetForCurrentTab();
    var fallbackVoiceText = _recText.replaceAll('[processing]', '').trim();
    try {
      final transcript = await _session!.stop().timeout(
        const Duration(seconds: 12),
        onTimeout: () {
          throw TimeoutException('Speech recognition stop timed out');
        },
      );
      await _ampSub?.cancel();
      await _textSub?.cancel();
      // 清理设备 STT 可能产生的 [processing] 标记
      final cleanDeviceText = _recText.replaceAll('[processing]', '').trim();
      final input = transcript.isNotEmpty ? transcript : cleanDeviceText;
      fallbackVoiceText = input.isNotEmpty ? input : fallbackVoiceText;
      if (input.isEmpty) {
        setState(() {
          _processing = false;
          _recError = context.l10n.noSpeechDetected;
        });
        return;
      }
      if (mounted) {
        setState(() {
          _recText = input;
          _finalRecText = input;
        });
      }
      debugPrint('[Voice] Input for LLM: "$input"');
      // ── Intent classification: ask LLM if this is memo, expense, or journal ──
      final result = await DashScopeLlmService.instance.classifyAndParse(
        input,
        groups: const [],
        locale: LocaleService.instance.localeCode,
        target: voiceTarget,
      );

      _resetRecording();
      if (!mounted) return;

      if (result.intent == IntentType.journal) {
        // ── Route to journal confirm ──
        final saved = await JournalConfirmSheet.show(
          context,
          content: result.journal.content,
          journalDate: result.journal.journalDate,
        );
        if (saved == true && mounted) {
          // recordUsage() 内部会 await 一个网络 POST(/api/voice/record)，
          // 若这里 await 它，会阻塞 _journalReloadNotifier.value++，
          // 导致保存后列表刷新被网络往返卡住（表现：晚约 1s 才显示新记事）。
          // 配额只关心最终一致，无需阻塞 UI 刷新，改为 fire-and-forget。
          unawaited(QuotaService.instance.recordUsage());
          _journalReloadNotifier.value++;
          setState(() => _index = 2);
        }
      } else if (result.intent == IntentType.expense) {
        // ── Route to expense confirm ──
        final saved = await ExpenseConfirmSheet.show(
          context,
          amount: result.expense.amount,
          currency: result.expense.currency ?? _defaultExpenseCurrency(),
          category: result.expense.category,
          description: result.expense.description,
          expenseDate: result.expense.expenseDate,
          isAsset: result.expense.isAsset,
          assetName: result.expense.assetName,
          assetValue: result.expense.assetValue,
          notes: result.expense.notes,
        );
        if (saved == true && mounted) {
          unawaited(QuotaService.instance.recordUsage());
          _habitReloadNotifier.value++;
          setState(() => _index = 1);
        }
      } else {
        // ── Route to memo confirm ──
        final saved = await MemoConfirmSheet.show(
          context,
          result.memo.copyWith(
            title: result.memo.title.isEmpty
                ? result.memo.notes
                : result.memo.title,
          ),
        );
        if (saved == true && mounted) {
          unawaited(QuotaService.instance.recordUsage());
          _homeReloadNotifier.value++;
          setState(() => _index = 0);
        }
      }
    } catch (e) {
      debugPrint('[Voice] Error: $e');
      await _safeCancelSession();
      _resetRecording();

      // 离线弱网无感平滑降级（KISS / 离线优先最佳实践）
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        showAppToast(
          context,
          message: l10n.networkWeakManual,
          icon: Icons.wifi_off_rounded,
          duration: const Duration(milliseconds: 2200),
        );

        await _showVoiceFallbackForTarget(
          voiceTarget,
          partialPrefill: fallbackVoiceText,
        );
      }
    }
  }

  VoiceParseTarget _voiceParseTargetForCurrentTab() {
    switch (_index) {
      case 0:
        return VoiceParseTarget.memo;
      case 1:
        // Tab 1 已改为「习惯」仪表盘（本地数据），语音不再强制按记账解析，
        // 改为 auto 自动分类（用户若提及消费仍可命中 expense，记账数据保留）。
        return VoiceParseTarget.auto;
      case 2:
        return VoiceParseTarget.journal;
      default:
        return VoiceParseTarget.auto;
    }
  }

  Future<void> _showVoiceFallbackForTarget(
    VoiceParseTarget target, {
    required String partialPrefill,
  }) async {
    if (!mounted) return;
    final text = partialPrefill.isNotEmpty ? partialPrefill : null;
    if (target == VoiceParseTarget.expense) {
      final saved = await ExpenseConfirmSheet.show(
        context,
        amount: 0,
        currency: _defaultExpenseCurrency(),
        category: 'other',
        description: text,
        expenseDate: DateTime.now(),
        notes: partialPrefill,
      );
      if (saved == true && mounted) {
        unawaited(QuotaService.instance.recordUsage());
        _habitReloadNotifier.value++;
        setState(() => _index = 1);
      }
      return;
    }

    if (target == VoiceParseTarget.journal) {
      final saved = await JournalConfirmSheet.show(
        context,
        content: partialPrefill,
        journalDate: DateTime.now(),
      );
      if (saved == true && mounted) {
        unawaited(QuotaService.instance.recordUsage());
        _journalReloadNotifier.value++;
        setState(() => _index = 2);
      }
      return;
    }

    final userId = SessionService.instance.currentUserId;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.22),
      builder: (_) => AddTaskSheet(
        groups: const [],
        prefillText: text,
        onAdd: (title, priority, groupId, dueDate) async {
          final task = TaskModel(
            id: const Uuid().v4(),
            title: title,
            priority: priority,
            dueDate: dueDate,
            createdBy: userId,
            createdAt: DateTime.now(),
          );
          await DatabaseService.instance.insertTask(task);
          _homeReloadNotifier.value++;
          if (mounted) setState(() => _index = 0);
        },
      ),
    );
  }

  String _defaultExpenseCurrency() {
    final locale = LocaleService.instance.localeCode;
    if (locale == 'zh') return 'CNY';
    if (locale == 'ja') return 'JPY';
    return 'USD';
  }

  /// Tab 1（习惯仪表盘）导航标签，按当前语言内联返回，避免改动 l10n 资源。
  String get _habitNavLabel {
    final lang = LocaleService.instance.localeCode;
    if (lang == 'en') return 'Habits';
    if (lang == 'ja') return '習慣';
    if (lang == 'es') return 'Hábitos';
    return '习惯';
  }

  Future<void> _cancelRecording() async {
    if (_startingRecording) {
      _cancelRequested = true;
      _recordingEndedAt ??= DateTime.now();
      _resetRecording();
      return;
    }
    await _safeCancelSession();
    await _ampSub?.cancel();
    await _textSub?.cancel();
    _countdownTimer?.cancel();
    _resetRecording();
  }

  Future<void> _safeCancelSession() async {
    final session = _session;
    if (session == null) return;
    try {
      await session.cancel().timeout(const Duration(seconds: 3));
    } catch (e) {
      debugPrint('[Voice] Cancel session ignored after timeout/error: $e');
    }
  }

  void _dismissError() => _resetRecording();

  void _showAddTaskDialog() {
    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.22),
      builder: (_) => AddTaskSheet(
        groups: const [],
        onAdd: (title, priority, groupId, dueDate) async {
          final task = TaskModel(
            id: const Uuid().v4(),
            title: title,
            priority: priority,
            dueDate: dueDate,
            createdBy: SessionService.instance.currentUserId,
            createdAt: DateTime.now(),
          );
          await _db.insertTask(task);
          if (task.dueDate != null) {
            NotificationService.instance.scheduleTaskReminder(
              taskId: task.id,
              taskTitle: task.title,
              dueDate: task.dueDate!,
            );
          }
          _homeReloadNotifier.value++;
        },
      ),
    );
  }

  void _showManualInputDialog() {
    JournalConfirmSheet.show(context, content: '', journalDate: DateTime.now())
        .then((saved) async {
          if (saved == true && mounted) {
            unawaited(QuotaService.instance.recordUsage());
            _journalReloadNotifier.value++;
          }
        })
        .catchError((e) {
          debugPrint('[Manual] error saving journal: $e');
          if (mounted) {
            setState(() => _recError = context.l10n.noteRecordSaveFailedRetry);
          }
        });
  }

  void _resetRecording() {
    _countdownTimer?.cancel();
    _recordingStartupTimer?.cancel();
    _recordingToken++;
    setState(() {
      _recording = false;
      _startingRecording = false;
      _finishRequested = false;
      _cancelRequested = false;
      _stoppingRecording = false;
      _isCancelZone = false;
      _processing = false;
      _amp = 0.2;
      _recText = '';
      _finalRecText = '';
      _recError = null;
      _recSeconds = 0;
      _recordingEndedAt = null;
      _session = null;
    });
  }

  void _onNavTap(int i) {
    if (i == 0 && _index != 0) _homeReloadNotifier.value++;
    setState(() => _index = i);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final bottom = MediaQuery.of(context).padding.bottom;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          const _AppBackground(),
          IndexedStack(index: _index, children: _buildScreens()),
          _DraggableLiquidActionButton(
            visible: _index <= 2 && !_recording && !_processing,
            onTap: _handleQuickActionTap,
          ),
          // 悬浮毛玻璃导航栏
          _buildFloatingNav(context, l10n, bottom),
          if (_recording) _buildRecordOverlay(),
        ],
      ),
    );
  }

  void _handleQuickActionTap() {
    switch (_index) {
      case 0:
        _showAddTaskDialog();
        break;
      case 1:
        _habitAddNotifier.value++;
        break;
      case 2:
        _showManualInputDialog();
        break;
    }
  }

  Widget _buildFloatingNav(
    BuildContext context,
    AppLocalizations l10n,
    double bottomInset,
  ) {
    return Positioned(
      // Other Stack children (the add/mic FABs) appear conditionally. Keep the
      // navigation element stable when those siblings are inserted or removed,
      // otherwise Flutter recreates it and discards the lens animation state.
      key: const ValueKey('main-liquid-glass-navigation'),
      bottom: bottomInset + 10,
      left: 16,
      right: 16,
      child: SizedBox(
        height: 64,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: LiquidGlassNavigationBar(
                currentIndex: _index,
                selectedColor: AppColors.accent,
                onTap: _onNavTap,
                items: [
                  LiquidGlassNavigationItem(
                    icon: Icons.check_circle_outline_rounded,
                    selectedIcon: Icons.check_circle_rounded,
                    label: l10n.navToday,
                  ),
                  LiquidGlassNavigationItem(
                    icon: Icons.local_fire_department_outlined,
                    selectedIcon: Icons.local_fire_department_rounded,
                    label: _habitNavLabel,
                  ),
                  LiquidGlassNavigationItem(
                    icon: Icons.auto_stories_rounded,
                    label: l10n.navJournal,
                  ),
                  LiquidGlassNavigationItem(
                    icon: Icons.person_outline_rounded,
                    selectedIcon: Icons.person_rounded,
                    label: l10n.navProfile,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            _MicFab(
              visible: !_processing || _recording || _startingRecording,
              enabled: !_stoppingRecording && !_processing,
              onMicStart: _startRecording,
              onMicDrag: _onMicDrag,
              onMicEnd: () {
                if (_isCancelZone) {
                  _cancelRecording();
                } else {
                  _finishRecording();
                }
              },
              onMicCancel: _cancelRecording,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecordOverlay() {
    final l10n = context.l10n;
    final remain = _maxRecordSeconds - _recSeconds;
    final isFinalizing =
        (_processing || _stoppingRecording) && _recError == null;
    final showCountdown = remain <= 10 && !isFinalizing;
    final bottom = MediaQuery.of(context).padding.bottom;
    final finalText = _finalRecText.trim();
    final text = isFinalizing
        ? (finalText.isEmpty ? context.l10n.voiceProcessingFinal : finalText)
        : _recError != null
        ? _recError!
        : (_recText.isEmpty || _recText == '[processing]')
        ? (_isCancelZone
              ? context.l10n.voiceCancelHint
              : context.l10n.voiceListeningHint)
        : _recText;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          GestureDetector(
            onTap: () {
              if (_recError != null) {
                _dismissError();
              } else if (_recording && !_processing) {
                _finishRecording();
              }
            },
            behavior: HitTestBehavior.opaque,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              color: _isCancelZone
                  ? AppColors.accentRed.withValues(alpha: 0.055)
                  : Colors.black.withValues(alpha: 0.08),
            ),
          ),
          Positioned(
            left: 34,
            right: 16,
            bottom: bottom + 96,
            child: _VoiceDockCapsule(
              text: text,
              status: _recError != null
                  ? context.l10n.voiceError
                  : _isCancelZone
                  ? context.l10n.voiceCancelled
                  : isFinalizing
                  ? l10n.analyzing
                  : context.l10n.voiceHearing,
              hint: _recError != null
                  ? l10n.tapToDismiss
                  : _isCancelZone
                  ? context.l10n.voiceMoveBack
                  : showCountdown
                  ? context.l10n.voiceRemainingSec(remain)
                  : context.l10n.voiceReleaseHint,
              amp: _amp,
              isCancel: _isCancelZone,
              isProcessing: isFinalizing,
              hasError: _recError != null,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Shared Draggable Quick Action Button ───────────────────

class _DraggableLiquidActionButton extends StatefulWidget {
  final bool visible;
  final VoidCallback onTap;

  const _DraggableLiquidActionButton({
    required this.visible,
    required this.onTap,
  });

  @override
  State<_DraggableLiquidActionButton> createState() =>
      _DraggableLiquidActionButtonState();
}

class _DraggableLiquidActionButtonState
    extends State<_DraggableLiquidActionButton> {
  static const double _buttonSize = 58;
  static const double _screenMargin = 16;
  static const double _bottomNavClearance = 88;
  static const _prefKeyX = 'shared_quick_action_x_ratio_v1';
  static const _prefKeyY = 'shared_quick_action_y_ratio_v1';

  Offset? _position;
  double? _savedXRatio;
  double? _savedYRatio;
  Offset _lastDragDelta = Offset.zero;
  bool _dragging = false;
  bool _snapPulse = false;
  int _snapSide = 1;

  @override
  void initState() {
    super.initState();
    _loadSavedPosition();
  }

  Future<void> _loadSavedPosition() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _savedXRatio = prefs.getDouble(_prefKeyX);
      _savedYRatio = prefs.getDouble(_prefKeyY);
      _position = null;
    });
  }

  Rect _movementBounds(MediaQueryData media) {
    final maxX = math.max(
      _screenMargin,
      media.size.width - _screenMargin - _buttonSize,
    );
    final maxY = math.max(
      media.padding.top + _screenMargin,
      media.size.height -
          media.padding.bottom -
          _bottomNavClearance -
          _buttonSize,
    );
    return Rect.fromLTRB(
      _screenMargin,
      media.padding.top + _screenMargin,
      maxX,
      maxY,
    );
  }

  Offset _defaultPosition(Rect bounds) => Offset(bounds.right, bounds.bottom);

  Offset _clampToBounds(Offset position, Rect bounds) {
    return Offset(
      position.dx.clamp(bounds.left, bounds.right).toDouble(),
      position.dy.clamp(bounds.top, bounds.bottom).toDouble(),
    );
  }

  Offset _resolvedPosition(Rect bounds) {
    final savedX = _savedXRatio;
    final savedY = _savedYRatio;
    final current = _position;

    if (current != null) return _clampToBounds(current, bounds);
    if (savedX != null && savedY != null) {
      return _clampToBounds(
        Offset(
          bounds.left + (bounds.right - bounds.left) * savedX.clamp(0.0, 1.0),
          bounds.top + (bounds.bottom - bounds.top) * savedY.clamp(0.0, 1.0),
        ),
        bounds,
      );
    }
    return _defaultPosition(bounds);
  }

  Offset _nearestEdgeTarget(Offset position, Rect bounds) {
    final current = _clampToBounds(position, bounds);
    final centerX = bounds.left + (bounds.right - bounds.left) / 2;
    return Offset(
      current.dx < centerX ? bounds.left : bounds.right,
      current.dy,
    );
  }

  Future<void> _savePosition(Offset position, Rect bounds) async {
    final xRange = bounds.right - bounds.left;
    final yRange = bounds.bottom - bounds.top;
    final xRatio = xRange <= 0 ? 0.0 : (position.dx - bounds.left) / xRange;
    final yRatio = yRange <= 0 ? 0.0 : (position.dy - bounds.top) / yRange;
    _savedXRatio = xRatio.clamp(0.0, 1.0);
    _savedYRatio = yRatio.clamp(0.0, 1.0);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_prefKeyX, _savedXRatio!);
    await prefs.setDouble(_prefKeyY, _savedYRatio!);
  }

  void _handlePanStart(DragStartDetails details) {
    final bounds = _movementBounds(MediaQuery.of(context));
    setState(() {
      _position = _resolvedPosition(bounds);
      _dragging = true;
      _snapPulse = false;
      _lastDragDelta = Offset.zero;
    });
    HapticFeedback.lightImpact();
  }

  void _handlePanUpdate(DragUpdateDetails details) {
    final bounds = _movementBounds(MediaQuery.of(context));
    setState(() {
      _position = _clampToBounds(
        (_position ?? _resolvedPosition(bounds)) + details.delta,
        bounds,
      );
      _lastDragDelta = details.delta;
    });
  }

  void _settleToNearestEdge() {
    final bounds = _movementBounds(MediaQuery.of(context));
    final target = _nearestEdgeTarget(
      _position ?? _resolvedPosition(bounds),
      bounds,
    );
    setState(() {
      _position = target;
      _dragging = false;
      _snapPulse = true;
      _snapSide = target.dx == bounds.left ? -1 : 1;
      _lastDragDelta = Offset.zero;
    });
    HapticFeedback.mediumImpact();
    _savePosition(target, bounds);

    Future.delayed(const Duration(milliseconds: 320), () {
      if (mounted) setState(() => _snapPulse = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final bounds = _movementBounds(media);
    final resolved = _resolvedPosition(bounds);
    _position = resolved;

    return AnimatedPositioned(
      duration: _dragging ? Duration.zero : const Duration(milliseconds: 680),
      curve: Curves.elasticOut,
      left: resolved.dx,
      top: resolved.dy,
      width: _buttonSize,
      height: _buttonSize,
      child: AnimatedOpacity(
        opacity: widget.visible ? 1 : 0,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        child: IgnorePointer(
          ignoring: !widget.visible,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () {
              HapticFeedback.lightImpact();
              widget.onTap();
            },
            onPanStart: _handlePanStart,
            onPanUpdate: _handlePanUpdate,
            onPanEnd: (_) => _settleToNearestEdge(),
            onPanCancel: _settleToNearestEdge,
            child: ListenableBuilder(
              listenable: ThemeService.instance,
              builder: (context, _) {
                return _LiquidActionButtonFace(
                  accent: AppColors.accent,
                  dragging: _dragging,
                  snapPulse: _snapPulse,
                  snapSide: _snapSide,
                  dragDelta: _lastDragDelta,
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _LiquidActionButtonFace extends StatelessWidget {
  final Color accent;
  final bool dragging;
  final bool snapPulse;
  final int snapSide;
  final Offset dragDelta;

  const _LiquidActionButtonFace({
    required this.accent,
    required this.dragging,
    required this.snapPulse,
    required this.snapSide,
    required this.dragDelta,
  });

  @override
  Widget build(BuildContext context) {
    final distance = dragDelta.distance.clamp(0.0, 16.0) / 16.0;
    final horizontalBias = dragDelta.distance == 0
        ? 0.5
        : dragDelta.dx.abs() / dragDelta.distance;
    final verticalBias = 1 - horizontalBias;
    final dragBoost = dragging ? 1.0 : 0.0;
    final pulseBoost = snapPulse ? 1.0 : 0.0;
    final visualWidth =
        58.0 + dragBoost * (2 + distance * 5 * horizontalBias) - pulseBoost * 4;
    final visualHeight =
        58.0 + dragBoost * (2 + distance * 5 * verticalBias) + pulseBoost * 7;
    final iconColor = Color.lerp(Colors.black, AppColors.fg, 0.18)!;

    return OverflowBox(
      maxWidth: 76,
      maxHeight: 76,
      child: AnimatedScale(
        scale: dragging ? 1.035 : 1,
        duration: dragging
            ? const Duration(milliseconds: 80)
            : const Duration(milliseconds: 210),
        curve: dragging ? Curves.easeOut : Curves.elasticOut,
        child: AnimatedContainer(
          duration: dragging
              ? const Duration(milliseconds: 80)
              : const Duration(milliseconds: 230),
          curve: dragging ? Curves.easeOut : Curves.elasticOut,
          width: visualWidth,
          height: visualHeight,
          transform: Matrix4.translationValues(
            snapPulse ? snapSide * 1.5 : 0,
            0,
            0,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.095),
                blurRadius: snapPulse ? 32 : 26,
                spreadRadius: -8,
                offset: const Offset(0, 12),
              ),
              BoxShadow(
                color: Colors.white.withValues(alpha: 0.72),
                blurRadius: 10,
                spreadRadius: -8,
                offset: const Offset(-3, -3),
              ),
              BoxShadow(
                color: accent.withValues(
                  alpha: dragging || snapPulse ? 0.10 : 0.045,
                ),
                blurRadius: dragging || snapPulse ? 18 : 12,
                spreadRadius: -8,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: BackdropFilter(
              filter: ImageFilter.blur(
                sigmaX: dragging || snapPulse ? 24 : 18,
                sigmaY: dragging || snapPulse ? 24 : 18,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.82),
                    width: 1.1,
                  ),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    stops: const [0, 0.62, 1],
                    colors: [
                      Colors.white.withValues(alpha: 0.98),
                      Colors.white.withValues(alpha: 0.92),
                      Color.lerp(
                        Colors.white,
                        accent,
                        0.05,
                      )!.withValues(alpha: 0.84),
                    ],
                  ),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Positioned(
                      left: 13,
                      top: 8,
                      right: 18,
                      child: Container(
                        height: 7,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          gradient: LinearGradient(
                            colors: [
                              Colors.white.withValues(alpha: 0.0),
                              Colors.white.withValues(alpha: 0.78),
                              Colors.white.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Center(
                      child: Icon(
                        Icons.add_rounded,
                        color: iconColor,
                        size: 35,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Mic FAB (right-bottom, conditional) ────────────────────

class _MicFab extends StatefulWidget {
  final bool visible;
  final bool enabled;
  final VoidCallback onMicStart;
  final void Function(double verticalRatio) onMicDrag;
  final VoidCallback onMicEnd;
  final VoidCallback onMicCancel;

  const _MicFab({
    required this.visible,
    required this.enabled,
    required this.onMicStart,
    required this.onMicDrag,
    required this.onMicEnd,
    required this.onMicCancel,
  });

  @override
  State<_MicFab> createState() => _MicFabState();
}

class _MicFabState extends State<_MicFab> with SingleTickerProviderStateMixin {
  bool _pressing = false;
  late final AnimationController _scale = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 120),
    lowerBound: 0.88,
    upperBound: 1.0,
    value: 1.0,
  );

  @override
  void dispose() {
    _scale.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AnimatedOpacity(
      opacity: widget.visible ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeInOut,
      child: IgnorePointer(
        ignoring: !widget.visible,
        child: Semantics(
          button: true,
          label: context.l10n.voiceInputSemantic,
          child: GestureDetector(
            onLongPressStart: (_) {
              if (!widget.enabled) return;
              _scale.reverse();
              setState(() => _pressing = true);
              widget.onMicStart();
            },
            onLongPressMoveUpdate: (d) {
              if (!_pressing) return;
              final double distance = d.localOffsetFromOrigin.distance;
              final leavesArea = distance > 40.0;
              widget.onMicDrag(leavesArea ? 1.0 : 0.0);
            },
            onLongPressEnd: (_) {
              if (!_pressing) return;
              _scale.forward();
              setState(() => _pressing = false);
              widget.onMicEnd();
            },
            onLongPressCancel: () {
              if (!_pressing) return;
              _scale.forward();
              setState(() => _pressing = false);
              widget.onMicCancel();
            },
            child: ScaleTransition(
              scale: _scale,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: isDark ? 0.30 : 0.11,
                      ),
                      blurRadius: _pressing ? 30 : 28,
                      spreadRadius: -7,
                      offset: const Offset(0, 10),
                    ),
                    BoxShadow(
                      color: AppColors.accent.withValues(
                        alpha: _pressing ? 0.25 : 0.10,
                      ),
                      blurRadius: _pressing ? 24 : 16,
                      spreadRadius: -8,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: ClipOval(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(
                      sigmaX: _pressing ? 30 : 24,
                      sigmaY: _pressing ? 30 : 24,
                    ),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          stops: const [0, 0.48, 1],
                          colors: isDark
                              ? [
                                  Colors.white.withValues(alpha: 0.28),
                                  Colors.white.withValues(alpha: 0.18),
                                  Colors.black.withValues(alpha: 0.10),
                                ]
                              : [
                                  Colors.white.withValues(alpha: 0.96),
                                  Colors.white.withValues(alpha: 0.88),
                                  Colors.white.withValues(alpha: 0.78),
                                ],
                        ),
                        border: Border.all(
                          color: Colors.white.withValues(
                            alpha: _pressing ? 0.95 : 0.70,
                          ),
                          width: 1.2,
                        ),
                      ),
                      child: Center(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 140),
                          child: Icon(
                            Icons.mic_rounded,
                            key: ValueKey<bool>(_pressing),
                            color: AppColors.accent,
                            size: _pressing ? 30 : 28,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Voice Dock Capsule ─────────────────────────────────────

class _VoiceDockCapsule extends StatefulWidget {
  final String text;
  final String status;
  final String hint;
  final double amp;
  final bool isCancel;
  final bool isProcessing;
  final bool hasError;

  const _VoiceDockCapsule({
    required this.text,
    required this.status,
    required this.hint,
    required this.amp,
    required this.isCancel,
    required this.isProcessing,
    required this.hasError,
  });

  @override
  State<_VoiceDockCapsule> createState() => _VoiceDockCapsuleState();
}

class _VoiceDockCapsuleState extends State<_VoiceDockCapsule>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entry = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void initState() {
    super.initState();
    _entry.forward();
  }

  @override
  void dispose() {
    _entry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.hasError || widget.isCancel
        ? AppColors.accentRed
        : AppColors.accent;
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return AnimatedBuilder(
      animation: _entry,
      builder: (context, _) {
        final raw = reduceMotion ? 1.0 : _entry.value;
        final bloom = Curves.elasticOut.transform(
          Interval(0.0, 0.46).transform(raw).clamp(0.0, 1.0),
        );
        final stretch = Curves.easeOutBack.transform(
          Interval(0.36, 1.0).transform(raw).clamp(0.0, 1.0),
        );
        final fade = Curves.easeOutCubic.transform(
          Interval(0.02, 0.42).transform(raw).clamp(0.0, 1.0),
        );
        final contentFade = fade;
        final circleWidth = lerpDouble(0.06, 0.27, bloom)!;
        final heightScale = lerpDouble(0.24, 1.0, bloom)!;
        final widthFactor = lerpDouble(circleWidth, 1.0, stretch)!;
        return Opacity(
          opacity: fade,
          child: Transform.translate(
            offset: Offset(42 * (1 - bloom), 18 * (1 - bloom)),
            child: Transform.scale(
              alignment: Alignment.bottomRight,
              scaleY: heightScale,
              child: ClipRect(
                child: Align(
                  alignment: Alignment.bottomRight,
                  widthFactor: widthFactor,
                  child: AnimatedScale(
                    duration: const Duration(milliseconds: 150),
                    curve: Curves.easeOutCubic,
                    scale: widget.isCancel ? 0.965 : 1.0,
                    child: _VoiceDockSurface(
                      text: widget.text,
                      status: widget.status,
                      hint: widget.hint,
                      amp: widget.amp,
                      accent: accent,
                      isCancel: widget.isCancel,
                      isProcessing: widget.isProcessing,
                      hasError: widget.hasError,
                      contentOpacity: contentFade,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _VoiceDockSurface extends StatelessWidget {
  final String text;
  final String status;
  final String hint;
  final double amp;
  final Color accent;
  final bool isCancel;
  final bool isProcessing;
  final bool hasError;
  final double contentOpacity;

  const _VoiceDockSurface({
    required this.text,
    required this.status,
    required this.hint,
    required this.amp,
    required this.accent,
    required this.isCancel,
    required this.isProcessing,
    required this.hasError,
    required this.contentOpacity,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = hasError || isCancel ? AppColors.accentRed : AppColors.fg;
    return ClipRRect(
      borderRadius: BorderRadius.circular(30),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          constraints: const BoxConstraints(minHeight: 110, maxHeight: 210),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: isCancel ? 0.90 : 0.84),
                accent.withValues(alpha: isCancel ? 0.13 : 0.07),
                Colors.white.withValues(alpha: 0.72),
              ],
              stops: const [0.0, 0.58, 1.0],
            ),
            border: Border.all(
              color: accent.withValues(alpha: isCancel ? 0.34 : 0.20),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: isCancel ? 0.16 : 0.11),
                blurRadius: 30,
                offset: const Offset(0, 13),
                spreadRadius: -10,
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.07),
                blurRadius: 22,
                offset: const Offset(0, 10),
                spreadRadius: -12,
              ),
            ],
          ),
          child: Opacity(
            opacity: contentOpacity,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _VoicePulseDot(
                      accent: accent,
                      isCancel: isCancel,
                      isProcessing: isProcessing,
                      hasError: hasError,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        status,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: accent,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        hint,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          color: AppColors.muted.withValues(alpha: 0.9),
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 60),
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Text(
                      text,
                      style: TextStyle(
                        color: textColor,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        height: 1.34,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _VoiceWaveform(
                  amp: amp,
                  accent: accent,
                  isCancel: isCancel,
                  isProcessing: isProcessing,
                  hasError: hasError,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Voice Waveform ─ 铺满镜像声纹，颜色走 accent（跟随主题）──────────
class _VoiceWaveform extends StatefulWidget {
  final double amp;
  final Color accent;
  final bool isCancel;
  final bool isProcessing;
  final bool hasError;

  const _VoiceWaveform({
    required this.amp,
    required this.accent,
    required this.isCancel,
    required this.isProcessing,
    required this.hasError,
  });

  @override
  State<_VoiceWaveform> createState() => _VoiceWaveformState();
}

class _VoiceWaveformState extends State<_VoiceWaveform>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  )..repeat();
  double _disp = 0.2;

  @override
  void initState() {
    super.initState();
    _anim.addListener(_onTick);
  }

  void _onTick() {
    final raw = widget.amp.isFinite
        ? widget.amp.clamp(0.0, 1.0).toDouble()
        : 0.2;
    final target = widget.isProcessing
        ? 0.06
        : widget.hasError
        ? 0.0
        : raw;
    _disp += (target - _disp) * 0.16;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _anim.removeListener(_onTick);
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return SizedBox(
      width: double.infinity,
      height: 30,
      child: CustomPaint(
        painter: _VoiceWaveformPainter(
          progress: reduceMotion ? 0.0 : _anim.value,
          amp: _disp,
          accent: widget.accent,
          isCancel: widget.isCancel,
          isProcessing: widget.isProcessing,
          hasError: widget.hasError,
        ),
      ),
    );
  }
}

class _VoiceWaveformPainter extends CustomPainter {
  final double progress;
  final double amp;
  final Color accent;
  final bool isCancel;
  final bool isProcessing;
  final bool hasError;

  _VoiceWaveformPainter({
    required this.progress,
    required this.amp,
    required this.accent,
    required this.isCancel,
    required this.isProcessing,
    required this.hasError,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const count = 48;
    const gap = 1.6;
    final barW = (size.width - gap * (count - 1)) / count;
    final color = isCancel || hasError
        ? AppColors.accentRed
        : isProcessing
        ? AppColors.muted
        : accent;
    final alpha = isProcessing ? 0.45 : 0.85;
    final paint = Paint()..color = color.withValues(alpha: alpha);
    final midY = size.height / 2;
    final a = amp.clamp(0.0, 1.0).toDouble();
    for (var i = 0; i < count; i++) {
      final t = i / (count - 1);
      final env = math.sin(t * math.pi); // 中间高、两端低（镜像包络）
      final wig =
          0.35 + 0.65 * (math.sin(progress * 2 * math.pi * 2 + i * 0.5)).abs();
      var h = 3 + env * wig * a * 26;
      if (h > size.height) h = size.height;
      final x = i * (barW + gap);
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(x + barW / 2, midY),
          width: barW,
          height: h,
        ),
        const Radius.circular(99),
      );
      canvas.drawRRect(rect, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _VoiceWaveformPainter old) => true;
}

// ─── Voice Pulse Dot ─ 状态行呼吸点，颜色走 accent（跟随主题）──────────
class _VoicePulseDot extends StatefulWidget {
  final Color accent;
  final bool isCancel;
  final bool isProcessing;
  final bool hasError;

  const _VoicePulseDot({
    required this.accent,
    required this.isCancel,
    required this.isProcessing,
    required this.hasError,
  });

  @override
  State<_VoicePulseDot> createState() => _VoicePulseDotState();
}

class _VoicePulseDotState extends State<_VoicePulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final color = widget.isCancel || widget.hasError
        ? AppColors.accentRed
        : widget.accent;
    return SizedBox(
      width: 10,
      height: 10,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          return CustomPaint(
            painter: _PulseDotPainter(
              progress: reduceMotion ? 0.0 : _c.value,
              color: color,
            ),
          );
        },
      ),
    );
  }
}

class _PulseDotPainter extends CustomPainter {
  final double progress;
  final Color color;

  _PulseDotPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    canvas.drawCircle(c, 3.4, Paint()..color = color);
    final ringR = 3.4 + progress * 5.5;
    final ringA = (1 - progress) * 0.5;
    canvas.drawCircle(
      c,
      ringR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = color.withValues(alpha: ringA.clamp(0.0, 1.0)),
    );
  }

  @override
  bool shouldRepaint(covariant _PulseDotPainter old) =>
      old.progress != progress || old.color != color;
}

// ─────────────────────────────────────────────────────────────────────────────
// RecordScreen — merged all journals + date view with sub-tab navigation
// ─────────────────────────────────────────────────────────────────────────────

class _RecordScreen extends StatefulWidget {
  final int initialTab;
  final void Function(int) onTabChanged;
  final ValueNotifier<int> journalReloadNotifier;

  const _RecordScreen({
    super.key,
    required this.initialTab,
    required this.onTabChanged,
    required this.journalReloadNotifier,
  });

  @override
  State<_RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends State<_RecordScreen> {
  late int _selectedTab;
  _JournalFilter _filter = _JournalFilter.all;
  late final TextEditingController _searchCtrl;
  late final FocusNode _searchFocusNode;
  String _searchQuery = '';
  bool _searchVisible = false;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab;
    _searchCtrl = TextEditingController();
    _searchFocusNode = FocusNode();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _selectFilter(_JournalFilter filter) {
    setState(() {
      _filter = _filter == filter ? _JournalFilter.all : filter;
    });
  }

  void _openSearch() {
    setState(() => _searchVisible = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocusNode.requestFocus();
    });
  }

  void _closeSearch() {
    _searchCtrl.clear();
    _searchFocusNode.unfocus();
    setState(() {
      _searchQuery = '';
      _searchVisible = false;
    });
  }

  void _showFilterMenu() {
    HapticFeedback.selectionClick();
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: context.l10n.filterLabel,
      barrierColor: Colors.black.withValues(alpha: 0.08),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (context, _, __) {
        final top = MediaQuery.of(context).padding.top + 62;
        return Stack(
          children: [
            Positioned(
              top: top,
              right: 16,
              child: _JournalFilterMenu(
                selectedFilter: _filter,
                onSearch: () {
                  Navigator.of(context).pop();
                  _openSearch();
                },
                onSelected: (filter) {
                  Navigator.of(context).pop();
                  _selectFilter(filter);
                },
              ),
            ),
          ],
        );
      },
      transitionBuilder: (context, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutBack,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.92, end: 1).animate(curved),
            alignment: Alignment.topRight,
            child: child,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final searchVisible = _searchVisible || _searchQuery.isNotEmpty;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          Column(
            children: [
              _JournalHeader(
                active:
                    _filter != _JournalFilter.all || _searchQuery.isNotEmpty,
                onOpenFilter: _showFilterMenu,
              ),
              _RecordSegmentedTabs(
                selectedTab: _selectedTab,
                onTabSelected: (tab) {
                  setState(() => _selectedTab = tab);
                  widget.onTabChanged(tab);
                },
              ),
              Expanded(
                child: _selectedTab == 0
                    ? _JournalTabContent(
                        reloadNotifier: widget.journalReloadNotifier,
                        searchQuery: _searchQuery,
                        filter: _filter,
                      )
                    : _JournalDateTabContent(
                        reloadNotifier: widget.journalReloadNotifier,
                        searchQuery: _searchQuery,
                        filter: _filter,
                      ),
              ),
            ],
          ),
          Positioned(
            top: MediaQuery.of(context).padding.top + 54,
            left: 16,
            right: 16,
            child: IgnorePointer(
              ignoring: !searchVisible,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 640),
                reverseDuration: const Duration(milliseconds: 340),
                switchInCurve: Curves.easeOutBack,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) {
                  return AnimatedBuilder(
                    animation: animation,
                    builder: (context, _) {
                      final t = animation.value.clamp(0.0, 1.0);
                      final width = Curves.elasticOut
                          .transform(t)
                          .clamp(0.0, 1.0);
                      final sigma = (1 - t) * 12;
                      return Opacity(
                        opacity: Curves.easeOutCubic.transform(t),
                        child: ImageFiltered(
                          imageFilter: ImageFilter.blur(
                            sigmaX: sigma,
                            sigmaY: sigma,
                          ),
                          child: Align(
                            alignment: Alignment.center,
                            widthFactor: width,
                            child: child,
                          ),
                        ),
                      );
                    },
                  );
                },
                child: searchVisible
                    ? _JournalTopSearchBox(
                        key: const ValueKey('journal-search-box'),
                        controller: _searchCtrl,
                        focusNode: _searchFocusNode,
                        onChanged: (value) {
                          setState(() => _searchQuery = value.trim());
                        },
                        onClose: _closeSearch,
                      )
                    : const SizedBox(
                        key: ValueKey('journal-search-placeholder'),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _JournalFilter { all, favorite, mood, images, audio }

class _JournalHeader extends StatelessWidget {
  final bool active;
  final VoidCallback onOpenFilter;

  const _JournalHeader({required this.active, required this.onOpenFilter});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        MediaQuery.of(context).padding.top + 4,
        14,
        0,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l10n.notesLabel,
            style: const TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w800,
              color: AppColors.fg,
            ),
          ),
          const Spacer(),
          _JournalFilterButton(active: active, onTap: onOpenFilter),
        ],
      ),
    );
  }
}

class _JournalFilterButton extends StatefulWidget {
  final bool active;
  final VoidCallback onTap;

  const _JournalFilterButton({required this.active, required this.onTap});

  @override
  State<_JournalFilterButton> createState() => _JournalFilterButtonState();
}

class _JournalFilterButtonState extends State<_JournalFilterButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.active ? AppColors.accent : AppColors.fg;
    return GestureDetector(
      onTap: widget.onTap,
      onTapDown: (_) {
        HapticFeedback.lightImpact();
        _setPressed(true);
      },
      onTapUp: (_) => _setPressed(false),
      onTapCancel: () => _setPressed(false),
      behavior: HitTestBehavior.opaque,
      child: AnimatedScale(
        // 按下快速缩小，松开 elasticOut 弹回——q 弹反馈
        scale: _pressed ? 0.86 : 1.0,
        duration: _pressed
            ? const Duration(milliseconds: 90)
            : const Duration(milliseconds: 320),
        curve: _pressed ? Curves.easeOut : Curves.elasticOut,
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: 0.72),
            border: Border.all(color: Colors.white.withValues(alpha: 0.78)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 18,
                offset: const Offset(0, 8),
                spreadRadius: -6,
              ),
            ],
          ),
          alignment: Alignment.center,
          child: SizedBox(
            width: 19,
            height: 16,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _FilterLine(width: 19, color: color),
                const SizedBox(height: 4.5),
                _FilterLine(width: 12, color: color),
                const SizedBox(height: 4.5),
                _FilterLine(width: 5, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterLine extends StatelessWidget {
  final double width;
  final Color color;

  const _FilterLine({required this.width, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: 1.9,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
      ),
    );
  }
}

class _JournalTopSearchBox extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onClose;

  const _JournalTopSearchBox({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                height: 58,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.74),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.84),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 26,
                      offset: const Offset(0, 10),
                      spreadRadius: -10,
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 21),
                    Icon(
                      Icons.search_rounded,
                      size: 27,
                      color: Colors.black.withValues(alpha: 0.82),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Theme(
                        data: Theme.of(context).copyWith(
                          inputDecorationTheme: const InputDecorationTheme(
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            focusedErrorBorder: InputBorder.none,
                          ),
                        ),
                        child: TextField(
                          controller: controller,
                          focusNode: focusNode,
                          onChanged: onChanged,
                          cursorColor: AppColors.accent,
                          style: TextStyle(
                            color: AppColors.fg.withValues(alpha: 0.82),
                            fontSize: 19,
                            fontWeight: FontWeight.w600,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            isCollapsed: true,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.zero,
                            hintText: context.l10n.searchHint,
                            hintStyle: TextStyle(
                              color: AppColors.muted.withValues(alpha: 0.68),
                              fontSize: 19,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 20),
                      child: Icon(
                        Icons.mic_none_rounded,
                        size: 27,
                        color: Colors.black.withValues(alpha: 0.82),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        GestureDetector(
          onTap: onClose,
          behavior: HitTestBehavior.opaque,
          child: ClipOval(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.74),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.84),
                  ),
                ),
                child: Icon(
                  Icons.close_rounded,
                  size: 32,
                  color: Colors.black.withValues(alpha: 0.82),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RecordSegmentedTabs extends StatelessWidget {
  final int selectedTab;
  final void Function(int) onTabSelected;

  const _RecordSegmentedTabs({
    required this.selectedTab,
    required this.onTabSelected,
  });

  @override
  Widget build(BuildContext context) {
    final isTimeline = selectedTab == 0;
    return Container(
      height: 46,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.48),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.72)),
      ),
      child: Row(
        children: [
          _RecordSegment(
            label: context.l10n.activityLabel,
            selected: isTimeline,
            onTap: () => onTabSelected(0),
          ),
          const SizedBox(width: 6),
          _RecordSegment(
            label: context.l10n.journalLabel,
            selected: !isTimeline,
            onTap: () => onTabSelected(1),
          ),
        ],
      ),
    );
  }
}

class _RecordSegment extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _RecordSegment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          decoration: BoxDecoration(
            color: selected ? Colors.white.withValues(alpha: 0.92) : null,
            borderRadius: BorderRadius.circular(12),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                      spreadRadius: -8,
                    ),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: selected ? AppColors.fg : AppColors.muted,
            ),
          ),
        ),
      ),
    );
  }
}

class _JournalFilterMenu extends StatelessWidget {
  final _JournalFilter selectedFilter;
  final VoidCallback onSearch;
  final ValueChanged<_JournalFilter> onSelected;

  const _JournalFilterMenu({
    required this.selectedFilter,
    required this.onSearch,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
          child: Container(
            width: 236,
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              // 与详情卡片同款的白毛玻璃材质
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.white.withValues(alpha: 0.78),
                  Colors.white.withValues(alpha: 0.68),
                ],
              ),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: Colors.white.withValues(alpha: 0.55)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.20),
                  blurRadius: 32,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _JournalMenuOption(
                  icon: Icons.search_rounded,
                  label: context.l10n.filterSearch,
                  selected: false,
                  onTap: onSearch,
                ),
                const _JournalMenuDivider(),
                _JournalMenuSectionLabel(context.l10n.filterContentTitle),
                _JournalMenuOption(
                  icon: Icons.star_rounded,
                  label: context.l10n.filterByFavorite,
                  selected: selectedFilter == _JournalFilter.favorite,
                  onTap: () => onSelected(_JournalFilter.favorite),
                ),
                _JournalMenuOption(
                  icon: Icons.sentiment_satisfied_alt_rounded,
                  label: context.l10n.filterByMood,
                  selected: selectedFilter == _JournalFilter.mood,
                  onTap: () => onSelected(_JournalFilter.mood),
                ),
                _JournalMenuOption(
                  icon: Icons.photo_library_outlined,
                  label: context.l10n.filterByImage,
                  selected: selectedFilter == _JournalFilter.images,
                  onTap: () => onSelected(_JournalFilter.images),
                ),
                _JournalMenuOption(
                  icon: Icons.mic_none_rounded,
                  label: context.l10n.filterByAudio,
                  selected: selectedFilter == _JournalFilter.audio,
                  onTap: () => onSelected(_JournalFilter.audio),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _JournalMenuSectionLabel extends StatelessWidget {
  final String label;

  const _JournalMenuSectionLabel(this.label);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 5),
      child: Text(
        label,
        style: TextStyle(
          color: AppColors.muted.withValues(alpha: 0.72),
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _JournalMenuOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _JournalMenuOption({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(
          children: [
            SizedBox(
              width: 22,
              child: selected
                  ? Icon(Icons.check_rounded, color: AppColors.accent, size: 20)
                  : Icon(
                      icon,
                      color: AppColors.fg.withValues(alpha: 0.78),
                      size: 20,
                    ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: selected ? AppColors.accent : AppColors.fg,
                  fontSize: 15,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _JournalMenuDivider extends StatelessWidget {
  const _JournalMenuDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 1,
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 5),
      color: AppColors.muted.withValues(alpha: 0.18),
    );
  }
}

DateTime _journalDayOnly(DateTime date) =>
    DateTime(date.year, date.month, date.day);

bool _journalSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

List<JournalAttachment> _journalImageAttachments(JournalModel journal) =>
    journal.attachments.where((a) => a.isImage).toList();

List<JournalAttachment> _journalAudioAttachments(JournalModel journal) =>
    journal.attachments.where((a) => a.isAudio).toList();

bool _journalMatchesFilter(JournalModel journal, _JournalFilter filter) {
  switch (filter) {
    case _JournalFilter.all:
      return true;
    case _JournalFilter.favorite:
      return journal.isFavorite;
    case _JournalFilter.mood:
      return journal.mood != null && journal.mood!.trim().isNotEmpty;
    case _JournalFilter.images:
      return _journalImageAttachments(journal).isNotEmpty;
    case _JournalFilter.audio:
      return _journalAudioAttachments(journal).isNotEmpty;
  }
}

bool _journalMatchesSearch(JournalModel journal, String query) {
  final normalized = query.trim().toLowerCase();
  if (normalized.isEmpty) return true;
  if (journal.content.toLowerCase().contains(normalized)) return true;
  if ((journal.mood ?? '').toLowerCase().contains(normalized)) return true;
  return journal.attachments.any(
    (a) =>
        a.label.toLowerCase().contains(normalized) ||
        a.type.toLowerCase().contains(normalized),
  );
}

bool _journalMatchesView(
  JournalModel journal, {
  required String searchQuery,
  required _JournalFilter filter,
}) {
  return _journalMatchesFilter(journal, filter) &&
      _journalMatchesSearch(journal, searchQuery);
}

String _journalDaySectionLabel(AppLocalizations l10n, DateTime date) {
  final today = _journalDayOnly(DateTime.now());
  final day = _journalDayOnly(date);
  if (_journalSameDay(day, today)) return l10n.todayLabel;
  if (_journalSameDay(day, today.subtract(const Duration(days: 1)))) {
    return l10n.yesterdayLabel;
  }
  if (day.year == today.year) {
    return l10n.monthDayFormat(day.day, day.month);
  }
  return l10n.yearMonthDayFormat(day.day, day.month, day.year);
}

String _journalTimeLabel(DateTime date) =>
    '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';

String _journalTimestampLabel(AppLocalizations l10n, DateTime date) =>
    '${_journalDaySectionLabel(l10n, date)} ${_journalTimeLabel(date)}';

// ── Journal tab content ───────────────────────────────────────────────────────

class _JournalTabContent extends StatefulWidget {
  final ValueNotifier<int>? reloadNotifier;
  final String searchQuery;
  final _JournalFilter filter;

  const _JournalTabContent({
    this.reloadNotifier,
    required this.searchQuery,
    required this.filter,
  });

  @override
  State<_JournalTabContent> createState() => _JournalTabContentState();
}

class _JournalTabContentState extends State<_JournalTabContent>
    with WidgetsBindingObserver {
  final _db = DatabaseService.instance;
  List<JournalModel> _journals = [];
  bool _loading = true;
  bool _isLoading = false; // Guard against concurrent calls
  // 保存后立即刷新的信号不能被 in-flight 的加载吞掉：
  // 若加载中又来一次 reload（如刚保存），记下待补刷，当前加载结束后立刻再刷一次。
  // 否则用户保存后要等云端 fetch（最长 8s）结束才看到新记事，体验为"晚1s+"。
  bool _needsReload = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.reloadNotifier?.addListener(_loadJournals);
    _loadJournals();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.reloadNotifier?.removeListener(_loadJournals);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadJournals();
    }
  }

  Future<void> _loadJournals() async {
    if (_isLoading) {
      // 已有加载在进行：不打断它（避免中途取消导致状态错乱），
      // 但记下"还需再刷一次"，保证刚保存的记事不会因这次 guard 被吞。
      _needsReload = true;
      return;
    }
    _isLoading = true;
    try {
      // 1. Load local data first (instant, offline-safe)
      final local = await _db.getJournals();
      if (!mounted) return;

      // Show local data + currently displayed server-only entries together.
      // Reusing the already-displayed _journals (instead of a stale server
      // cache) means deletions/edits already applied to _journals carry
      // over, so a refresh neither drops history nor resurrects deleted
      // entries while waiting for the server fetch.
      final localIds = local.map((j) => j.id).toSet();
      final mergedFromLocal = <JournalModel>[...local];
      for (final j in _journals) {
        if (!localIds.contains(j.id)) {
          mergedFromLocal.add(j);
        }
      }
      mergedFromLocal.sort((a, b) => b.journalDate.compareTo(a.journalDate));
      _updateJournalsState(mergedFromLocal, isFirstLoad: _loading);

      // 2. Fetch server data in background
      try {
        final server = await CloudService.instance.fetchJournals().timeout(
          const Duration(seconds: 8),
          onTimeout: () => <Map<String, dynamic>>[],
        );
        if (!mounted) return;
        final mergedFinal = _buildMergedList(local, server);
        _updateJournalsState(mergedFinal, isFirstLoad: false);
      } catch (_) {
        // Network failure: local data already shown above
      }
    } finally {
      _isLoading = false;
      // 若加载期间又收到过 reload（如用户刚保存），立刻补刷一次，
      // 保证最终状态包含最新数据，而非停留在本次加载的快照。
      if (_needsReload && mounted) {
        _needsReload = false;
        _loadJournals();
      }
    }
  }

  List<JournalModel> _buildMergedList(
    List<JournalModel> local,
    List<Map<String, dynamic>> server,
  ) {
    final serverMap = {for (final m in server) m['id'] as String: m};
    final localIds = local.map((j) => j.id).toSet();
    final merged = <JournalModel>[...local];
    for (final entry in serverMap.entries) {
      if (!localIds.contains(entry.key)) {
        merged.add(JournalModel.fromMap(entry.value));
      }
    }
    merged.sort((a, b) => b.journalDate.compareTo(a.journalDate));
    return merged;
  }

  void _updateJournalsState(
    List<JournalModel> merged, {
    required bool isFirstLoad,
  }) {
    if (!mounted) return;
    setState(() {
      _journals = merged;
      if (isFirstLoad) _loading = false;
    });
  }

  List<JournalModel> get _filteredJournals {
    return _journals
        .where(
          (j) => _journalMatchesView(
            j,
            searchQuery: widget.searchQuery,
            filter: widget.filter,
          ),
        )
        .toList()
      ..sort((a, b) {
        final byDate = b.journalDate.compareTo(a.journalDate);
        if (byDate != 0) return byDate;
        return b.createdAt.compareTo(a.createdAt);
      });
  }

  Map<DateTime, List<JournalModel>> get _groupedByDay {
    final map = <DateTime, List<JournalModel>>{};
    for (final j in _filteredJournals) {
      final day = DateTime(
        j.journalDate.year,
        j.journalDate.month,
        j.journalDate.day,
      );
      map.putIfAbsent(day, () => []).add(j);
    }
    return map;
  }

  Future<void> _deleteJournal(JournalModel journal) async {
    await _db.deleteJournal(journal.id);
    CloudService.instance.deleteJournal(journal.id);
    setState(() => _journals.removeWhere((j) => j.id == journal.id));
  }

  Future<void> _toggleFavorite(JournalModel journal) async {
    final updated = journal.copyWith(isFavorite: !journal.isFavorite);
    await _db.updateJournal(updated);
    CloudService.instance.updateJournal(updated.id, updated.toMap());
    if (!mounted) return;
    setState(() {
      final idx = _journals.indexWhere((j) => j.id == updated.id);
      if (idx >= 0) _journals[idx] = updated;
    });
    showAppToast(
      context,
      message: updated.isFavorite
          ? context.l10n.favoriteAdded
          : context.l10n.favoriteRemoved,
      icon: updated.isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
    );
  }

  void _openJournalDetail(JournalModel j) {
    _showJournalDetailSheet(
      context,
      j,
      onChanged: (updated) async {
        await _db.updateJournal(updated);
        CloudService.instance.updateJournal(updated.id, updated.toMap());
        setState(() {
          final idx = _journals.indexWhere((x) => x.id == updated.id);
          if (idx >= 0) _journals[idx] = updated;
        });
      },
    );
  }

  String _dayLabel(DateTime d) {
    return _journalDaySectionLabel(context.l10n, d);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final groupedEntries = _groupedByDay.entries.toList()
      ..sort((a, b) => b.key.compareTo(a.key));

    return CustomScrollView(
      slivers: [
        const SliverToBoxAdapter(child: SizedBox(height: 2)),
        if (_filteredJournals.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _JournalEmptyState(l10n: l10n),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate((ctx, i) {
                final entry = groupedEntries[i];
                final day = entry.key;
                final dayJournals = entry.value;
                return _JournalDaySection(
                  day: day,
                  journals: dayJournals,
                  dayLabel: _dayLabel(day),
                  onDelete: _deleteJournal,
                  onToggleFavorite: _toggleFavorite,
                  onOpen: _openJournalDetail,
                );
              }, childCount: groupedEntries.length),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 100)),
      ],
    );
  }
}

class _JournalDaySection extends StatelessWidget {
  final DateTime day;
  final List<JournalModel> journals;
  final String dayLabel;
  final void Function(JournalModel) onDelete;
  final void Function(JournalModel) onToggleFavorite;
  final void Function(JournalModel) onOpen;

  const _JournalDaySection({
    required this.day,
    required this.journals,
    required this.dayLabel,
    required this.onDelete,
    required this.onToggleFavorite,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
          child: Row(
            children: [
              Text(
                dayLabel,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.fg,
                ),
              ),
              const Spacer(),
              Text(
                context.l10n.journalCount(journals.length),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.muted.withValues(alpha: 0.72),
                ),
              ),
            ],
          ),
        ),
        ...journals.map(
          (j) => _JournalCardCompact(
            journal: j,
            onDelete: () => onDelete(j),
            onToggleFavorite: () => onToggleFavorite(j),
            onOpen: () => onOpen(j),
          ),
        ),
      ],
    );
  }
}

class _JournalCardCompact extends StatelessWidget {
  final JournalModel journal;
  final VoidCallback onDelete;
  final VoidCallback onToggleFavorite;
  final VoidCallback onOpen;

  const _JournalCardCompact({
    required this.journal,
    required this.onDelete,
    required this.onToggleFavorite,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final images = _journalImageAttachments(journal);
    return GestureDetector(
      onTap: onOpen,
      child: Hero(
        tag: 'journal-${journal.id}',
        child: Material(
          color: Colors.transparent,
          child: GlassContainer(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            borderRadius: 20,
            color: Colors.white.withValues(alpha: 0.78),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  journal.content,
                  style: TextStyle(
                    fontSize: 15.5,
                    height: 1.48,
                    color: AppColors.fg.withValues(alpha: 0.88),
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                if (images.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _JournalImageStrip(images: images),
                ],
                if (journal.mood != null || journal.attachments.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _JournalAttachmentSummary(journal: journal),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Text(
                      _journalTimeLabel(journal.createdAt),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.muted.withValues(alpha: 0.66),
                      ),
                    ),
                    if (journal.isFavorite) ...[
                      const SizedBox(width: 8),
                      Icon(
                        Icons.star_rounded,
                        size: 16,
                        color: AppColors.accentOrange.withValues(alpha: 0.88),
                      ),
                    ],
                    const Spacer(),
                    PopupMenuButton<String>(
                      icon: Icon(
                        Icons.more_horiz_rounded,
                        size: 23,
                        color: AppColors.muted.withValues(alpha: 0.82),
                      ),
                      padding: EdgeInsets.zero,
                      elevation: 8,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      onSelected: (val) {
                        if (val == 'favorite') onToggleFavorite();
                        if (val == 'delete') onDelete();
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'favorite',
                          height: 42,
                          child: Row(
                            children: [
                              Icon(
                                journal.isFavorite
                                    ? Icons.star_rounded
                                    : Icons.star_border_rounded,
                                size: 18,
                                color: AppColors.accentOrange,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                journal.isFavorite
                                    ? context.l10n.unfavoriteAction
                                    : context.l10n.favoriteAction,
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: AppColors.fg,
                                ),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          height: 42,
                          child: Row(
                            children: [
                              const Icon(
                                Icons.delete_outline,
                                size: 18,
                                color: AppColors.accentRed,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                context.l10n.delete,
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: AppColors.accentRed,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _JournalImageStrip extends StatelessWidget {
  final List<JournalAttachment> images;

  const _JournalImageStrip({required this.images});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 8.0;
        final tileSize = math.min(
          96.0,
          math.max(78.0, (constraints.maxWidth - gap * 2) / 3),
        );
        return SizedBox(
          height: tileSize,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: List.generate(images.length, (index) {
                final image = images[index];
                return Padding(
                  padding: EdgeInsets.only(
                    right: index == images.length - 1 ? 0 : gap,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      width: tileSize,
                      height: tileSize,
                      child: _JournalImage(
                        path: image.path,
                        fit: BoxFit.cover,
                        errorBuilder: (_) =>
                            _JournalImageFallback(index: index),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        );
      },
    );
  }
}

/// 解析日记附件路径并显示图片。
///
/// attachment.path 存的是相对路径（journal_media/xxx.jpg），避免 iOS 容器
/// UUID 变化导致绝对路径失效。兼容旧的绝对路径（迁移前存量）。
class _JournalImage extends StatefulWidget {
  final String path;
  final BoxFit fit;
  final WidgetBuilder? errorBuilder;

  const _JournalImage({
    required this.path,
    this.fit = BoxFit.cover,
    this.errorBuilder,
  });

  @override
  State<_JournalImage> createState() => _JournalImageState();
}

class _JournalImageState extends State<_JournalImage> {
  String? _resolved;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(_JournalImage old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) _resolve();
  }

  Future<void> _resolve() async {
    final path = widget.path;
    // 已是绝对路径（旧存量或迁移后仍存的绝对路径）直接用。
    if (p.isAbsolute(path)) {
      if (mounted) setState(() => _resolved = path);
      return;
    }
    // 相对路径：拼上当前容器 Documents 目录。
    final docs = await getApplicationDocumentsDirectory();
    final full = p.join(docs.path, path);
    if (mounted) setState(() => _resolved = full);
  }

  @override
  Widget build(BuildContext context) {
    final resolved = _resolved;
    if (resolved == null) {
      // 解析中：占位，不触发 errorBuilder。
      return const SizedBox.shrink();
    }
    return Image.file(
      File(resolved),
      fit: widget.fit,
      errorBuilder: (context, error, stack) {
        if (!_failed) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) setState(() => _failed = true);
          });
        }
        return _failed && widget.errorBuilder != null
            ? widget.errorBuilder!(context)
            : const SizedBox.shrink();
      },
    );
  }
}

class _JournalImageFallback extends StatelessWidget {
  final int index;

  const _JournalImageFallback({required this.index});

  @override
  Widget build(BuildContext context) {
    final colors = [
      AppColors.accentPurple.withValues(alpha: 0.36),
      AppColors.accentOrange.withValues(alpha: 0.38),
      AppColors.accentBlue.withValues(alpha: 0.42),
    ];
    final icons = ['☕', '📓', '🌅'];
    return Container(
      color: colors[index % colors.length],
      alignment: Alignment.center,
      child: Text(
        icons[index % icons.length],
        style: const TextStyle(fontSize: 22),
      ),
    );
  }
}

class _JournalAttachmentSummary extends StatelessWidget {
  final JournalModel journal;

  const _JournalAttachmentSummary({required this.journal});

  @override
  Widget build(BuildContext context) {
    final imageCount = _journalImageAttachments(journal).length;
    final audioCount = _journalAudioAttachments(journal).length;

    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        if (journal.mood != null)
          _JournalSummaryPill(
            icon: Icons.sentiment_satisfied_alt_rounded,
            label: moodLabelFor(context.l10n, journal.mood!),
            color: moodDefs[journal.mood!]?.ink ?? AppColors.accentGreen,
            emoji: moodDefs[journal.mood!]?.emoji,
          ),
        if (imageCount > 0)
          _JournalSummaryPill(
            icon: Icons.photo_camera_back_outlined,
            label: context.l10n.imageCountLabel(imageCount),
            color: AppColors.accentRed,
          ),
        if (audioCount > 0)
          _JournalSummaryPill(
            icon: Icons.mic_rounded,
            label: context.l10n.audioCountLabel(audioCount),
            color: AppColors.accentRed,
          ),
      ],
    );
  }
}

class _JournalSummaryPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final String? emoji;

  const _JournalSummaryPill({
    required this.icon,
    required this.label,
    required this.color,
    this.emoji,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (emoji != null)
            Text(emoji!, style: const TextStyle(fontSize: 13, height: 1))
          else
            Icon(icon, size: 12.5, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

void _showJournalDetailSheet(
  BuildContext context,
  JournalModel journal, {
  required Future<void> Function(JournalModel updated) onChanged,
}) {
  showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: context.l10n.journalDetailTitle,
    barrierColor: Colors.black.withValues(alpha: 0.48),
    transitionDuration: const Duration(milliseconds: 340),
    pageBuilder: (_, __, ___) =>
        _JournalDetailSheet(journal: journal, onChanged: onChanged),
    transitionBuilder: (_, anim, __, child) {
      // 仅做淡入；Hero 自动接管"从卡片飞到中央"的位置/尺寸过渡。
      return FadeTransition(opacity: anim, child: child);
    },
  );
}

class _JournalDetailSheet extends StatefulWidget {
  final JournalModel journal;
  final Future<void> Function(JournalModel updated) onChanged;

  const _JournalDetailSheet({required this.journal, required this.onChanged});

  @override
  State<_JournalDetailSheet> createState() => _JournalDetailSheetState();
}

class _JournalDetailSheetState extends State<_JournalDetailSheet> {
  int _tab = 0;
  late JournalModel _journal;
  late final TextEditingController _contentCtrl;
  bool _contentDirty = false;
  bool _saving = false;
  String? _playingAudioId;
  Timer? _audioResetTimer;

  // 附件增删
  final _imagePicker = ImagePicker();
  final _audioRecorder = AudioRecorder();
  bool _recordingAudio = false;
  DateTime? _recordingStartedAt;

  @override
  void initState() {
    super.initState();
    _journal = widget.journal;
    _contentCtrl = TextEditingController(text: _journal.content);
    _contentCtrl.addListener(() {
      final dirty = _contentCtrl.text.trim() != _journal.content.trim();
      if (dirty != _contentDirty && mounted) {
        setState(() => _contentDirty = dirty);
      }
    });
  }

  @override
  void dispose() {
    _audioResetTimer?.cancel();
    _journalMediaChannel.invokeMethod<void>('stopAudio');
    _contentCtrl.dispose();
    // 编辑中若还在录音，停止并释放
    if (_recordingAudio) {
      _audioRecorder.stop().catchError((_) => null);
    }
    _audioRecorder.dispose().catchError((_) {});
    super.dispose();
  }

  void _showMessage(
    String message, {
    IconData icon = Icons.check_rounded,
    Color? accent,
    Duration duration = const Duration(milliseconds: 1800),
  }) {
    if (!mounted) return;
    showAppToast(
      context,
      message: message,
      icon: icon,
      accent: accent,
      duration: duration,
    );
  }

  Future<void> _persist(JournalModel updated, {String? message}) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.onChanged(updated);
      if (!mounted) return;
      setState(() {
        _journal = updated;
        _saving = false;
        _contentDirty = _contentCtrl.text.trim() != updated.content.trim();
      });
      if (message != null) _showMessage(message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showMessage(
        '${context.l10n.savePhotoFailed}: $e',
        icon: Icons.error_outline_rounded,
        accent: AppColors.accentRed,
      );
    }
  }

  Future<void> _saveContent() async {
    final content = _contentCtrl.text.trim();
    if (content.isEmpty) {
      _showMessage(
        context.l10n.contentNotEmpty,
        icon: Icons.info_outline_rounded,
        accent: AppColors.accentOrange,
      );
      return;
    }
    if (content == _journal.content.trim()) return;
    await _persist(
      _journal.copyWith(content: content),
      message: context.l10n.contentSaved,
    );
  }

  Future<void> _changeMood(String mood) async {
    if (mood == _journal.mood) return;
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final updated = _journal.copyWith(mood: mood);
      await widget.onChanged(updated);
      if (!mounted) return;
      setState(() {
        _journal = updated;
        _saving = false;
      });
      // 参照新建日记的保存成功提示
      showAppToast(
        context,
        message: context.l10n.moodUpdated,
        icon: Icons.check_rounded,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showMessage(
        '${context.l10n.savePhotoFailed}: $e',
        icon: Icons.error_outline_rounded,
        accent: AppColors.accentRed,
      );
    }
  }

  // ── 附件增删 ──────────────────────────────────────────────

  Future<Directory> _mediaDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'journal_media'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// 将相对路径（journal_media/xxx）解析为当前容器的绝对路径。
  /// 兼容旧绝对路径。
  Future<String> _resolveAbsPath(String path) async {
    if (p.isAbsolute(path)) return path;
    final docs = await getApplicationDocumentsDirectory();
    return p.join(docs.path, path);
  }

  Future<void> _addImage(ImageSource source) async {
    final l10n = context.l10n;
    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        imageQuality: 88,
        maxWidth: 2200,
      );
      if (picked == null) return;
      final dir = await _mediaDir();
      final now = DateTime.now();
      final id = 'img_${now.microsecondsSinceEpoch}';
      final ext = p.extension(picked.path).toLowerCase();
      final fileName = '$id${ext.isEmpty ? '.jpg' : ext}';
      await File(picked.path).copy(p.join(dir.path, fileName));
      final attachment = JournalAttachment(
        id: 'att_${now.microsecondsSinceEpoch}',
        type: 'image',
        path: p.join('journal_media', fileName),
        label: source == ImageSource.camera
            ? l10n.cameraLabel
            : l10n.photoLabel,
        createdAt: now,
      );
      await _persist(
        _journal.copyWith(attachments: [..._journal.attachments, attachment]),
      );
      if (!mounted) return;
      showAppToast(context, message: l10n.photoAdded);
    } catch (e) {
      if (!mounted) return;
      _showMessage(
        l10n.photoAddFailed,
        icon: Icons.error_outline_rounded,
        accent: AppColors.accentRed,
      );
    }
  }

  Future<void> _deleteAttachment(JournalAttachment attachment) async {
    try {
      // 删物理文件
      final abs = await _resolveAbsPath(attachment.path);
      final file = File(abs);
      if (await file.exists()) await file.delete();
    } catch (e) {
      debugPrint('[JournalDetail] delete file failed: $e');
    }
    await _persist(
      _journal.copyWith(
        attachments: _journal.attachments
            .where((a) => a.id != attachment.id)
            .toList(),
      ),
    );
    if (mounted) {
      showAppToast(
        context,
        message: attachment.isAudio
            ? context.l10n.recordingDeleted
            : context.l10n.photoDeleted,
        icon: Icons.check_rounded,
      );
    }
  }

  Future<void> _toggleAudioRecording() async {
    if (_recordingAudio) {
      await _stopAudioRecording();
      return;
    }
    try {
      final hasPermission = await _audioRecorder.hasPermission();
      if (!hasPermission) {
        if (!mounted) return;
        _showMessage(
          context.l10n.micPermissionRequired,
          icon: Icons.mic_off_outlined,
          accent: AppColors.accentOrange,
        );
        return;
      }
      final dir = await _mediaDir();
      final id = 'aud_${DateTime.now().millisecondsSinceEpoch}';
      final fileName = '$id.m4a';
      await _audioRecorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: p.join(dir.path, fileName),
      );
      if (!mounted) return;
      setState(() {
        _recordingAudio = true;
        _recordingStartedAt = DateTime.now();
      });
    } catch (e) {
      if (!mounted) return;
      _showMessage(
        context.l10n.recordStartFailed,
        icon: Icons.error_outline_rounded,
        accent: AppColors.accentRed,
      );
    }
  }

  Future<void> _stopAudioRecording() async {
    try {
      final startedAt = _recordingStartedAt;
      final path = await _audioRecorder.stop();
      if (!mounted) return;
      setState(() {
        _recordingAudio = false;
        _recordingStartedAt = null;
      });
      if (path == null || path.isEmpty) return;
      final now = DateTime.now();
      final attachment = JournalAttachment(
        id: 'att_${now.millisecondsSinceEpoch}',
        type: 'audio',
        path: p.join('journal_media', p.basename(path)),
        label: context.l10n.recordingLabel,
        durationMs: startedAt == null
            ? null
            : now.difference(startedAt).inMilliseconds,
        createdAt: now,
      );
      await _persist(
        _journal.copyWith(attachments: [..._journal.attachments, attachment]),
      );
      if (!mounted) return;
      showAppToast(context, message: context.l10n.recordingAdded);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _recordingAudio = false;
        _recordingStartedAt = null;
      });
      _showMessage(
        context.l10n.recordingSaveFailed,
        icon: Icons.error_outline_rounded,
        accent: AppColors.accentRed,
      );
    }
  }

  Future<void> _saveImageToPhotos(JournalAttachment image) async {
    final l10n = context.l10n;
    try {
      // attachment.path 存的是相对路径，原生侧需要绝对路径才能读文件
      final absPath = await _resolveAbsPath(image.path);
      final ok = await _journalMediaChannel.invokeMethod<bool>(
        'saveImageToPhotos',
        {'path': absPath},
      );
      if (!mounted) return;
      _showMessage(
        ok == true ? l10n.imageSavedToPhotos : l10n.savePhotoFailed,
        icon: ok == true ? Icons.check_rounded : Icons.error_outline_rounded,
        accent: ok == true ? null : AppColors.accentRed,
      );
    } catch (e) {
      if (!mounted) return;
      _showMessage(
        '${l10n.savePhotoFailed}: $e',
        icon: Icons.error_outline_rounded,
        accent: AppColors.accentRed,
      );
    }
  }

  Future<void> _toggleAudio(JournalAttachment audio) async {
    try {
      if (_playingAudioId == audio.id) {
        _audioResetTimer?.cancel();
        await _journalMediaChannel.invokeMethod<void>('stopAudio');
        if (mounted) setState(() => _playingAudioId = null);
        return;
      }
      // attachment.path 存的是相对路径，原生侧需要绝对路径才能播放
      final absPath = await _resolveAbsPath(audio.path);
      await _journalMediaChannel.invokeMethod<void>('playAudio', {
        'path': absPath,
      });
      _audioResetTimer?.cancel();
      if (audio.durationMs != null) {
        _audioResetTimer = Timer(
          Duration(milliseconds: audio.durationMs! + 300),
          () {
            if (mounted && _playingAudioId == audio.id) {
              setState(() => _playingAudioId = null);
            }
          },
        );
      }
      if (mounted) setState(() => _playingAudioId = audio.id);
    } catch (e) {
      if (!mounted) return;
      _showMessage(
        '${context.l10n.playFailedWith}: $e',
        icon: Icons.error_outline_rounded,
        accent: AppColors.accentRed,
      );
    }
  }

  void _openImageViewer(JournalAttachment image) {
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: context.l10n.imageViewerLabel,
      barrierColor: Colors.black.withValues(alpha: 0.88),
      pageBuilder: (context, _, __) {
        return SafeArea(
          child: Material(
            color: Colors.transparent,
            child: Stack(
              children: [
                Positioned.fill(
                  child: InteractiveViewer(
                    minScale: 0.8,
                    maxScale: 4,
                    child: Center(
                      child: _JournalImage(
                        path: image.path,
                        fit: BoxFit.contain,
                        errorBuilder: (_) => const Icon(
                          Icons.broken_image_outlined,
                          color: Colors.white,
                          size: 42,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 12,
                  left: 12,
                  child: _JournalViewerButton(
                    icon: Icons.close_rounded,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
                Positioned(
                  top: 12,
                  right: 12,
                  child: _JournalViewerButton(
                    icon: Icons.download_rounded,
                    onTap: () => _saveImageToPhotos(image),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final tabs = [
      context.l10n.detailTabText,
      context.l10n.detailTabAudio,
      context.l10n.detailTabMood,
    ];
    final media = MediaQuery.of(context);
    // 卡片：略小，固定尺寸，切 tab 不收缩。
    final cardWidth = math.min(580.0, media.size.width - 28);
    final cardHeight = math.min(
      560.0,
      media.size.height - media.padding.vertical - 64,
    );
    return Hero(
      tag: 'journal-${_journal.id}',
      child: Material(
        color: Colors.transparent,
        child: Center(
          child: SizedBox(
            width: cardWidth,
            height: cardHeight,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.20),
                    blurRadius: 32,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      // 纯白毛玻璃：上深下浅的微微渐变，避免大块平面
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.white.withValues(alpha: 0.78),
                          Colors.white.withValues(alpha: 0.68),
                        ],
                      ),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.55),
                        width: 1,
                      ),
                    ),
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
                          child: Row(
                            children: [
                              Text(
                                context.l10n.journalDetailTitle,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.fg,
                                ),
                              ),
                              const Spacer(),
                              IconButton(
                                onPressed: () => Navigator.pop(context),
                                icon: const Icon(Icons.close_rounded),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Row(
                            children: List.generate(tabs.length, (index) {
                              final selected = _tab == index;
                              return Expanded(
                                child: GestureDetector(
                                  onTap: () => setState(() => _tab = index),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 160),
                                    margin: EdgeInsets.only(
                                      right: index == tabs.length - 1 ? 0 : 6,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 9,
                                    ),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? AppColors.accent.withValues(
                                              alpha: 0.12,
                                            )
                                          : Colors.white.withValues(
                                              alpha: 0.45,
                                            ),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      tabs[index],
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: selected
                                            ? AppColors.accent
                                            : AppColors.muted,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ),
                        ),
                        Expanded(
                          // tab 0（正文与照片）有底部固定 toolbar，需要自己占满 Expanded；
                          // 其他 tab 仍走可滚动 ListView。
                          child: _tab == 0
                              ? _buildTextAndImages()
                              : ListView(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    16,
                                    16,
                                    24,
                                  ),
                                  children: [
                                    if (_tab == 1) _buildAudio(),
                                    if (_tab == 2) _buildMood(),
                                  ],
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTextAndImages() {
    final images = _journalImageAttachments(_journal);
    final canSave = !_saving && _contentDirty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 上半部分：无边框正文 + 照片网格在同一可滚动区域，视觉像一张纸。
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _contentCtrl,
                    minLines: 4,
                    maxLines: null,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    cursorColor: AppColors.accent,
                    style: const TextStyle(
                      fontSize: 15,
                      height: 1.58,
                      color: AppColors.fg,
                      fontWeight: FontWeight.w500,
                    ),
                    // 用 collapsed 隐藏所有边框/填充，让文字看起来直接写在卡片上。
                    decoration: InputDecoration.collapsed(
                      hintText: context.l10n.writeSomething,
                    ),
                  ),
                  if (images.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: images
                          .map((image) => _buildImageTile(image))
                          .toList(),
                    ),
                  ],
                ],
              ),
            ),
          ),
          // 底部固定 toolbar：拍照 / 选图 / 保存正文 三件套对齐
          const SizedBox(height: 10),
          Row(
            children: [
              _JournalDetailActionChip(
                icon: Icons.photo_camera_outlined,
                label: context.l10n.cameraLabel,
                onTap: _saving ? null : () => _addImage(ImageSource.camera),
              ),
              const SizedBox(width: 8),
              _JournalDetailActionChip(
                icon: Icons.photo_library_outlined,
                label: context.l10n.selectPhoto,
                onTap: _saving ? null : () => _addImage(ImageSource.gallery),
              ),
              const Spacer(),
              _JournalDetailSaveChip(
                enabled: canSave,
                saving: _saving,
                onTap: canSave ? _saveContent : null,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildImageTile(JournalAttachment image) {
    return GestureDetector(
      onTap: () => _openImageViewer(image),
      child: Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 104,
              height: 104,
              child: _JournalImage(
                path: image.path,
                fit: BoxFit.cover,
                errorBuilder: (_) => Container(
                  width: 104,
                  height: 104,
                  color: AppColors.bg,
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.broken_image_outlined,
                    color: AppColors.muted,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: GestureDetector(
              onTap: _saving ? null : () => _deleteAttachment(image),
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.close_rounded,
                  color: Colors.white,
                  size: 16,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAudio() {
    final audios = _journalAudioAttachments(_journal);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _JournalDetailActionChip(
          icon: _recordingAudio
              ? Icons.stop_circle_outlined
              : Icons.mic_none_rounded,
          label: _recordingAudio
              ? context.l10n.stopRecording
              : context.l10n.addRecording,
          active: _recordingAudio,
          onTap: _saving ? null : _toggleAudioRecording,
        ),
        const SizedBox(height: 14),
        if (audios.isEmpty)
          _JournalDetailEmpty(label: context.l10n.noAudioYet)
        else
          Column(
            children: audios.map((audio) => _buildAudioTile(audio)).toList(),
          ),
      ],
    );
  }

  Widget _buildAudioTile(JournalAttachment audio) {
    final playing = _playingAudioId == audio.id;
    final title = audio.label.isEmpty
        ? context.l10n.recordingLabel
        : audio.label;
    final timestamp = _journalTimestampLabel(context.l10n, audio.createdAt);
    final duration = _journalAttachmentDuration(audio.durationMs);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: (playing ? AppColors.accent : AppColors.bg).withValues(
          alpha: playing ? 0.10 : 0.62,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.accent.withValues(alpha: playing ? 0.25 : 0.10),
        ),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => _toggleAudio(audio),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.accent.withValues(alpha: 0.14),
              ),
              child: Icon(
                playing ? Icons.stop_rounded : Icons.play_arrow_rounded,
                color: AppColors.accent,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.fg,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '$timestamp · $duration',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: _saving ? null : () => _deleteAttachment(audio),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                Icons.delete_outline_rounded,
                color: AppColors.muted.withValues(alpha: 0.7),
                size: 20,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMood() {
    return MoodPickerGrid(
      selected: _journal.mood,
      enabled: !_saving,
      onSelected: _changeMood,
    );
  }
}

class _JournalViewerButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _JournalViewerButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: ClipOval(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            width: 44,
            height: 44,
            color: Colors.white.withValues(alpha: 0.14),
            child: Icon(icon, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

class _JournalDetailEmpty extends StatelessWidget {
  final String label;

  const _JournalDetailEmpty({required this.label});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(top: 42),
        child: Text(label, style: TextStyle(color: AppColors.muted)),
      ),
    );
  }
}

/// 详情页里的操作按钮（拍照 / 选照片 / 录音）。
class _JournalDetailActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback? onTap;

  const _JournalDetailActionChip({
    required this.icon,
    required this.label,
    this.active = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: active
              ? AppColors.accent.withValues(alpha: 0.12)
              : AppColors.bg.withValues(alpha: 0.62),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 17,
              color: active ? AppColors.accent : AppColors.muted,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: active ? AppColors.accent : AppColors.fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 跟 [_JournalDetailActionChip] 等高度，但用主色实底表示这是主操作。
class _JournalDetailSaveChip extends StatelessWidget {
  final bool enabled;
  final bool saving;
  final VoidCallback? onTap;

  const _JournalDetailSaveChip({
    required this.enabled,
    required this.saving,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: enabled
              ? AppColors.accent
              : AppColors.muted.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.check_rounded,
              size: 17,
              color: enabled ? Colors.white : AppColors.muted,
            ),
            const SizedBox(width: 6),
            Text(
              saving ? context.l10n.savingContent : context.l10n.saveContentBtn,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: enabled ? Colors.white : AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _journalAttachmentDuration(int? ms) {
  if (ms == null) return '--';
  final seconds = (ms / 1000).round();
  final min = seconds ~/ 60;
  final sec = seconds % 60;
  return min > 0 ? '$min:${sec.toString().padLeft(2, '0')}' : '${sec}s';
}

class _JournalEmptyState extends StatelessWidget {
  final dynamic l10n;

  const _JournalEmptyState({required this.l10n});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.07),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.auto_stories_rounded,
              size: 36,
              color: AppColors.accent.withValues(alpha: 0.3),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.journalEmpty,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: AppColors.fg,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            l10n.journalHint,
            style: TextStyle(fontSize: 13, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

// ── Journal date tab content ─────────────────────────────────────────────────

class _JournalDateTabContent extends StatefulWidget {
  final ValueNotifier<int> reloadNotifier;
  final String searchQuery;
  final _JournalFilter filter;

  const _JournalDateTabContent({
    required this.reloadNotifier,
    required this.searchQuery,
    required this.filter,
  });

  @override
  State<_JournalDateTabContent> createState() => _JournalDateTabContentState();
}

class _JournalDateTabContentState extends State<_JournalDateTabContent>
    with SingleTickerProviderStateMixin {
  final _db = DatabaseService.instance;
  List<JournalModel> _journals = [];
  bool _loading = true;
  bool _isLoading = false;
  DateTime _selectedDate = DateTime.now();
  DateTime _displayMonth = DateTime.now();
  bool _monthMode = false;
  late AnimationController _expandCtrl;
  late Animation<double> _expandAnim;
  double _dragAccum = 0;

  Map<String, _DotStatus>? _dotStatusCache;
  List<JournalModel>? _selectedDateJournalsCache;
  DateTime? _selectedDateJournalsCacheDate;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedDate = DateTime(now.year, now.month, now.day);
    _displayMonth = DateTime(now.year, now.month);
    _expandCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _expandAnim = CurvedAnimation(parent: _expandCtrl, curve: Curves.easeInOut);
    _load();
    widget.reloadNotifier.addListener(_load);
  }

  @override
  void dispose() {
    _expandCtrl.dispose();
    widget.reloadNotifier.removeListener(_load);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _JournalDateTabContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.searchQuery != widget.searchQuery ||
        oldWidget.filter != widget.filter) {
      _dotStatusCache = null;
      _selectedDateJournalsCache = null;
      _selectedDateJournalsCacheDate = null;
    }
  }

  Future<void> _load() async {
    if (_isLoading) return;
    _isLoading = true;
    try {
      final local = await _db.getJournals();
      if (!mounted) return;
      _updateJournals(_buildMergedList(local, []), isFirstLoad: _loading);

      try {
        final server = await CloudService.instance.fetchJournals().timeout(
          const Duration(seconds: 8),
          onTimeout: () => <Map<String, dynamic>>[],
        );
        if (!mounted) return;
        _updateJournals(_buildMergedList(local, server), isFirstLoad: false);
      } catch (_) {
        // Local journal entries are already visible.
      }
    } finally {
      _isLoading = false;
    }
  }

  List<JournalModel> _buildMergedList(
    List<JournalModel> local,
    List<Map<String, dynamic>> server,
  ) {
    final serverMap = {for (final m in server) m['id'] as String: m};
    final localIds = local.map((j) => j.id).toSet();
    final merged = <JournalModel>[...local];
    for (final entry in serverMap.entries) {
      if (!localIds.contains(entry.key)) {
        merged.add(JournalModel.fromMap(entry.value));
      }
    }
    merged.sort((a, b) => b.journalDate.compareTo(a.journalDate));
    return merged;
  }

  void _updateJournals(
    List<JournalModel> journals, {
    required bool isFirstLoad,
  }) {
    _dotStatusCache = null;
    _selectedDateJournalsCache = null;
    setState(() {
      _journals = journals;
      if (isFirstLoad) _loading = false;
    });
  }

  String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  DateTime _journalCalendarDate(JournalModel j) => j.journalDate;

  List<JournalModel> get _visibleJournals {
    return _journals
        .where(
          (j) => _journalMatchesView(
            j,
            searchQuery: widget.searchQuery,
            filter: widget.filter,
          ),
        )
        .toList();
  }

  Map<String, _DotStatus> get _dotStatusByDate {
    if (_dotStatusCache != null) return _dotStatusCache!;
    final map = <String, _DotStatus>{};
    for (final j in _visibleJournals) {
      final k = _dateKey(_journalCalendarDate(j));
      map[k] = _DotStatus.pending;
    }
    _dotStatusCache = map;
    return map;
  }

  List<JournalModel> get _selectedDateJournals {
    if (_selectedDateJournalsCacheDate == _selectedDate &&
        _selectedDateJournalsCache != null) {
      return _selectedDateJournalsCache!;
    }
    final key = _dateKey(_selectedDate);
    final list =
        _visibleJournals
            .where((j) => _dateKey(_journalCalendarDate(j)) == key)
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    _selectedDateJournalsCache = list;
    _selectedDateJournalsCacheDate = _selectedDate;
    return list;
  }

  List<List<DateTime>> _calendarRows(DateTime month) {
    final first = DateTime(month.year, month.month, 1);
    final last = DateTime(month.year, month.month + 1, 0);
    final start = first.subtract(Duration(days: first.weekday - 1));
    final end = last.add(Duration(days: 7 - last.weekday));
    final dates = <DateTime>[];
    for (var d = start; !d.isAfter(end); d = d.add(const Duration(days: 1))) {
      dates.add(d);
    }
    final rows = <List<DateTime>>[];
    for (int i = 0; i < dates.length; i += 7) {
      rows.add(dates.sublist(i, math.min(i + 7, dates.length)));
    }
    return rows;
  }

  int _weekRowIndex(List<List<DateTime>> rows, DateTime date) {
    for (int i = 0; i < rows.length; i++) {
      if (rows[i].any((d) => _sameDay(d, date))) return i;
    }
    return 0;
  }

  void _toggle() {
    if (_monthMode) {
      setState(() {
        _monthMode = false;
        _displayMonth = DateTime(_selectedDate.year, _selectedDate.month);
      });
      _expandCtrl.reverse();
    } else {
      setState(() => _monthMode = true);
      _expandCtrl.forward();
    }
  }

  void _onDragUpdate(DragUpdateDetails d) {
    _dragAccum += d.delta.dy;
    if (_dragAccum > 14 && !_monthMode) {
      setState(() => _monthMode = true);
      _expandCtrl.forward();
    }
    if (_dragAccum < -14 && _monthMode) {
      setState(() {
        _monthMode = false;
        _displayMonth = DateTime(_selectedDate.year, _selectedDate.month);
      });
      _expandCtrl.reverse();
    }
  }

  void _onDragEnd(DragEndDetails _) => _dragAccum = 0;

  String _monthLabel(DateTime d, AppLocalizations l10n) {
    final monthNames = [
      l10n.monthJanuary,
      l10n.monthFebruary,
      l10n.monthMarch,
      l10n.monthApril,
      l10n.monthMay,
      l10n.monthJune,
      l10n.monthJuly,
      l10n.monthAugust,
      l10n.monthSeptember,
      l10n.monthOctober,
      l10n.monthNovember,
      l10n.monthDecember,
    ];
    final m = monthNames[d.month - 1];
    return l10n.yearMonthFormat(m, '${d.year}');
  }

  Future<void> _deleteJournal(JournalModel journal) async {
    await _db.deleteJournal(journal.id);
    CloudService.instance.deleteJournal(journal.id);
    _dotStatusCache = null;
    _selectedDateJournalsCache = null;
    setState(() => _journals.removeWhere((j) => j.id == journal.id));
  }

  Future<void> _toggleFavorite(JournalModel journal) async {
    final updated = journal.copyWith(isFavorite: !journal.isFavorite);
    await _db.updateJournal(updated);
    CloudService.instance.updateJournal(updated.id, updated.toMap());
    if (!mounted) return;
    _selectedDateJournalsCache = null;
    setState(() {
      final idx = _journals.indexWhere((j) => j.id == updated.id);
      if (idx >= 0) _journals[idx] = updated;
    });
    showAppToast(
      context,
      message: updated.isFavorite
          ? context.l10n.favoriteAdded
          : context.l10n.favoriteRemoved,
      icon: updated.isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
    );
  }

  void _openJournalDetail(JournalModel j) {
    _showJournalDetailSheet(
      context,
      j,
      onChanged: (updated) async {
        await _db.updateJournal(updated);
        CloudService.instance.updateJournal(updated.id, updated.toMap());
        _dotStatusCache = null;
        _selectedDateJournalsCache = null;
        setState(() {
          final idx = _journals.indexWhere((x) => x.id == updated.id);
          if (idx >= 0) _journals[idx] = updated;
        });
      },
    );
  }

  String _countLabel(AppLocalizations l10n, int count) {
    return l10n.journalCount(count);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dotMap = _dotStatusByDate;
    final rows = _calendarRows(_displayMonth);
    final weekRowIdx = _weekRowIndex(rows, _selectedDate);
    final weekDayLabels = TaskFormat.weekdayShort(l10n);
    final selectedJournals = _selectedDateJournals;

    return Column(
      children: [
        // Calendar card
        GestureDetector(
          onVerticalDragUpdate: _onDragUpdate,
          onVerticalDragEnd: _onDragEnd,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.93),
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.07),
                  blurRadius: 18,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 8, 4),
                  child: Row(
                    children: [
                      Text(
                        _monthLabel(_displayMonth, l10n),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: AppColors.fg,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const Spacer(),
                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 200),
                        opacity: _monthMode ? 1.0 : 0.0,
                        child: Row(
                          children: [
                            _SmallIconBtn(
                              icon: Icons.chevron_left,
                              onTap: () => setState(
                                () => _displayMonth = DateTime(
                                  _displayMonth.year,
                                  _displayMonth.month - 1,
                                ),
                              ),
                            ),
                            _SmallIconBtn(
                              icon: Icons.chevron_right,
                              onTap: () => setState(
                                () => _displayMonth = DateTime(
                                  _displayMonth.year,
                                  _displayMonth.month + 1,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      _SmallIconBtn(
                        icon: _monthMode
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        onTap: _toggle,
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    children: weekDayLabels
                        .map(
                          (lbl) => Expanded(
                            child: Center(
                              child: Text(
                                lbl,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.muted,
                                ),
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
                const SizedBox(height: 2),
                _ActivityCalendarGrid(
                  expandAnim: _expandAnim,
                  displayMonth: _displayMonth,
                  selectedDate: _selectedDate,
                  today: today,
                  dotMap: dotMap,
                  rows: rows,
                  weekRowIndex: weekRowIdx,
                  onSelectDate: (date) {
                    if (_selectedDate != date) {
                      _selectedDateJournalsCache = null;
                    }
                    setState(() {
                      _selectedDate = date;
                      if (_monthMode) {
                        _displayMonth = DateTime(date.year, date.month);
                      }
                    });
                  },
                ),
                const SizedBox(height: 6),
              ],
            ),
          ),
        ),
        // Date label + count
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
          child: Row(
            children: [
              Text(
                TaskFormat.dateLabel(l10n, _selectedDate, today),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.accent,
                ),
              ),
              const SizedBox(width: 8),
              if (selectedJournals.isNotEmpty) ...[
                _LegendDot(color: AppColors.accentOrange),
                const SizedBox(width: 3),
                Text(
                  _countLabel(l10n, selectedJournals.length),
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.accentOrange,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
        // Journal list for selected date
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : selectedJournals.isEmpty
              ? _JournalDateEmptyState(
                  date: _selectedDate,
                  today: today,
                  l10n: l10n,
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
                  itemCount: selectedJournals.length,
                  itemBuilder: (ctx, i) {
                    final journal = selectedJournals[i];
                    return _JournalCardCompact(
                      journal: journal,
                      onDelete: () => _deleteJournal(journal),
                      onToggleFavorite: () => _toggleFavorite(journal),
                      onOpen: () => _openJournalDetail(journal),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

enum _DotStatus { done, pending, both }

class _ActivityCalendarGrid extends StatelessWidget {
  final Animation<double> expandAnim;
  final DateTime displayMonth;
  final DateTime selectedDate;
  final DateTime today;
  final Map<String, _DotStatus> dotMap;
  final List<List<DateTime>> rows;
  final int weekRowIndex;
  final void Function(DateTime) onSelectDate;

  const _ActivityCalendarGrid({
    required this.expandAnim,
    required this.displayMonth,
    required this.selectedDate,
    required this.today,
    required this.dotMap,
    required this.rows,
    required this.weekRowIndex,
    required this.onSelectDate,
  });

  String _dk(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  bool _same(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    const rowH = 44.0;
    final numRows = rows.length;

    return AnimatedBuilder(
      animation: expandAnim,
      builder: (_, __) {
        final t = expandAnim.value;
        final height = rowH + t * ((numRows - 1) * rowH);

        return ClipRect(
          child: SizedBox(
            height: height,
            child: Stack(
              children: List.generate(numRows, (ri) {
                final row = rows[ri];
                final naturalTop = ri * rowH;
                final weekTop = (ri - weekRowIndex) * rowH;
                final top = weekTop + t * (naturalTop - weekTop);
                final opacity = ri == weekRowIndex ? 1.0 : t.clamp(0.0, 1.0);

                return Positioned(
                  top: top,
                  left: 6,
                  right: 6,
                  height: rowH,
                  child: Opacity(
                    opacity: opacity,
                    child: Row(
                      children: row.map((date) {
                        final isSelected = _same(date, selectedDate);
                        final isToday = _same(date, today);
                        final isCurrent = date.month == displayMonth.month;
                        final status = dotMap[_dk(date)];

                        return Expanded(
                          child: GestureDetector(
                            onTap: () => onSelectDate(date),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: isSelected
                                        ? AppColors.accent
                                        : isToday
                                        ? AppColors.accent.withValues(
                                            alpha: 0.13,
                                          )
                                        : Colors.transparent,
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    '${date.day}',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: isSelected || isToday
                                          ? FontWeight.w700
                                          : FontWeight.w400,
                                      color: isSelected
                                          ? Colors.white
                                          : isToday
                                          ? AppColors.accent
                                          : isCurrent
                                          ? AppColors.fg
                                          : AppColors.muted.withValues(
                                              alpha: 0.35,
                                            ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                SizedBox(
                                  height: 6,
                                  child: status == null
                                      ? null
                                      : Row(
                                          mainAxisSize: MainAxisSize.min,
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            if (status == _DotStatus.done ||
                                                status == _DotStatus.both)
                                              _Dot(
                                                color: isSelected
                                                    ? Colors.white.withValues(
                                                        alpha: 0.8,
                                                      )
                                                    : AppColors.accentGreen,
                                              ),
                                            if (status == _DotStatus.both)
                                              const SizedBox(width: 2),
                                            if (status == _DotStatus.pending ||
                                                status == _DotStatus.both)
                                              _Dot(
                                                color: isSelected
                                                    ? Colors.white.withValues(
                                                        alpha: 0.6,
                                                      )
                                                    : AppColors.accentOrange,
                                              ),
                                          ],
                                        ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                );
              }),
            ),
          ),
        );
      },
    );
  }
}

class _SmallIconBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _SmallIconBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.all(7),
      child: Icon(icon, size: 22, color: AppColors.muted),
    ),
  );
}

class _LegendDot extends StatelessWidget {
  final Color color;
  const _LegendDot({required this.color});

  @override
  Widget build(BuildContext context) => Container(
    width: 7,
    height: 7,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
  );
}

class _Dot extends StatelessWidget {
  final Color color;
  const _Dot({required this.color});

  @override
  Widget build(BuildContext context) => Container(
    width: 5,
    height: 5,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
  );
}

class _JournalDateEmptyState extends StatelessWidget {
  final DateTime date;
  final DateTime today;
  final dynamic l10n;

  const _JournalDateEmptyState({
    required this.date,
    required this.today,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    final isToday =
        date.year == today.year &&
        date.month == today.month &&
        date.day == today.day;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.07),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.calendar_today_rounded,
              size: 36,
              color: AppColors.accent.withValues(alpha: 0.3),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            isToday
                ? context.l10n.noNotesToday
                : context.l10n.noNotesForDate(
                    TaskFormat.dateLabel(l10n, date, today),
                  ),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: AppColors.fg,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            context.l10n.noNotesRecorded,
            style: TextStyle(fontSize: 13, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

// ── Rich layered background matching the reference design ──────────────────
class _AppBackground extends StatelessWidget {
  const _AppBackground();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ThemeService.instance,
      builder: (context, _) {
        return SizedBox.expand(
          child: Stack(
            children: [
              // Base gradient dynamically selected from ThemeService
              Container(
                decoration: BoxDecoration(
                  gradient: ThemeService.instance.backgroundGradient,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ── Edit journal sheet (used in MainShell) ───────────────────────────────────

class _ShellEditJournalSheet extends StatefulWidget {
  final JournalModel journal;
  final Future<void> Function(JournalModel) onSave;

  const _ShellEditJournalSheet({required this.journal, required this.onSave});

  @override
  State<_ShellEditJournalSheet> createState() => _ShellEditJournalSheetState();
}

class _ShellEditJournalSheetState extends State<_ShellEditJournalSheet> {
  late TextEditingController _contentCtrl;

  @override
  void initState() {
    super.initState();
    _contentCtrl = TextEditingController(text: widget.journal.content);
  }

  @override
  void dispose() {
    _contentCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final content = _contentCtrl.text.trim();
    if (content.isEmpty) return;
    final updated = widget.journal.copyWith(content: content);
    await widget.onSave(updated);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardAwareSheet(
      keyboardGapColor: Colors.white,
      child: SafeArea(
        top: false,
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.78,
          ),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  context.l10n.journalEditTitle,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.fg,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _contentCtrl,
                  maxLines: 6,
                  autofocus: false,
                  style: const TextStyle(
                    fontSize: 15,
                    height: 1.6,
                    color: AppColors.fg,
                  ),
                  decoration: InputDecoration(
                    hintText: context.l10n.writeSomething,
                    hintStyle: TextStyle(color: AppColors.muted),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppColors.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: AppColors.accent,
                        width: 1.5,
                      ),
                    ),
                    contentPadding: const EdgeInsets.all(14),
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      context.l10n.saveChanges,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
