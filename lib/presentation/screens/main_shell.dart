import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/scheduler.dart';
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
import '../widgets/paywall_dialog.dart';
import '../widgets/guide_overlay.dart';
import '../widgets/glass_container.dart';
import '../widgets/liquid_glass_navigation_bar.dart';
import 'home/home_screen.dart';
import 'expense/expense_screen.dart';
import 'profile/profile_screen.dart';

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
  final _expenseReloadNotifier = ValueNotifier<int>(0);
  final _expenseAddNotifier = ValueNotifier<int>(0);
  int _index = 0;
  int _recordTabIndex = 1;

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
  // 音量条动画数据
  final List<_VoiceBar> _bars = List.generate(21, (i) {
    const ratios = [
      0.2,
      0.3,
      0.4,
      0.5,
      0.6,
      0.7,
      0.5,
      0.3,
      0.5,
      0.8,
      1.0,
      0.8,
      0.5,
      0.3,
      0.5,
      0.7,
      0.6,
      0.5,
      0.4,
      0.3,
      0.2,
    ];
    return _VoiceBar(ratio: ratios[i.clamp(0, ratios.length - 1)]);
  });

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
      _quickRecordChannel.invokeMethod<bool>('check').then((val) {
        if (val == true) {
          _triggerQuickRecord();
        }
      });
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
      GuideOverlay.checkAndShow(context);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    NotificationService.instance.stopReminderPolling();
    _homeReloadNotifier.dispose();
    _journalReloadNotifier.dispose();
    _expenseReloadNotifier.dispose();
    _expenseAddNotifier.dispose();
    _countdownTimer?.cancel();
    _recordingStartupTimer?.cancel();
    _ampSub?.cancel();
    _textSub?.cancel();
    _session?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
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
    final userKey = ValueKey(user?.id ?? 'anonymous');
    return [
      HomeScreen(key: userKey, reloadTrigger: _homeReloadNotifier),
      ExpenseScreen(
        reloadTrigger: _expenseReloadNotifier,
        addTrigger: _expenseAddNotifier,
      ),
      _RecordScreen(
        initialTab: _recordTabIndex,
        onTabChanged: (tab) {
          setState(() => _recordTabIndex = tab);
        },
        journalReloadNotifier: _journalReloadNotifier,
      ),
      ProfileScreen(
        user: user,
        isLoggedIn: isLoggedIn,
        onLogin: () async {
          await SessionService.instance.logout();
          if (!mounted) return;
          Navigator.of(context).pushReplacementNamed('/welcome');
        },
        onProfileUpdated: () => setState(() {}),
      ),
    ];
  }

  // ─── Voice Recording ──────────────────────────────────────

  static const _maxRecordSeconds = 60;

  Future<void> _startRecording() async {
    final status = QuotaService.instance.status;
    if (!status.canRecord) {
      _showQuotaPaywall();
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
    setState(() => _recording = true);
    _recordingStartupTimer?.cancel();
    _recordingStartupTimer = Timer(const Duration(seconds: 12), () {
      if (!mounted || token != _recordingToken || !_startingRecording) return;
      debugPrint('[Voice] STT startup timed out.');
      _cancelRequested = true;
      _startingRecording = false;
      _resetRecording();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.recognitionFailed)));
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
          setState(() {
            _amp = v;
            for (final b in _bars) {
              b.update(v);
            }
          });
        }
      });
      _textSub = s.partialText.listen((v) {
        if (!mounted) return;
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
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.l10n.recognitionFailed)));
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

    setState(() => _processing = true);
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
      if (input.isEmpty) {
        setState(() {
          _processing = false;
          _recError = context.l10n.noSpeechDetected;
        });
        return;
      }
      debugPrint('[Voice] Input for LLM: "$input"');
      // ── Intent classification: ask LLM if this is memo, expense, or journal ──
      final result = await DashScopeLlmService.instance.classifyAndParse(
        input,
        groups: const [],
        locale: LocaleService.instance.localeCode,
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
          await QuotaService.instance.recordUsage();
          _journalReloadNotifier.value++;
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
          await QuotaService.instance.recordUsage();
          _expenseReloadNotifier.value++;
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
          await QuotaService.instance.recordUsage();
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.networkWeakManual),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 92),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );

        final userId = SessionService.instance.currentUserId;

        final partialPrefill = _recText.replaceAll('[processing]', '').trim();

        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          barrierColor: Colors.black.withValues(alpha: 0.22),
          builder: (_) => AddTaskSheet(
            groups: const [],
            prefillText: partialPrefill.isNotEmpty ? partialPrefill : null,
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
              setState(() => _index = 0);
            },
          ),
        );
      }
    }
  }

  String _defaultExpenseCurrency() {
    final locale = LocaleService.instance.localeCode;
    if (locale == 'zh') return 'CNY';
    if (locale == 'ja') return 'JPY';
    return 'USD';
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
            await QuotaService.instance.recordUsage();
            _journalReloadNotifier.value++;
          }
        })
        .catchError((e) {
          debugPrint('[Manual] error saving journal: $e');
          if (mounted) {
            setState(() => _recError = '保存失败，请稍后重试');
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
      _recError = null;
      _recSeconds = 0;
      _recordingEndedAt = null;
      _session = null;
      for (final b in _bars) {
        b.reset();
      }
    });
  }

  void _onNavTap(int i) {
    if (i == 0 && _index != 0) _homeReloadNotifier.value++;
    if (i == 1 && _index != 1) _expenseReloadNotifier.value++;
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
          if (_recording) _buildRecordOverlay(),
          _DraggableLiquidActionButton(
            visible: _index <= 2 && !_recording && !_processing,
            onTap: _handleQuickActionTap,
          ),
          // 悬浮毛玻璃导航栏
          _buildFloatingNav(context, l10n, bottom),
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
        _expenseAddNotifier.value++;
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
                    icon: Icons.receipt_long_rounded,
                    label: l10n.navStats,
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
    final showCountdown = remain <= 10 && !_processing;
    final bottom = MediaQuery.of(context).padding.bottom;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          // 极简微弱磨砂暗色模态蒙版，保留主屏幕视感
          GestureDetector(
            onTap: () {
              if (_recError != null) {
                _dismissError();
              } else if (_recording && !_processing) {
                _finishRecording(); // 点击气泡外任意空白即快捷分析并生成内容
              }
            },
            behavior: HitTestBehavior.opaque,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              color: _isCancelZone
                  ? AppColors.accentRed.withValues(alpha: 0.05)
                  : Colors.black.withValues(alpha: 0.12),
            ),
          ),

          // 右下角专属流式聊天气泡 (动态撑高，精准尾部对齐麦克风)
          Positioned(
            bottom: bottom + 84, // 避开导航栏右侧的 64px 语音按钮
            right: 16,
            left: 48, // 保证左侧舒展横向生存空间
            child: AnimatedScale(
              duration: const Duration(milliseconds: 200),
              scale: _isCancelZone ? 0.95 : 1.0,
              curve: Curves.easeOutBack,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.all(16),
                    clipBehavior: Clip.antiAlias, // 剪裁任何子波浪线，确保100%不溢出气泡框
                    decoration: BoxDecoration(
                      color: _isCancelZone
                          ? const Color(0xFFFFF2F2)
                          : Colors.white.withValues(alpha: 0.96),
                      borderRadius: BorderRadius.circular(22), // 完美的四周圆角
                      border: Border.all(
                        color: _isCancelZone
                            ? AppColors.accentRed.withValues(alpha: 0.4)
                            : AppColors.accent.withValues(alpha: 0.18),
                        width: 1.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 20,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min, // 核心所在：随着识别内容增多气泡自适应增高！
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 头部状态与倒计时
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: _isCancelZone
                                        ? AppColors.accentRed
                                        : AppColors.accent,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _isCancelZone ? '松开取消录音' : '正在倾听您说话...',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: _isCancelZone
                                        ? AppColors.accentRed
                                        : AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                            if (showCountdown)
                              Text(
                                '剩余 $remain 秒',
                                style: TextStyle(
                                  color: remain <= 3
                                      ? AppColors.accentRed
                                      : AppColors.accent,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // 实时语音转文字（流式输出承载区，动态包裹）
                        ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: 32,
                            maxHeight: 150,
                          ),
                          child: SingleChildScrollView(
                            physics: const BouncingScrollPhysics(),
                            child: _processing
                                ? Row(
                                    children: [
                                      const SizedBox(
                                        width: 12,
                                        height: 12,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 1.5,
                                          color: AppColors.muted,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        l10n.analyzing,
                                        style: const TextStyle(
                                          color: AppColors.muted,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  )
                                : _recError != null
                                ? Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _recError!,
                                        style: const TextStyle(
                                          color: AppColors.accentRed,
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        l10n.tapToDismiss,
                                        style: TextStyle(
                                          color: AppColors.muted.withValues(
                                            alpha: 0.5,
                                          ),
                                          fontSize: 10,
                                        ),
                                      ),
                                    ],
                                  )
                                : Text(
                                    _recText.isEmpty ||
                                            _recText == '[processing]'
                                        ? (_isCancelZone
                                              ? '松开立刻取消本次记录'
                                              : '请说话，您的声音将自动被转为文字，松开即保存...')
                                        : _recText,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      height: 1.4,
                                      color: _isCancelZone
                                          ? AppColors.accentRed
                                          : (_recText.isEmpty ||
                                                    _recText == '[processing]'
                                                ? Colors.black38
                                                : AppColors.fg),
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 10),

                        // 精致的小微波振幅显示条
                        SizedBox(
                          height: 20,
                          child: _VoiceBarWidget(
                            bars: _bars,
                            amp: _amp,
                            isCancel: _isCancelZone,
                            isProcessing: _processing,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 实体的聊天气泡尾巴：三角形。右侧外间距26，使尖端对齐 64px 语音圆钮中心
                  Padding(
                    padding: const EdgeInsets.only(right: 26),
                    child: CustomPaint(
                      size: const Size(12, 8),
                      painter: _TrianglePainter(
                        color: _isCancelZone
                            ? const Color(0xFFFFF2F2)
                            : Colors.white.withValues(alpha: 0.96),
                        borderColor: _isCancelZone
                            ? AppColors.accentRed.withValues(alpha: 0.4)
                            : AppColors.accent.withValues(alpha: 0.18),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Triangle Painter (for speech bubble tail pointing perfectly down) ───
class _TrianglePainter extends CustomPainter {
  final Color color;
  final Color borderColor;

  _TrianglePainter({required this.color, required this.borderColor});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final borderPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    final path = Path()
      ..moveTo(0, -0.5) // 稍微向上移0.5像素与气泡底边无缝衔接
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, -0.5)
      ..close();

    // 填充三角形
    canvas.drawPath(path, paint);

    // 仅绘制三角形的左右两侧斜边，不封顶（连接气泡处），从而产生完美的物理结合
    final borderPath = Path()
      ..moveTo(0, -0.5)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, -0.5);
    canvas.drawPath(borderPath, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _TrianglePainter old) =>
      old.color != color || old.borderColor != borderColor;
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
  final VoidCallback onMicStart;
  final void Function(double verticalRatio) onMicDrag;
  final VoidCallback onMicEnd;
  final VoidCallback onMicCancel;

  const _MicFab({
    required this.visible,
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
          label: '语音输入',
          child: GestureDetector(
            onLongPressStart: (_) {
              _scale.reverse();
              setState(() => _pressing = true);
              widget.onMicStart();
            },
            onLongPressMoveUpdate: (d) {
              final double distance = d.localOffsetFromOrigin.distance;
              final leavesArea = distance > 40.0;
              widget.onMicDrag(leavesArea ? 1.0 : 0.0);
            },
            onLongPressEnd: (_) {
              _scale.forward();
              setState(() => _pressing = false);
              widget.onMicEnd();
            },
            onLongPressCancel: () {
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
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 140),
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.accent.withValues(
                              alpha: _pressing ? 0.18 : 0.10,
                            ),
                          ),
                          child: Icon(
                            Icons.mic_rounded,
                            color: AppColors.accent,
                            size: _pressing ? 28 : 26,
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

// ─── Mic Wave Painter ──────────────────────────────────────

// ─── Voice Bar Animation ───────────────────────────────────

class _VoiceBar {
  final double ratio;
  double _height = 0;
  bool _growing = true;
  double _animProgress = 0;
  late int _duration;

  _VoiceBar({required this.ratio}) {
    _duration = 300 + (ratio * 500).round();
    _animProgress = math.Random().nextDouble();
  }

  double get height => _height;

  void update(double amp) {
    final maxH = (20 * ratio * (0.3 + amp * 1.2)).clamp(6.0, 80.0);
    final step = 16.0 / _duration;
    _animProgress += step;
    if (_animProgress >= 1.0) {
      _animProgress = 0;
      _growing = !_growing;
    }
    double t = _animProgress;
    t = t * t * (3 - 2 * t); // smoothstep
    _height = _growing ? maxH * t : maxH * (1 - t);
    _height = _height.clamp(5.0, 80.0);
  }

  void reset() {
    _height = 0;
    _animProgress = 0;
    _growing = true;
  }
}

class _VoiceBarWidget extends StatefulWidget {
  final List<_VoiceBar> bars;
  final double amp;
  final bool isCancel;
  final bool isProcessing;

  const _VoiceBarWidget({
    required this.bars,
    required this.amp,
    required this.isCancel,
    required this.isProcessing,
  });

  @override
  State<_VoiceBarWidget> createState() => _VoiceBarWidgetState();
}

class _VoiceBarWidgetState extends State<_VoiceBarWidget>
    with SingleTickerProviderStateMixin {
  Ticker? _ticker;
  double _elapsedMs = 0;
  DateTime? _lastTick;
  static const _frameIntervalMs =
      33; // ~30fps instead of 60fps — enough for smooth audio viz

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((_) {
      if (!mounted) return;
      final now = DateTime.now();
      final dt = _lastTick != null
          ? now.difference(_lastTick!).inMilliseconds.toDouble()
          : _frameIntervalMs;
      _lastTick = now;

      // Throttle: only repaint every ~33ms
      if (dt >= _frameIntervalMs) {
        _elapsedMs += dt;
        setState(() {});
      }
    });
    _ticker!.start();
  }

  @override
  void dispose() {
    _ticker?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        size: const Size(double.infinity, 24),
        painter: _VoiceBarPainter(
          bars: widget.bars,
          amp: widget.amp,
          isCancel: widget.isCancel,
          isProcessing: widget.isProcessing,
          elapsedMs: _elapsedMs,
        ),
      ),
    );
  }
}

class _VoiceBarPainter extends CustomPainter {
  final List<_VoiceBar> bars;
  final double amp;
  final bool isCancel;
  final bool isProcessing;
  final double elapsedMs;

  _VoiceBarPainter({
    required this.bars,
    required this.amp,
    required this.isCancel,
    required this.isProcessing,
    required this.elapsedMs,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;

    final ms = elapsedMs;

    if (isProcessing) {
      // AI processing: pulsing wave, 3 layers, step=5 for perf
      final waveCount = 3;
      for (int w = 0; w < waveCount; w++) {
        final phase = ms / 180.0 - w * (math.pi / 2.5);
        final baseAmp = 8.0 - w * 2.0;
        final freq = 0.018 + w * 0.003;

        final path = Path();
        bool first = true;
        for (double sx = 0; sx < size.width; sx += 5) {
          final envelope = math.sin(sx / size.width * math.pi);
          final sy =
              size.height / 2 +
              math.sin(sx * freq + phase) * baseAmp * envelope;
          if (first) {
            path.moveTo(sx, sy);
            first = false;
          }
          path.lineTo(sx, sy);
        }

        final opacity = (0.8 - w * 0.25).clamp(0.0, 1.0);
        paint.shader = LinearGradient(
          colors: [
            const Color(0xFF5E5CE6).withValues(alpha: opacity),
            const Color(0xFFBF5AF2).withValues(alpha: opacity),
            const Color(0xFFFF453A).withValues(alpha: opacity),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
        canvas.drawPath(path, paint);
      }
    } else {
      // Recording: dynamic sine waves, 3 layers, step=5 for perf
      final waveCount = 3;
      final dynamicAmp = (4.0 + amp * 10.0).clamp(3.0, 12.0);

      for (int w = 0; w < waveCount; w++) {
        final phase = ms / 280.0 - w * (math.pi / 3.0);
        final currentAmp = dynamicAmp * (1.0 - w * 0.25);
        final freq = (0.012 + w * 0.003) * (1.0 + amp * 0.2);

        final path = Path();
        bool first = true;
        for (double sx = 0; sx < size.width; sx += 5) {
          final envelope = math.sin(sx / size.width * math.pi);
          final sy =
              size.height / 2 +
              math.sin(sx * freq + phase) * currentAmp * envelope;
          if (first) {
            path.moveTo(sx, sy);
            first = false;
          }
          path.lineTo(sx, sy);
        }

        final opacity = (0.75 - w * 0.2).clamp(0.0, 1.0);
        final List<Color> colors = isCancel
            ? [
                const Color(0xFFFF453A).withValues(alpha: opacity),
                const Color(0xFFFF9F0A).withValues(alpha: opacity * 0.7),
                const Color(0xFFFF3B30).withValues(alpha: opacity),
              ]
            : [
                const Color(0xFF64D2FF).withValues(alpha: opacity),
                const Color(0xFF8B5CF6).withValues(alpha: opacity),
                const Color(0xFFFF6B8A).withValues(alpha: opacity),
              ];

        paint.shader = LinearGradient(
          colors: colors,
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _VoiceBarPainter old) =>
      old.elapsedMs != elapsedMs ||
      old.isCancel != isCancel ||
      old.isProcessing != isProcessing ||
      old.amp != amp;
}

// ─────────────────────────────────────────────────────────────────────────────
// RecordScreen — merged all journals + date view with sub-tab navigation
// ─────────────────────────────────────────────────────────────────────────────

class _RecordScreen extends StatefulWidget {
  final int initialTab;
  final void Function(int) onTabChanged;
  final ValueNotifier<int> journalReloadNotifier;

  const _RecordScreen({
    required this.initialTab,
    required this.onTabChanged,
    required this.journalReloadNotifier,
  });

  @override
  State<_RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends State<_RecordScreen> {
  late int _selectedTab;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          // ── Sub-tab bar ────────────────────────────────────────────────────
          _RecordTabBar(
            selectedTab: _selectedTab,
            journalLabel: l10n.journalTab,
            activityLabel: l10n.activityTab,
            onTabSelected: (tab) {
              setState(() => _selectedTab = tab);
              widget.onTabChanged(tab);
            },
          ),
          // ── Tab content ─────────────────────────────────────────────────────
          Expanded(
            child: _selectedTab == 0
                ? _JournalTabContent(
                    reloadNotifier: widget.journalReloadNotifier,
                  )
                : _JournalDateTabContent(
                    reloadNotifier: widget.journalReloadNotifier,
                  ),
          ),
        ],
      ),
    );
  }
}

class _RecordTabBar extends StatelessWidget {
  final int selectedTab;
  final String journalLabel;
  final String activityLabel;
  final void Function(int) onTabSelected;

  const _RecordTabBar({
    required this.selectedTab,
    required this.journalLabel,
    required this.activityLabel,
    required this.onTabSelected,
  });

  @override
  Widget build(BuildContext context) {
    final isJournal = selectedTab == 0;
    return Container(
      margin: EdgeInsets.fromLTRB(
        20,
        MediaQuery.of(context).padding.top + 8,
        20,
        6,
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () => onTabSelected(1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: !isJournal
                      ? AppColors.accent.withValues(alpha: 0.12)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: !isJournal
                        ? AppColors.accent.withValues(alpha: 0.4)
                        : Colors.transparent,
                    width: 1.2,
                  ),
                ),
                child: Center(
                  child: Text(
                    activityLabel,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: !isJournal
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: !isJournal ? AppColors.accent : AppColors.muted,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: GestureDetector(
              onTap: () => onTabSelected(0),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: isJournal
                      ? AppColors.accent.withValues(alpha: 0.12)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isJournal
                        ? AppColors.accent.withValues(alpha: 0.4)
                        : Colors.transparent,
                    width: 1.2,
                  ),
                ),
                child: Center(
                  child: Text(
                    journalLabel,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: isJournal ? FontWeight.w700 : FontWeight.w500,
                      color: isJournal ? AppColors.accent : AppColors.muted,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Journal tab content ───────────────────────────────────────────────────────

class _JournalTabContent extends StatefulWidget {
  final ValueNotifier<int>? reloadNotifier;

  const _JournalTabContent({this.reloadNotifier});

  @override
  State<_JournalTabContent> createState() => _JournalTabContentState();
}

class _JournalTabContentState extends State<_JournalTabContent>
    with WidgetsBindingObserver {
  final _db = DatabaseService.instance;
  List<JournalModel> _journals = [];
  bool _loading = true;
  bool _isLoading = false; // Guard against concurrent calls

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
    if (_isLoading) return;
    _isLoading = true;
    try {
      // 1. Load local data first (instant, offline-safe)
      final local = await _db.getJournals();
      if (!mounted) return;

      // Show local data immediately
      final mergedFromLocal = _buildMergedList(local, []);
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
    return _journals;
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

  void _openEditJournal(JournalModel j) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.22),
      builder: (_) => _ShellEditJournalSheet(
        journal: j,
        onSave: (updated) async {
          await _db.updateJournal(updated);
          CloudService.instance.updateJournal(updated.id, updated.toMap());
          setState(() {
            final idx = _journals.indexWhere((x) => x.id == updated.id);
            if (idx >= 0) _journals[idx] = updated;
          });
        },
      ),
    );
  }

  void _openJournalDetail(JournalModel j) {
    _showJournalDetailSheet(context, j);
  }

  String _dayLabel(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dayDate = DateTime(d.year, d.month, d.day);
    if (dayDate == today) return context.l10n.today;
    if (dayDate == today.subtract(const Duration(days: 1))) {
      return context.l10n.yesterday;
    }
    return '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    return CustomScrollView(
      slivers: [
        const SliverToBoxAdapter(child: SizedBox(height: 6)),
        // All journal list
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
                final days = _groupedByDay.keys.toList();
                final day = days[i];
                final dayJournals = _groupedByDay[day]!;
                return _JournalDaySection(
                  day: day,
                  journals: dayJournals,
                  dayLabel: _dayLabel(day),
                  onDelete: _deleteJournal,
                  onEdit: _openEditJournal,
                  onOpen: _openJournalDetail,
                );
              }, childCount: _groupedByDay.length),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 20)),
      ],
    );
  }
}

class _JournalDaySection extends StatelessWidget {
  final DateTime day;
  final List<JournalModel> journals;
  final String dayLabel;
  final void Function(JournalModel) onDelete;
  final void Function(JournalModel) onEdit;
  final void Function(JournalModel) onOpen;

  const _JournalDaySection({
    required this.day,
    required this.journals,
    required this.dayLabel,
    required this.onDelete,
    required this.onEdit,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 8),
          child: Text(
            dayLabel,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.muted,
            ),
          ),
        ),
        ...journals.map(
          (j) => _JournalCardCompact(
            journal: j,
            onDelete: () => onDelete(j),
            onEdit: () => onEdit(j),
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
  final VoidCallback onEdit;
  final VoidCallback onOpen;

  const _JournalCardCompact({
    required this.journal,
    required this.onDelete,
    required this.onEdit,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: Key(journal.id),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) async => true,
      onDismissed: (_) => onDelete(),
      background: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: AppColors.accentRed,
          borderRadius: BorderRadius.circular(16),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 22),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.delete_outline, color: Colors.white, size: 22),
            SizedBox(height: 2),
            Text('Delete', style: TextStyle(color: Colors.white, fontSize: 10)),
          ],
        ),
      ),
      child: GestureDetector(
        onTap: onOpen,
        child: Container(
          margin: EdgeInsets.zero,
          child: GlassContainer(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            borderRadius: 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        journal.content,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.5,
                          color: AppColors.fg,
                        ),
                        maxLines: 5,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    PopupMenuButton<String>(
                      icon: Icon(
                        Icons.more_vert,
                        size: 20,
                        color: AppColors.muted,
                      ),
                      padding: EdgeInsets.zero,
                      onSelected: (val) {
                        if (val == 'edit') onEdit();
                        if (val == 'delete') onDelete();
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'edit',
                          height: 40,
                          child: Row(
                            children: [
                              Icon(
                                Icons.edit_outlined,
                                size: 18,
                                color: AppColors.accentBlue,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Edit',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: AppColors.fg,
                                ),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          height: 40,
                          child: Row(
                            children: [
                              Icon(
                                Icons.delete_outline,
                                size: 18,
                                color: AppColors.accentRed,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Delete',
                                style: TextStyle(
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
                if (journal.mood != null || journal.attachments.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _JournalAttachmentSummary(journal: journal),
                ],
                const SizedBox(height: 8),
                Text(
                  '${journal.createdAt.hour.toString().padLeft(2, '0')}:${journal.createdAt.minute.toString().padLeft(2, '0')}',
                  style: TextStyle(fontSize: 11, color: AppColors.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _JournalAttachmentSummary extends StatelessWidget {
  final JournalModel journal;

  const _JournalAttachmentSummary({required this.journal});

  @override
  Widget build(BuildContext context) {
    final imageCount = journal.attachments.where((a) => a.isImage).length;
    final audioCount = journal.attachments.where((a) => a.isAudio).length;

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        if (journal.mood != null)
          _JournalSummaryPill(icon: Icons.mood_rounded, label: journal.mood!),
        if (imageCount > 0)
          _JournalSummaryPill(
            icon: Icons.image_outlined,
            label: '$imageCount 张照片',
          ),
        if (audioCount > 0)
          _JournalSummaryPill(
            icon: Icons.graphic_eq_rounded,
            label: '$audioCount 段录音',
          ),
      ],
    );
  }
}

class _JournalSummaryPill extends StatelessWidget {
  final IconData icon;
  final String label;

  const _JournalSummaryPill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppColors.accent),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.accent,
            ),
          ),
        ],
      ),
    );
  }
}

void _showJournalDetailSheet(BuildContext context, JournalModel journal) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.22),
    builder: (_) => _JournalDetailSheet(journal: journal),
  );
}

class _JournalDetailSheet extends StatefulWidget {
  final JournalModel journal;

  const _JournalDetailSheet({required this.journal});

  @override
  State<_JournalDetailSheet> createState() => _JournalDetailSheetState();
}

class _JournalDetailSheetState extends State<_JournalDetailSheet> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final tabs = const ['正文', '照片', '语音', '心情'];
    final journal = widget.journal;
    return DraggableScrollableSheet(
      initialChildSize: 0.68,
      minChildSize: 0.42,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, controller) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Row(
                children: [
                  const Text(
                    '记事详情',
                    style: TextStyle(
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
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        decoration: BoxDecoration(
                          color: selected
                              ? AppColors.accent.withValues(alpha: 0.12)
                              : AppColors.bg,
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
              child: ListView(
                controller: controller,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: [
                  if (_tab == 0) _JournalDetailText(journal: journal),
                  if (_tab == 1) _JournalDetailImages(journal: journal),
                  if (_tab == 2) _JournalDetailAudio(journal: journal),
                  if (_tab == 3) _JournalDetailMood(journal: journal),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _JournalDetailText extends StatelessWidget {
  final JournalModel journal;

  const _JournalDetailText({required this.journal});

  @override
  Widget build(BuildContext context) {
    return Text(
      journal.content,
      style: const TextStyle(fontSize: 15, height: 1.6, color: AppColors.fg),
    );
  }
}

class _JournalDetailImages extends StatelessWidget {
  final JournalModel journal;

  const _JournalDetailImages({required this.journal});

  @override
  Widget build(BuildContext context) {
    final images = journal.attachments.where((a) => a.isImage).toList();
    if (images.isEmpty) return const _JournalDetailEmpty(label: '还没有照片');
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: images
          .map(
            (image) => ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(
                File(image.path),
                width: 104,
                height: 104,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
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
          )
          .toList(),
    );
  }
}

class _JournalDetailAudio extends StatelessWidget {
  final JournalModel journal;

  const _JournalDetailAudio({required this.journal});

  @override
  Widget build(BuildContext context) {
    final audios = journal.attachments.where((a) => a.isAudio).toList();
    if (audios.isEmpty) return const _JournalDetailEmpty(label: '还没有录音');
    return Column(
      children: audios
          .map(
            (audio) => Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppColors.accent.withValues(alpha: 0.15),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.graphic_eq_rounded, color: AppColors.accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      audio.label.isEmpty ? '录音' : audio.label,
                      style: const TextStyle(
                        color: AppColors.fg,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    _journalAttachmentDuration(audio.durationMs),
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
          )
          .toList(),
    );
  }
}

class _JournalDetailMood extends StatelessWidget {
  final JournalModel journal;

  const _JournalDetailMood({required this.journal});

  @override
  Widget build(BuildContext context) {
    if (journal.mood == null) return const _JournalDetailEmpty(label: '还没有心情');
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.accent.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.mood_rounded, color: AppColors.accent),
            const SizedBox(width: 8),
            Text(
              journal.mood!,
              style: TextStyle(
                color: AppColors.accent,
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
          ],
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

  const _JournalDateTabContent({required this.reloadNotifier});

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

  Map<String, _DotStatus> get _dotStatusByDate {
    if (_dotStatusCache != null) return _dotStatusCache!;
    final map = <String, _DotStatus>{};
    for (final j in _journals) {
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
        _journals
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

  String _monthLabel(DateTime d, String locale) {
    if (locale.startsWith('zh')) {
      const months = [
        '一月',
        '二月',
        '三月',
        '四月',
        '五月',
        '六月',
        '七月',
        '八月',
        '九月',
        '十月',
        '十一月',
        '十二月',
      ];
      return '${d.year}年 ${months[d.month - 1]}';
    }
    const months = [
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
    return '${months[d.month - 1]} ${d.year}';
  }

  Future<void> _deleteJournal(JournalModel journal) async {
    await _db.deleteJournal(journal.id);
    CloudService.instance.deleteJournal(journal.id);
    _dotStatusCache = null;
    _selectedDateJournalsCache = null;
    setState(() => _journals.removeWhere((j) => j.id == journal.id));
  }

  void _openEditJournal(JournalModel j) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.22),
      builder: (_) => _ShellEditJournalSheet(
        journal: j,
        onSave: (updated) async {
          await _db.updateJournal(updated);
          CloudService.instance.updateJournal(updated.id, updated.toMap());
          _dotStatusCache = null;
          _selectedDateJournalsCache = null;
          setState(() {
            final idx = _journals.indexWhere((x) => x.id == updated.id);
            if (idx >= 0) _journals[idx] = updated;
          });
        },
      ),
    );
  }

  void _openJournalDetail(JournalModel j) {
    _showJournalDetailSheet(context, j);
  }

  String _countLabel(String locale, int count) {
    if (locale.startsWith('zh')) return '$count 条记事';
    if (locale.startsWith('ja')) return '$count 件';
    if (locale.startsWith('es')) return '$count notas';
    return count == 1 ? '1 note' : '$count notes';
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
                        _monthLabel(_displayMonth, l10n.localeName),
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
                  _countLabel(l10n.localeName, selectedJournals.length),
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
                      onEdit: () => _openEditJournal(journal),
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
    final locale = LocaleService.instance.localeCode;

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
                ? (locale.startsWith('zh') ? '今天暂无记事' : 'No notes today')
                : (locale.startsWith('zh')
                      ? '${TaskFormat.dateLabel(l10n, date, today)} 暂无记事'
                      : 'No notes for ${TaskFormat.dateLabel(l10n, date, today)}'),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: AppColors.fg,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            locale.startsWith('zh')
                ? '这天还没有留下记录'
                : 'No notes were recorded on this day',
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
    return Container(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 14,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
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
          const Text(
            'Edit Journal',
            style: TextStyle(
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
              hintText: 'Write your thoughts...',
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
                borderSide: BorderSide(color: AppColors.accent, width: 1.5),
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
              child: const Text(
                'Save Changes',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
