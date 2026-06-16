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

  double _zoom = 1.0;
  double _pinchBaseZoom = 1.0;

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
    final base = DateTime(_today.year, _today.month, _today.day)
        .subtract(const Duration(days: kPast));
    _days = List.generate(kTotal, (i) => base.add(Duration(days: i)));

    _vContent.addListener(_onVScroll);
    _hContent.addListener(_onHScroll);
    _loadZoom();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToNow(animate: false);
    });
  }

  Future<void> _loadZoom() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getDouble(_prefZoom);
    if (saved != null && mounted) {
      setState(() => _zoom = saved.clamp(_zoomMin, _zoomMax));
    }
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
    final vOff = _vContent.hasClients
        ? (_vContent.offset * ratio).clamp(0.0, _maxVScroll())
        : 0.0;
    final hOff = _hContent.hasClients
        ? (_hContent.offset * ratio).clamp(0.0, _maxHScroll())
        : 0.0;

    setState(() => _zoom = newZoom);
    _saveZoom();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_vContent.hasClients) {
        _vContent.jumpTo(vOff);
        if (_vTime.hasClients) _vTime.jumpTo(vOff);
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

  void _scrollToNow({bool animate = true}) {
    final screenW = MediaQuery.of(context).size.width - kTimeW;
    final hOff = (kPast * _dayW - (screenW - _dayW) / 2)
        .clamp(0.0, _dayW * kTotal - screenW);
    final vOff = ((_today.hour - 1) * _hourH).clamp(0.0, _totalH - 300);

    if (animate) {
      _hContent.animateTo(hOff,
          duration: const Duration(milliseconds: 400), curve: Curves.easeInOut);
      _vContent.animateTo(vOff,
          duration: const Duration(milliseconds: 400), curve: Curves.easeInOut);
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

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final weekdays = TaskFormat.weekdayShort(l10n);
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
                              color: AppColors.border.withValues(alpha: 0.5)),
                          right: BorderSide(
                              color: AppColors.border.withValues(alpha: 0.3)),
                        ),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          l10n.goToToday,
                          style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: AppColors.accent),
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
                                .toList()),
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
                          height: _totalH,
                          child: Column(
                            children: List.generate(kEndH - kStartH, (i) {
                              final h = kStartH + i;
                              return SizedBox(
                                height: _hourH,
                                child: Align(
                                  alignment: Alignment.topRight,
                                  child: Padding(
                                    padding:
                                        const EdgeInsets.only(right: 6, top: 3),
                                    child: Text(
                                      h == 0
                                          ? ''
                                          : '${h.toString().padLeft(2, '0')}:00',
                                      style: TextStyle(
                                          fontSize: (10 * _zoom).clamp(9, 12),
                                          color: AppColors.muted),
                                    ),
                                  ),
                                ),
                              );
                            }),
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
                                height: _totalH,
                                child: Stack(children: [
                                  ...List.generate(kEndH - kStartH + 1, (i) =>
                                      Positioned(
                                        top: i * _hourH,
                                        left: 0,
                                        right: 0,
                                        child: Container(
                                            height: 0.5,
                                            color: AppColors.border
                                                .withValues(alpha: 0.22)),
                                      )),
                                  ...List.generate(kTotal + 1, (i) => Positioned(
                                        top: 0,
                                        bottom: 0,
                                        left: i * _dayW,
                                        child: Container(
                                            width: 0.5,
                                            color: AppColors.border
                                                .withValues(alpha: 0.15)),
                                      )),
                                  ...List.generate(kTotal, (i) {
                                    final d = _days[i];
                                    if (d.weekday != 6 && d.weekday != 7) {
                                      return const SizedBox.shrink();
                                    }
                                    return Positioned(
                                      top: 0,
                                      left: i * _dayW,
                                      width: _dayW,
                                      height: _totalH,
                                      child: Container(
                                          color: Colors.black
                                              .withValues(alpha: 0.018)),
                                    );
                                  }),
                                  Positioned(
                                    top: 0,
                                    left: kPast * _dayW,
                                    width: _dayW,
                                    height: _totalH,
                                    child: Container(
                                        color: AppColors.accent
                                            .withValues(alpha: 0.04)),
                                  ),
                                  Positioned(
                                    top: (_today.hour + _today.minute / 60) *
                                        _hourH,
                                    left: kPast * _dayW,
                                    width: _dayW,
                                    child: Row(children: [
                                      Container(
                                        width: 7,
                                        height: 7,
                                        decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: AppColors.accent),
                                      ),
                                      Expanded(
                                          child: Container(
                                              height: 1.5,
                                              color: AppColors.accent)),
                                    ]),
                                  ),
                                  ..._buildAllTaskBlocks(),
                                ]),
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
              color: AppColors.border.withValues(alpha: 0.5), width: 0.5),
          right: BorderSide(
              color: AppColors.border.withValues(alpha: 0.2), width: 0.5),
        ),
      ),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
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
      ]),
    );
  }

  List<Widget> _buildAllTaskBlocks() {
    final tasks = widget.allTasks.where((t) => t.dueDate != null).toList();
    final Map<int, List<TaskModel>> byDay = {};
    for (final t in tasks) {
      final idx = _days.indexWhere((d) => _isSameDay(d, t.dueDate!));
      if (idx >= 0) byDay.putIfAbsent(idx, () => []).add(t);
    }

    final blockH = _hourH * 0.85;
    final widgets = <Widget>[];

    for (final entry in byDay.entries) {
      final dayIdx = entry.key;
      final dayTasks = entry.value
        ..sort((a, b) => a.dueDate!.compareTo(b.dueDate!));

      final columnEnds = <double>[];

      for (final task in dayTasks) {
        final topY =
            (task.dueDate!.hour + task.dueDate!.minute / 60) * _hourH;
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
          final topY =
              (task.dueDate!.hour + task.dueDate!.minute / 60) * _hourH;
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
          widgets.add(
              _buildOneTaskBlock(task, dayIdx, col, totalCols, blockH));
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
    final y =
        (task.dueDate!.hour + task.dueDate!.minute / 60) * _hourH + 1;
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
                color: bgColor.withValues(alpha: 0.55), width: 0.5),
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
          color: enabled ? AppColors.fg : AppColors.muted.withValues(alpha: 0.35),
        ),
      ),
    );
  }
}
