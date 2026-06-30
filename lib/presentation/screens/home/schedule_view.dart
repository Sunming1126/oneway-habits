import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/locale/l10n_extension.dart';
import '../../../core/locale/task_format.dart';
import '../../../data/models/task_model.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Schedule (Timetable) View
// X-axis = dates, Y-axis = time. Pinch or +/- to zoom.
// ─────────────────────────────────────────────────────────────────────────────

class ScheduleView extends StatefulWidget {
  final List<TaskModel> allTasks;
  final void Function(TaskModel) onTapTask;
  final DateTime initialDate;

  const ScheduleView({
    super.key,
    required this.allTasks,
    required this.onTapTask,
    required this.initialDate,
  });

  @override
  State<ScheduleView> createState() => _ScheduleViewState();
}

class _ScheduleViewState extends State<ScheduleView> {
  static const double _baseHourH = 60.0;
  static const double _baseDayW = 80.0;
  static const double kTimeW = 44.0;
  static const int kStartH = 0;
  static const int kEndH = 24;
  static const int kPast = 30;
  static const int kFuture = 60;
  static const int kTotal = kPast + 1 + kFuture; // 91
  static const double _zoomMin = 0.55;
  static const double _zoomMax = 1.75;
  static const String _prefZoom = 'schedule_view_zoom';
  static const String _prefCompact = 'schedule_view_compact';

  double _zoom = 1.0;
  double _pinchBaseZoom = 1.0;
  bool _compactMode = true;

  double get _hourH => _baseHourH * _zoom;
  double get _dayW => _baseDayW * _zoom;
  double get _headH => (48 * _zoom).clamp(44.0, 56.0);
  double get _totalH => (kEndH - kStartH) * _hourH;

  late final List<DateTime> _days;
  late final DateTime _today;

  final _vContent = ScrollController();
  final _hContent = ScrollController();
  final _vTime = ScrollController();
  final _hDate = ScrollController();

  bool _syncV = false;
  bool _syncH = false;

