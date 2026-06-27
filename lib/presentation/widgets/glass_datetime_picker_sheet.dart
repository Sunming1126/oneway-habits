import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/locale/l10n_extension.dart';

enum GlassDateTimePickerMode { dateTime, dateOnly, timeOnly }

class GlassDateTimePickerSheet extends StatefulWidget {
  final GlassDateTimePickerMode mode;
  final DateTime initialDateTime;
  final DateTime firstDate;
  final DateTime lastDate;
  final bool allowAllDay;
  final bool initialAllDay;
  final int minuteStep;
  final String? title;

  const GlassDateTimePickerSheet({
    super.key,
    required this.mode,
    required this.initialDateTime,
    required this.firstDate,
    required this.lastDate,
    this.allowAllDay = false,
    this.initialAllDay = false,
    this.minuteStep = 5,
    this.title,
  });

  static Future<DateTime?> pickDateTime(
    BuildContext context, {
    DateTime? initialDateTime,
    DateTime? firstDate,
    DateTime? lastDate,
    bool allowAllDay = true,
    bool initialAllDay = false,
    String? title,
  }) {
    final now = DateTime.now();
    return _show(
      context,
      mode: GlassDateTimePickerMode.dateTime,
      initialDateTime: initialDateTime ?? now,
      firstDate: firstDate ?? DateTime(now.year - 5),
      lastDate: lastDate ?? DateTime(now.year + 5),
      allowAllDay: allowAllDay,
      initialAllDay: initialAllDay,
      title: title,
    );
  }

  static Future<DateTime?> pickDate(
    BuildContext context, {
    DateTime? initialDate,
    DateTime? firstDate,
    DateTime? lastDate,
    String? title,
  }) {
    final now = DateTime.now();
    return _show(
      context,
      mode: GlassDateTimePickerMode.dateOnly,
      initialDateTime: initialDate ?? now,
      firstDate: firstDate ?? DateTime(now.year - 5),
      lastDate: lastDate ?? DateTime(now.year + 5),
      title: title,
    );
  }

  static Future<TimeOfDay?> pickTime(
    BuildContext context, {
    TimeOfDay? initialTime,
    int minuteStep = 5,
    String? title,
  }) async {
    final now = DateTime.now();
    final time = initialTime ?? TimeOfDay.fromDateTime(now);
    final picked = await _show(
      context,
      mode: GlassDateTimePickerMode.timeOnly,
      initialDateTime: DateTime(
        now.year,
        now.month,
        now.day,
        time.hour,
        time.minute,
      ),
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 5),
      minuteStep: minuteStep,
      title: title,
    );
    if (picked == null) return null;
    return TimeOfDay(hour: picked.hour, minute: picked.minute);
  }

  static Future<DateTime?> _show(
    BuildContext context, {
    required GlassDateTimePickerMode mode,
    required DateTime initialDateTime,
    required DateTime firstDate,
    required DateTime lastDate,
    bool allowAllDay = false,
    bool initialAllDay = false,
    int minuteStep = 5,
    String? title,
  }) {
    return showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.18),
      builder: (_) => GlassDateTimePickerSheet(
        mode: mode,
        initialDateTime: initialDateTime,
        firstDate: _dayOnly(firstDate),
        lastDate: _dayOnly(lastDate),
        allowAllDay: allowAllDay,
        initialAllDay: initialAllDay,
        minuteStep: minuteStep,
        title: title,
      ),
    );
  }

  @override
  State<GlassDateTimePickerSheet> createState() =>
      _GlassDateTimePickerSheetState();
}

class _GlassDateTimePickerSheetState extends State<GlassDateTimePickerSheet> {
  static const double _calendarPaneHeight = 396;
  static const double _monthPaneHeight = 368;
  static const double _wheelPaneHeight = 248;
  static const double _wheelItemExtent = 50;

  late DateTime _selectedDate;
  late DateTime _visibleMonth;
  late int _hour;
  late int _minuteIndex;
  late int _yearWheelIndex;
  late int _monthWheelIndex;
  late bool _allDay;
  late _PickerPane _pane;
  late FixedExtentScrollController _hourCtrl;
  late FixedExtentScrollController _minuteCtrl;
  late FixedExtentScrollController _yearCtrl;
  late FixedExtentScrollController _monthCtrl;

  int get _minuteStep => widget.minuteStep.clamp(1, 30);
  int get _minuteCount => (60 / _minuteStep).ceil();
  int get _minute => (_minuteIndex * _minuteStep).clamp(0, 59);
  int get _firstYear => widget.firstDate.year;
  int get _yearCount => widget.lastDate.year - widget.firstDate.year + 1;
  bool get _showTime =>
      widget.mode != GlassDateTimePickerMode.dateOnly && !_allDay;
  bool get _showAllDay =>
      widget.mode == GlassDateTimePickerMode.dateTime && widget.allowAllDay;

  @override
  void initState() {
    super.initState();
    final initial = _clampDate(
      widget.initialDateTime,
      widget.firstDate,
      widget.lastDate,
    );
    _selectedDate = _dayOnly(initial);
    _visibleMonth = DateTime(initial.year, initial.month);
    _hour = initial.hour;
    _minuteIndex = math.min(
      (initial.minute / _minuteStep).round(),
      _minuteCount - 1,
    );
    _allDay = widget.initialAllDay;
    _pane = widget.mode == GlassDateTimePickerMode.timeOnly
        ? _PickerPane.time
        : _PickerPane.date;
    _setMonthWheelIndexes(_visibleMonth);
    _hourCtrl = FixedExtentScrollController(initialItem: _hour);
    _minuteCtrl = FixedExtentScrollController(initialItem: _minuteIndex);
    _yearCtrl = FixedExtentScrollController(initialItem: _yearWheelIndex);
    _monthCtrl = FixedExtentScrollController(initialItem: _monthWheelIndex);
  }