  @override
  void initState() {
    super.initState();
    _today = DateTime.now();
    final base = DateTime(
      _today.year,
      _today.month,
      _today.day,
    ).subtract(const Duration(days: kPast));
    _days = List.generate(kTotal, (i) => base.add(Duration(days: i)));

    _vContent.addListener(_onVScroll);
    _hContent.addListener(_onHScroll);
    _loadZoom();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToNow(animate: false);
    });
  }

  @override
  void didUpdateWidget(covariant ScheduleView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.allTasks != widget.allTasks) {
      _rebuildSlots();
    }
  }

  Future<void> _loadZoom() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getDouble(_prefZoom);
    if (saved != null && mounted) {
      setState(() => _zoom = saved.clamp(_zoomMin, _zoomMax));
    }
    // 紧凑模式：默认开，记忆上次选择
    final compactSaved = prefs.getBool(_prefCompact);
    if (compactSaved != null && mounted) {
      setState(() => _compactMode = compactSaved);
    }
    // 初次加载时重建映射
    _rebuildSlots();
  }

  Future<void> _saveZoom() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_prefZoom, _zoom);
  }

  @override
  void dispose() {
    _vContent.dispose();
    _hContent.dispose();
    _vTime.dispose();
    _hDate.dispose();
    super.dispose();
  }

  void _onVScroll() {
    if (_syncV) return;
    _syncV = true;
    if (_vTime.hasClients) _vTime.jumpTo(_vContent.offset);
    _syncV = false;
  }

  void _onHScroll() {
    if (_syncH) return;
    _syncH = true;
    if (_hDate.hasClients) _hDate.jumpTo(_hContent.offset);
    _syncH = false;
  }

  void _setZoom(double newZoom) {
    newZoom = newZoom.clamp(_zoomMin, _zoomMax);
    if ((newZoom - _zoom).abs() < 0.001) return;

    final oldZoom = _zoom;
    final ratio = newZoom / oldZoom;

    // 紧凑模式下 v-scroll 比例缩放不精确（有空闲折叠段），
    // 仅在全新模式下行比例调整，其余滚到今天。
    final targetV = _compactMode
        ? null
        : _vContent.hasClients
        ? (_vContent.offset * ratio).clamp(0.0, _maxVScroll())
        : null;
    final hOff = _hContent.hasClients
        ? (_hContent.offset * ratio).clamp(0.0, _maxHScroll())
        : 0.0;

    setState(() => _zoom = newZoom);
    _saveZoom();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_vContent.hasClients) {
        if (targetV != null) {
          _vContent.jumpTo(targetV);
          if (_vTime.hasClients) _vTime.jumpTo(targetV);
        }
      }
      if (_hContent.hasClients) {
        _hContent.jumpTo(hOff);
        if (_hDate.hasClients) _hDate.jumpTo(hOff);
      }
    });
  }

  double _maxVScroll() {
    if (!_vContent.hasClients) return 0;
    return _vContent.position.maxScrollExtent;
  }

  double _maxHScroll() {
    if (!_hContent.hasClients) return 0;
    return _hContent.position.maxScrollExtent;
  }

  // ── 紧凑模式映射 ──────────────────────────────────────────

  double _totalCompactH = 0;
  List<_HourSlot> _slots = [];

  DateTime _dayOnly(DateTime date) => DateTime(date.year, date.month, date.day);

  bool _isInScheduleRange(DateTime date) {
    final day = _dayOnly(date);
    return !day.isBefore(_days.first) && !day.isAfter(_days.last);
  }

  Iterable<TaskModel> get _scheduledTasks => widget.allTasks.where(
    (task) => task.dueDate != null && _isInScheduleRange(task.dueDate!),
  );

  /// 根据当前日程范围内的任务分布和紧凑/全天模式，生成 24 小时 → 折叠位置映射。
  void _rebuildSlots() {
    final activeHours = <int>{};
    for (final task in _scheduledTasks) {
      activeHours.add(task.dueDate!.hour);
    }

    final int startH, endH;
    if (_compactMode && activeHours.isNotEmpty) {
      final minH = activeHours.reduce(math.min);
      final maxH = activeHours.reduce(math.max);
      startH = (minH - 1).clamp(0, 23);
      endH = (maxH + 1).clamp(0, 23);
    } else if (_compactMode) {
      startH = 8;
      endH = 18; // 今天没任务，默认展示白天
    } else {
      // 全天模式：0-23 全展开
      startH = 0;
      endH = 23;
    }

    final slots = <_HourSlot>[];
    double y = 0;

    // 0..startH-1：隐藏
    for (int h = 0; h < startH; h++) {
      slots.add(_HourSlot(hour: h, top: 0, h: 0));
    }

    // startH..endH：范围内，有任务的完整高度，没任务的折叠成 8px 细线
    for (int h = startH; h <= endH; h++) {
      final foldedH = (_hourH * 0.16).clamp(8.0, 14.0);
      final hh = (_compactMode && !activeHours.contains(h)) ? foldedH : _hourH;
      slots.add(_HourSlot(hour: h, top: y, h: hh));
      y += hh;
    }

    // endH+1..23：全天模式继续列，紧凑模式隐藏
    for (int h = endH + 1; h < 24; h++) {
      if (_compactMode) {
        slots.add(_HourSlot(hour: h, top: y, h: 0));
      } else {
        slots.add(_HourSlot(hour: h, top: y, h: _hourH));
        y += _hourH;
      }
    }

    _slots = slots;
    _totalCompactH = _compactMode ? y : _totalH;
  }

  /// 把小时的绝对 y 转为紧凑布局中的 y，用于任务块定位。
  double _mapY(int hour, int minute) {
    if (!_compactMode) return (hour + minute / 60) * _hourH;
    final s = _slots[hour.clamp(0, 23)];
    return s.top + (s.h > 0 ? (minute / 60) * s.h : 0);
  }

  void _scrollToNow({bool animate = true}) {
    final screenW = MediaQuery.of(context).size.width - kTimeW;
    final hOff = (kPast * _dayW - (screenW - _dayW) / 2).clamp(
      0.0,
      _dayW * kTotal - screenW,
    );
    final totalH = _compactMode ? _totalCompactH : _totalH;
    final nowY = _compactMode
        ? _mapY(_today.hour, _today.minute)
        : (_today.hour + _today.minute / 60) * _hourH;
    final vOff = (nowY - _hourH)
        .clamp(0.0, (totalH - 300).clamp(0, double.infinity))
        .toDouble();

    if (animate) {
      _hContent.animateTo(
        hOff,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
      _vContent.animateTo(
        vOff,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
    } else {
      if (_hContent.hasClients) {
        _hContent.jumpTo(hOff);
        _hDate.jumpTo(hOff);
      }
      if (_vContent.hasClients) {
        _vContent.jumpTo(vOff);
        _vTime.jumpTo(vOff);
      }
    }
  }

  Future<void> _toggleCompact() async {
    setState(() {
      _compactMode = !_compactMode;
      _rebuildSlots();
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefCompact, _compactMode);
    // 切换到紧凑模式后滚到今天
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _compactMode) _scrollToNow(animate: true);
    });
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final weekdays = TaskFormat.weekdayShort(l10n);
    _rebuildSlots();
    final effectiveH = _compactMode ? _totalCompactH : _totalH;
    return Stack(
      children: [
        Column(
          children: [
            // ── Sticky date header row ──────────────────────────────────────
            SizedBox(
              height: _headH,
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => _scrollToNow(),
                    child: Container(
                      width: kTimeW,
                      height: _headH,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: AppColors.border.withValues(alpha: 0.5),
                          ),
                          right: BorderSide(
                            color: AppColors.border.withValues(alpha: 0.3),
                          ),
                        ),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          l10n.goToToday,
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: AppColors.accent,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      controller: _hDate,
                      physics: const NeverScrollableScrollPhysics(),
                      child: SizedBox(
                        width: _dayW * kTotal,
                        child: Row(
                          children: _days
                              .map((d) => _buildDateHeader(d, weekdays))
                              .toList(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── Grid (pinch to zoom) ────────────────────────────────────────
            Expanded(
              child: GestureDetector(
                onScaleStart: (_) => _pinchBaseZoom = _zoom,
                onScaleUpdate: (d) {
                  if (d.pointerCount >= 2) {
                    _setZoom(_pinchBaseZoom * d.scale);
                  }
                },
                child: Row(
                  children: [
                    SizedBox(
                      width: kTimeW,
                      child: SingleChildScrollView(
                        controller: _vTime,
                        physics: const NeverScrollableScrollPhysics(),
                        child: SizedBox(
                          height: effectiveH,
                          child: Column(
                            children: _slots
                                .where((s) => !s.hidden)
                                .map(
                                  (s) => SizedBox(
                                    height: s.h,
                                    child: Align(
                                      alignment: Alignment.topRight,
                                      child: Padding(
                                        padding: const EdgeInsets.only(
                                          right: 6,
                                          top: 3,
                                        ),
                                        child: Text(
                                          // 折叠细线不标时
                                          s.h < _hourH * 0.5
                                              ? ''
                                              : '${s.hour.toString().padLeft(2, '0')}:00',
                                          style: TextStyle(
                                            fontSize: (10 * _zoom).clamp(9, 12),
                                            color: AppColors.muted,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        controller: _hContent,
                        child: RepaintBoundary(
                          child: SizedBox(
                            width: _dayW * kTotal,
                            child: SingleChildScrollView(
                              controller: _vContent,
                              child: SizedBox(
                                height: effectiveH,
                                child: Stack(
                                  children: [
                                    ..._slots.expand(
                                      (s) => [
                                        if (!s.hidden)
                                          Positioned(
                                            top: s.top,
                                            left: 0,
                                            right: 0,
                                            child: Container(
                                              height: 0.5,
                                              color: AppColors.border
                                                  .withValues(alpha: 0.22),
                                            ),
                                          ),
                                        // 底部收尾线
                                        if (!s.hidden)
                                          Positioned(
                                            top: s.top + s.h,
                                            left: 0,
                                            right: 0,
                                            child: Container(
                                              height: 0.5,
                                              color: AppColors.border
                                                  .withValues(alpha: 0.18),
                                            ),
                                          ),
                                      ],
                                    ),
                                    ...List.generate(
                                      kTotal + 1,
                                      (i) => Positioned(
                                        top: 0,
                                        bottom: 0,
                                        left: i * _dayW,
                                        child: Container(
                                          width: 0.5,
                                          color: AppColors.border.withValues(
                                            alpha: 0.15,
                                          ),
                                        ),
                                      ),
                                    ),
                                    ...List.generate(kTotal, (i) {
                                      final d = _days[i];
                                      if (d.weekday != 6 && d.weekday != 7) {
                                        return const SizedBox.shrink();
                                      }
                                      return Positioned(
                                        top: 0,
                                        left: i * _dayW,
                                        width: _dayW,
                                        height: effectiveH,
                                        child: Container(
                                          color: Colors.black.withValues(
                                            alpha: 0.018,
                                          ),
                                        ),
                                      );
                                    }),
                                    Positioned(
                                      top: 0,
                                      left: kPast * _dayW,
                                      width: _dayW,
                                      height: effectiveH,
                                      child: Container(
                                        color: AppColors.accent.withValues(
                                          alpha: 0.04,
                                        ),
                                      ),
                                    ),
                                    if (_compactMode)
                                      const SizedBox.shrink()
                                    else
                                      Positioned(
                                        top: _mapY(_today.hour, _today.minute),
                                        left: kPast * _dayW,
                                        width: _dayW,
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 7,
                                              height: 7,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: AppColors.accent,
                                              ),
                                            ),
                                            Expanded(
                                              child: Container(
                                                height: 1.5,
                                                color: AppColors.accent,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ..._buildAllTaskBlocks(),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),

        // ── Zoom +/- controls (above bottom nav: 64 + safe area, stacked above Mic FAB) ──
        Positioned(
          right: 16,
          bottom: MediaQuery.of(context).padding.bottom + 156,
          child: _ZoomControls(
            zoom: _zoom,
            minZoom: _zoomMin,
            maxZoom: _zoomMax,
            onZoomIn: () => _setZoom(_zoom + 0.12),
            onZoomOut: () => _setZoom(_zoom - 0.12),
          ),
        ),
        // ── 紧凑/全天 切换按钮 ──
        Positioned(
          top: 0,
          right: 12,
          child: GestureDetector(
            onTap: _toggleCompact,
            child: Container(
              height: _headH,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                _compactMode
                    ? '${context.l10n.scheduleFullDayMode} ∧'
                    : '${context.l10n.scheduleCompactMode} ∨',
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: AppColors.accent,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDateHeader(DateTime date, List<String> weekdays) {
    final isToday = _isSameDay(date, _today);
    final isWeekend = date.weekday == 6 || date.weekday == 7;
    final circleSize = (28 * _zoom).clamp(24.0, 32.0);
    return Container(
      width: _dayW,
      height: _headH,
      decoration: BoxDecoration(
        color: isToday
            ? AppColors.accent.withValues(alpha: 0.08)
            : Colors.transparent,
        border: Border(
          bottom: BorderSide(
            color: AppColors.border.withValues(alpha: 0.5),
            width: 0.5,
          ),
          right: BorderSide(
            color: AppColors.border.withValues(alpha: 0.2),
            width: 0.5,
          ),
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            weekdays[date.weekday - 1],
            style: TextStyle(
              fontSize: (10 * _zoom).clamp(9, 11),
              fontWeight: FontWeight.w500,
              color: isToday
                  ? AppColors.accent
                  : isWeekend
                  ? AppColors.accentRed.withValues(alpha: 0.7)
                  : AppColors.muted,
            ),
          ),
          SizedBox(height: 2 * _zoom.clamp(0.8, 1.2)),
          Container(
            width: circleSize,
            height: circleSize,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isToday ? AppColors.accent : Colors.transparent,
            ),
            alignment: Alignment.center,
            child: Text(
              '${date.day}',
              style: TextStyle(
                fontSize: (14 * _zoom).clamp(12, 16),
                fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                color: isToday
                    ? Colors.white
                    : isWeekend
                    ? AppColors.accentRed.withValues(alpha: 0.8)
                    : AppColors.fg,
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildAllTaskBlocks() {
    final tasks = _scheduledTasks.toList();
    final Map<int, List<TaskModel>> byDay = {};
    for (final t in tasks) {
      final idx = _days.indexWhere((d) => _isSameDay(d, t.dueDate!));
      if (idx >= 0) byDay.putIfAbsent(idx, () => []).add(t);
    }

    final blockH = (_hourH * 0.85).clamp(30.0, double.infinity);
    final widgets = <Widget>[];

    for (final entry in byDay.entries) {
      final dayIdx = entry.key;
      final dayTasks = entry.value
        ..sort((a, b) => a.dueDate!.compareTo(b.dueDate!));

      final columnEnds = <double>[];

      for (final task in dayTasks) {
        final topY = _mapY(task.dueDate!.hour, task.dueDate!.minute);
        final botY = topY + blockH;

        int col = -1;
        for (int c = 0; c < columnEnds.length; c++) {
          if (topY >= columnEnds[c] - 2) {
            col = c;
            columnEnds[c] = botY;
            break;
          }
        }
        if (col < 0) {
          col = columnEnds.length;
          columnEnds.add(botY);
        }
        widgets.add(_buildOneTaskBlock(task, dayIdx, col, 0, blockH));
      }

      final totalCols = columnEnds.length;
      if (totalCols > 1) {
        final removeCount = dayTasks.length;
        widgets.removeRange(widgets.length - removeCount, widgets.length);

        final columnEnds2 = <double>[];
        for (final task in dayTasks) {
          final topY = _mapY(task.dueDate!.hour, task.dueDate!.minute);
          final botY = topY + blockH;
          int col = -1;
          for (int c = 0; c < columnEnds2.length; c++) {
            if (topY >= columnEnds2[c] - 2) {
              col = c;
              columnEnds2[c] = botY;
              break;
            }
          }
          if (col < 0) {
            col = columnEnds2.length;
            columnEnds2.add(botY);
          }
          widgets.add(_buildOneTaskBlock(task, dayIdx, col, totalCols, blockH));
        }
      }
    }
    return widgets;
  }

  Widget _buildOneTaskBlock(
    TaskModel task,
    int dayIdx,
    int col,
    int totalCols,
    double blockH,
  ) {
    const pad = 2.0;
    final cols = totalCols < 1 ? 1 : totalCols;
    final slotW = (_dayW - pad * 2) / cols;
    final x = dayIdx * _dayW + pad + col * slotW;
    final w = slotW - (cols > 1 ? 1.5 : 0);
    final y = _mapY(task.dueDate!.hour, task.dueDate!.minute) + 1;
    final bgColor = task.isDone ? AppColors.muted : task.groupColor;
    final fontSize = (cols > 1 ? 9.0 : 10.0) * _zoom.clamp(0.85, 1.15);

    return Positioned(
      left: x,
      top: y,
      width: w,
      height: blockH.clamp(20.0, double.infinity),
      child: GestureDetector(
        onTap: () => widget.onTapTask(task),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          decoration: BoxDecoration(
            color: bgColor.withValues(alpha: task.isDone ? 0.35 : 0.82),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: bgColor.withValues(alpha: 0.55),
              width: 0.5,
            ),
          ),
          child: Text(
            task.title,
            maxLines: cols > 1 ? 1 : 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: fontSize.clamp(8, 12),
              height: 1.2,
              color: task.isDone ? AppColors.muted : Colors.white,
              fontWeight: FontWeight.w600,
              decoration: task.isDone ? TextDecoration.lineThrough : null,
            ),
          ),
        ),
      ),
    );
  }
}

class _ZoomControls extends StatelessWidget {
  final double zoom;
  final double minZoom;
  final double maxZoom;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;

  const _ZoomControls({
    required this.zoom,
    required this.minZoom,
    required this.maxZoom,
    required this.onZoomIn,
    required this.onZoomOut,
  });

  @override
  Widget build(BuildContext context) {
    final canZoomIn = zoom < maxZoom - 0.01;
    final canZoomOut = zoom > minZoom + 0.01;
    return Material(
      color: Colors.transparent,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              blurRadius: 12,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ZoomBtn(
              icon: Icons.add_rounded,
              enabled: canZoomIn,
              onTap: onZoomIn,
            ),
            Container(
              height: 1,
              width: 28,
              color: AppColors.border.withValues(alpha: 0.4),
            ),
            _ZoomBtn(
              icon: Icons.remove_rounded,
              enabled: canZoomOut,
              onTap: onZoomOut,
            ),
          ],
        ),
      ),
    );
  }
}

class _ZoomBtn extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  const _ZoomBtn({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 40,
        height: 36,
        child: Icon(
          icon,
          size: 22,
          color: enabled
              ? AppColors.fg
              : AppColors.muted.withValues(alpha: 0.35),
        ),
      ),
    );
  }
}

/// 紧凑模式时每个小时在折叠布局中的位置信息。
class _HourSlot {
  final int hour;
  final double top;
  final double h;

  const _HourSlot({required this.hour, required this.top, required this.h});
  bool get hidden => h <= 0;
}