  @override
  void dispose() {
    _hourCtrl.dispose();
    _minuteCtrl.dispose();
    _yearCtrl.dispose();
    _monthCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final picked = widget.mode == GlassDateTimePickerMode.timeOnly
        ? DateTime(
            widget.initialDateTime.year,
            widget.initialDateTime.month,
            widget.initialDateTime.day,
            _hour,
            _minute,
          )
        : DateTime(
            _selectedDate.year,
            _selectedDate.month,
            _selectedDate.day,
            _allDay ? 0 : _hour,
            _allDay ? 0 : _minute,
          );
    Navigator.of(context).pop(picked);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.80;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, 0, 12, math.max(bottom, 12)),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(34),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
              child: Container(
                constraints: BoxConstraints(maxHeight: maxHeight),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.78),
                  borderRadius: BorderRadius.circular(34),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.62),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.10),
                      blurRadius: 40,
                      offset: const Offset(0, 18),
                    ),
                  ],
                ),
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildActions(),
                        if (_showAllDay) ...[
                          const SizedBox(height: 10),
                          _buildAllDayRow(),
                          _divider(),
                        ] else
                          const SizedBox(height: 8),
                        _buildSelectorRow(),
                        _divider(),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          child: switch (_pane) {
                            _PickerPane.date => _buildCalendar(),
                            _PickerPane.month => _buildMonthWheel(),
                            _PickerPane.time => _buildTimeWheel(),
                          },
                        ),
                        _divider(),
                        _buildSummaryRow(),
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

  Widget _buildActions() {
    final title = widget.title ?? _defaultTitle();
    return Row(
      children: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(_cancelText(), style: TextStyle(color: AppColors.muted)),
        ),
        Expanded(
          child: Center(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.fg,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
        TextButton(
          onPressed: _submit,
          child: Text(
            _doneText(),
            style: const TextStyle(
              color: AppColors.accentRed,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAllDayRow() {
    return Row(
      children: [
        Text(
          _allDayText(),
          style: const TextStyle(
            color: Colors.black,
            fontSize: 23,
            fontWeight: FontWeight.w500,
          ),
        ),
        const Spacer(),
        CupertinoSwitch(
          value: _allDay,
          activeTrackColor: AppColors.accentRed,
          onChanged: (value) {
            setState(() {
              _allDay = value;
              if (value) _pane = _PickerPane.date;
            });
          },
        ),
      ],
    );
  }

  Widget _buildSelectorRow() {
    if (widget.mode == GlassDateTimePickerMode.timeOnly) {
      return _buildLabeledPillRow(_timeText(), null, _timeLabel(), true);
    }
    final timeLabel = _showTime ? _timeLabel() : null;
    return _buildLabeledPillRow(
      _startText(),
      _dateLabel(_selectedDate),
      timeLabel,
      false,
    );
  }

  Widget _buildLabeledPillRow(
    String label,
    String? dateLabel,
    String? timeLabel,
    bool timeOnly,
  ) {
    return Row(
      children: [
        SizedBox(
          width: 74,
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.black,
              fontSize: 23,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        if (dateLabel != null)
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: _pill(
                dateLabel,
                active: _pane == _PickerPane.date || _pane == _PickerPane.month,
                onTap: () => setState(() => _pane = _PickerPane.date),
              ),
            ),
          )
        else
          const Spacer(),
        if (timeLabel != null) ...[
          const SizedBox(width: 8),
          _pill(
            timeLabel,
            active: _pane == _PickerPane.time || timeOnly,
            onTap: () => setState(() => _pane = _PickerPane.time),
          ),
        ],
      ],
    );
  }

  Widget _pill(
    String text, {
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 9),
        constraints: const BoxConstraints(minHeight: 42),
        decoration: BoxDecoration(
          color: const Color(0xFFE9E9EB).withValues(alpha: 0.86),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: active ? AppColors.accentRed : Colors.black,
            fontSize: 19,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildCalendar() {
    final days = _calendarCells(_visibleMonth);
    return SizedBox(
      key: const ValueKey('calendar'),
      height: _calendarPaneHeight,
      child: Column(
        children: [
          const SizedBox(height: 12),
          _buildMonthHeader(expanded: false),
          const SizedBox(height: 16),
          Row(
            children: _weekdayLabels()
                .map(
                  (day) => Expanded(
                    child: Center(
                      child: Text(
                        day,
                        style: TextStyle(
                          color: Colors.black.withValues(alpha: 0.46),
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: GridView.builder(
              padding: EdgeInsets.zero,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                mainAxisSpacing: 8,
                crossAxisSpacing: 4,
              ),
              itemCount: days.length,
              itemBuilder: (context, index) {
                final day = days[index];
                if (day == null) return const SizedBox.shrink();
                return _dayCell(day);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMonthHeader({required bool expanded}) {
    return Row(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _toggleMonthPane(expanded),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _monthLabel(_visibleMonth),
                style: TextStyle(
                  color: expanded ? AppColors.accentRed : Colors.black,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                expanded
                    ? Icons.keyboard_arrow_down_rounded
                    : Icons.chevron_right_rounded,
                color: AppColors.accentRed,
                size: 30,
              ),
            ],
          ),
        ),
        const Spacer(),
        if (!expanded) ...[
          _monthButton(Icons.chevron_left_rounded, _previousMonth),
          const SizedBox(width: 18),
          _monthButton(Icons.chevron_right_rounded, _nextMonth),
        ],
      ],
    );
  }

  Widget _monthButton(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Icon(icon, color: AppColors.accentRed, size: 38),
    );
  }

  Widget _buildMonthWheel() {
    return SizedBox(
      key: const ValueKey('month'),
      height: _monthPaneHeight,
      child: Column(
        children: [
          const SizedBox(height: 12),
          _buildMonthHeader(expanded: true),
          const Spacer(),
          SizedBox(
            height: _wheelPaneHeight,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  height: 54,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE9E9EB).withValues(alpha: 0.80),
                    borderRadius: BorderRadius.circular(28),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 150,
                      child: _wheel(
                        controller: _yearCtrl,
                        count: _yearCount,
                        selectedIndex: _yearWheelIndex,
                        labelBuilder: (i) => _yearWheelLabel(_firstYear + i),
                        onChanged: (i) => _setVisibleMonth(
                          _firstYear + i,
                          _monthWheelIndex + 1,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    SizedBox(
                      width: 104,
                      child: _wheel(
                        controller: _monthCtrl,
                        count: 12,
                        selectedIndex: _monthWheelIndex,
                        labelBuilder: (i) => _monthWheelLabel(i + 1),
                        onChanged: (i) => _setVisibleMonth(
                          _firstYear + _yearWheelIndex,
                          i + 1,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Spacer(),
        ],
      ),
    );
  }

  Widget _dayCell(DateTime day) {
    final enabled =
        !day.isBefore(widget.firstDate) && !day.isAfter(widget.lastDate);
    final selected = _sameDay(day, _selectedDate);
    return GestureDetector(
      onTap: enabled
          ? () => setState(() {
              _selectedDate = day;
              _visibleMonth = DateTime(day.year, day.month);
              _setMonthWheelIndexes(_visibleMonth);
            })
          : null,
      child: Center(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: 46,
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.accentRed : Colors.transparent,
            shape: BoxShape.circle,
          ),
          child: Text(
            '${day.day}',
            style: TextStyle(
              color: !enabled
                  ? Colors.black.withValues(alpha: 0.16)
                  : selected
                  ? Colors.white
                  : Colors.black,
              fontSize: 25,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTimeWheel() {
    return SizedBox(
      key: const ValueKey('time'),
      height: _wheelPaneHeight,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            height: 54,
            decoration: BoxDecoration(
              color: const Color(0xFFE9E9EB).withValues(alpha: 0.80),
              borderRadius: BorderRadius.circular(28),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 116,
                child: _wheel(
                  controller: _hourCtrl,
                  count: 24,
                  selectedIndex: _hour,
                  labelBuilder: (i) => i.toString().padLeft(2, '0'),
                  onChanged: (i) => setState(() => _hour = i),
                ),
              ),
              const SizedBox(width: 22),
              SizedBox(
                width: 116,
                child: _wheel(
                  controller: _minuteCtrl,
                  count: _minuteCount,
                  selectedIndex: _minuteIndex,
                  labelBuilder: (i) =>
                      (i * _minuteStep).clamp(0, 59).toString().padLeft(2, '0'),
                  onChanged: (i) => setState(() => _minuteIndex = i),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _wheel({
    required FixedExtentScrollController controller,
    required int count,
    required int selectedIndex,
    required String Function(int index) labelBuilder,
    required ValueChanged<int> onChanged,
  }) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification is! ScrollUpdateNotification &&
            notification is! ScrollEndNotification) {
          return false;
        }
        final index = (notification.metrics.pixels / _wheelItemExtent)
            .round()
            .clamp(0, count - 1)
            .toInt();
        if (index != selectedIndex) {
          onChanged(index);
        }
        return false;
      },
      child: ListWheelScrollView.useDelegate(
        controller: controller,
        itemExtent: _wheelItemExtent,
        diameterRatio: 1.65,
        perspective: 0.0028,
        physics: const FixedExtentScrollPhysics(),
        overAndUnderCenterOpacity: 0.30,
        onSelectedItemChanged: (index) {
          if (index != selectedIndex) {
            onChanged(index);
          }
        },
        childDelegate: ListWheelChildBuilderDelegate(
          childCount: count,
          builder: (context, index) {
            if (index < 0 || index >= count) return null;
            final active = index == selectedIndex;
            return Center(
              child: Text(
                labelBuilder(index),
                style: TextStyle(
                  color: active ? AppColors.fg : AppColors.muted,
                  fontSize: active ? 35 : 25,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildSummaryRow() {
    final summary = widget.mode == GlassDateTimePickerMode.timeOnly
        ? _timeLabel()
        : _showTime
        ? '${_dateLabel(_selectedDate)}  ${_timeLabel()}'
        : _allDay
        ? '${_dateLabel(_selectedDate)}  ${_allDayText()}'
        : _dateLabel(_selectedDate);
    return Row(
      children: [
        Text(
          _selectedText(),
          style: const TextStyle(
            color: Colors.black,
            fontSize: 21,
            fontWeight: FontWeight.w500,
          ),
        ),
        const Spacer(),
        Flexible(
          child: Text(
            summary,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: TextStyle(
              color: AppColors.muted.withValues(alpha: 0.78),
              fontSize: 20,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _divider() {
    return Container(
      height: 1,
      margin: const EdgeInsets.symmetric(vertical: 13),
      color: Colors.black.withValues(alpha: 0.08),
    );
  }

  void _previousMonth() {
    final previous = DateTime(_visibleMonth.year, _visibleMonth.month - 1);
    if (_lastDayOfMonth(previous).isBefore(widget.firstDate)) return;
    _setVisibleMonth(previous.year, previous.month, syncControllers: true);
  }

  void _nextMonth() {
    final next = DateTime(_visibleMonth.year, _visibleMonth.month + 1);
    if (next.isAfter(widget.lastDate)) return;
    _setVisibleMonth(next.year, next.month, syncControllers: true);
  }

  void _toggleMonthPane(bool expanded) {
    setState(() {
      _pane = expanded ? _PickerPane.date : _PickerPane.month;
      _setMonthWheelIndexes(_visibleMonth);
    });
    if (!expanded) {
      _syncMonthWheelControllers();
    }
  }

  void _setVisibleMonth(int year, int month, {bool syncControllers = false}) {
    final requested = DateTime(year, month);
    final minMonth = DateTime(widget.firstDate.year, widget.firstDate.month);
    final maxMonth = DateTime(widget.lastDate.year, widget.lastDate.month);
    final next = requested.isBefore(minMonth)
        ? minMonth
        : requested.isAfter(maxMonth)
        ? maxMonth
        : requested;
    final yearIndex = (next.year - _firstYear).clamp(0, _yearCount - 1).toInt();
    final monthIndex = (next.month - 1).clamp(0, 11).toInt();
    final sameMonth =
        next.year == _visibleMonth.year && next.month == _visibleMonth.month;
    final sameWheel =
        yearIndex == _yearWheelIndex && monthIndex == _monthWheelIndex;
    if (sameMonth && sameWheel) {
      return;
    }
    setState(() {
      _visibleMonth = next;
      _yearWheelIndex = yearIndex;
      _monthWheelIndex = monthIndex;
    });
    final wasClamped =
        next.year != requested.year || next.month != requested.month;
    if (syncControllers || wasClamped) {
      _syncMonthWheelControllers();
    }
  }

  void _setMonthWheelIndexes(DateTime month) {
    _yearWheelIndex = (month.year - _firstYear)
        .clamp(0, _yearCount - 1)
        .toInt();
    _monthWheelIndex = (month.month - 1).clamp(0, 11).toInt();
  }

  void _syncMonthWheelControllers() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final yearIndex = (_visibleMonth.year - _firstYear)
          .clamp(0, _yearCount - 1)
          .toInt();
      final monthIndex = (_visibleMonth.month - 1).clamp(0, 11).toInt();
      if (_yearCtrl.hasClients && _yearCtrl.selectedItem != yearIndex) {
        _yearCtrl.jumpToItem(yearIndex);
      }
      if (_monthCtrl.hasClients && _monthCtrl.selectedItem != monthIndex) {
        _monthCtrl.jumpToItem(monthIndex);
      }
    });
  }

  List<DateTime?> _calendarCells(DateTime month) {
    final first = DateTime(month.year, month.month);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leading = first.weekday % 7;
    final cells = <DateTime?>[
      for (int i = 0; i < leading; i++) null,
      for (int day = 1; day <= daysInMonth; day++)
        DateTime(month.year, month.month, day),
    ];
    while (cells.length < 42) {
      cells.add(null);
    }
    return cells;
  }

  List<String> _weekdayLabels() {
    final locale = context.l10n.localeName;
    if (locale.startsWith('zh')) {
      return const ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
    }
    if (locale.startsWith('ja')) {
      return const ['日', '月', '火', '水', '木', '金', '土'];
    }
    if (locale.startsWith('es')) {
      return const ['Dom', 'Lun', 'Mar', 'Mie', 'Jue', 'Vie', 'Sab'];
    }
    return const ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  }

  String _dateLabel(DateTime date) {
    final locale = context.l10n.localeName;
    if (locale.startsWith('zh')) {
      return '${date.year}年${date.month}月${date.day}日';
    }
    if (locale.startsWith('ja')) {
      return '${date.year}年${date.month}月${date.day}日';
    }
    if (locale.startsWith('es')) {
      return '${date.day}/${date.month}/${date.year}';
    }
    return '${date.month}/${date.day}/${date.year}';
  }

  String _monthLabel(DateTime date) {
    final locale = context.l10n.localeName;
    if (locale.startsWith('zh')) return '${date.year}年${date.month}月';
    if (locale.startsWith('ja')) return '${date.year}年${date.month}月';
    if (locale.startsWith('es')) {
      return '${_spanishMonth(date.month)} ${date.year}';
    }
    return '${_englishMonth(date.month)} ${date.year}';
  }

  String _yearWheelLabel(int year) {
    final locale = context.l10n.localeName;
    if (locale.startsWith('zh') || locale.startsWith('ja')) return '$year年';
    return '$year';
  }

  String _monthWheelLabel(int month) {
    final locale = context.l10n.localeName;
    if (locale.startsWith('zh') || locale.startsWith('ja')) return '$month月';
    if (locale.startsWith('es')) return _spanishMonth(month);
    return _englishMonth(month);
  }

  String _timeLabel() =>
      '${_hour.toString().padLeft(2, '0')}:${_minute.toString().padLeft(2, '0')}';

  String _defaultTitle() {
    switch (widget.mode) {
      case GlassDateTimePickerMode.dateTime:
        return _localized('设置时间', 'Set time', '時間を設定', 'Ajustar hora');
      case GlassDateTimePickerMode.dateOnly:
        return _localized('选择日期', 'Select date', '日付を選択', 'Seleccionar fecha');
      case GlassDateTimePickerMode.timeOnly:
        return _localized('选择时间', 'Select time', '時間を選択', 'Seleccionar hora');
    }
  }

  String _cancelText() => _localized('取消', 'Cancel', 'キャンセル', 'Cancelar');
  String _doneText() => _localized('完成', 'Done', '完了', 'Listo');
  String _allDayText() => _localized('全天', 'All-day', '終日', 'Todo el dia');
  String _startText() => _localized('开始', 'Start', '開始', 'Inicio');
  String _timeText() => _localized('时间', 'Time', '時間', 'Hora');
  String _selectedText() =>
      _localized('已选择', 'Selected', '選択済み', 'Seleccionado');

  String _localized(String zh, String en, String ja, String es) {
    final locale = context.l10n.localeName;
    if (locale.startsWith('zh')) return zh;
    if (locale.startsWith('ja')) return ja;
    if (locale.startsWith('es')) return es;
    return en;
  }
}

enum _PickerPane { date, month, time }

DateTime _dayOnly(DateTime date) => DateTime(date.year, date.month, date.day);

DateTime _clampDate(DateTime date, DateTime firstDate, DateTime lastDate) {
  final day = _dayOnly(date);
  if (day.isBefore(firstDate)) {
    return DateTime(
      firstDate.year,
      firstDate.month,
      firstDate.day,
      date.hour,
      date.minute,
    );
  }
  if (day.isAfter(lastDate)) {
    return DateTime(
      lastDate.year,
      lastDate.month,
      lastDate.day,
      date.hour,
      date.minute,
    );
  }
  return date;
}

DateTime _lastDayOfMonth(DateTime month) =>
    DateTime(month.year, month.month + 1, 0);

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String _englishMonth(int month) {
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
  return months[month - 1];
}

String _spanishMonth(int month) {
  const months = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];
  return months[month - 1];
}
