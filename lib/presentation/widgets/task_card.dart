import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/app_colors.dart';
import '../../core/locale/l10n_extension.dart';
import '../../core/locale/task_format.dart';
import '../../data/models/task_model.dart';
import 'glass_container.dart';

class TaskCard extends StatefulWidget {
  final TaskModel task;
  final VoidCallback onTap;
  final VoidCallback onToggle;

  const TaskCard({
    super.key,
    required this.task,
    required this.onTap,
    required this.onToggle,
  });

  @override
  State<TaskCard> createState() => _TaskCardState();
}

class _TaskCardState extends State<TaskCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _checkCtrl;
  late Animation<double> _checkScale;
  late Animation<double> _checkOpacity;

  @override
  void initState() {
    super.initState();
    _checkCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    // Icon pops in with a springy bounce after the circle fill
    _checkScale = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _checkCtrl,
        curve: const Interval(0.25, 1.0, curve: Curves.elasticOut),
      ),
    );
    // Icon fades in during the first half
    _checkOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _checkCtrl,
        curve: const Interval(0.2, 0.65, curve: Curves.easeIn),
      ),
    );
    if (widget.task.isDone) _checkCtrl.value = 1.0;
  }

  @override
  void didUpdateWidget(TaskCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.task.isDone != oldWidget.task.isDone) {
      if (widget.task.isDone) {
        _checkCtrl.forward();
      } else {
        _checkCtrl.reverse();
      }
    }
  }

  @override
  void dispose() {
    _checkCtrl.dispose();
    super.dispose();
  }

  void _handleToggle() {
    HapticFeedback.lightImpact();
    widget.onToggle();
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    final dueDate = task.dueDate;
    final dueLabel = dueDate != null && TaskFormat.hasSpecificDueTime(task)
        ? TaskFormat.dayPeriodTimeLabel(context.l10n, dueDate)
        : '';
    final hasMeta =
        dueLabel.isNotEmpty ||
        task.groupName != null ||
        task.messages.isNotEmpty;
    return GestureDetector(
      onTap: widget.onTap,
      child: GlassContainer(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        borderRadius: 18,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // ── Check circle (40px touch target, 28px visual) ──
            GestureDetector(
              onTap: _handleToggle,
              behavior: HitTestBehavior.opaque,
              child: SizedBox(
                width: 40,
                height: 40,
                child: Center(
                  child: AnimatedBuilder(
                    animation: _checkCtrl,
                    builder: (_, __) {
                      final progress = _checkCtrl.value;
                      // Circle fill & border animate together with the controller
                      final fillColor = Color.lerp(
                        AppColors.accent.withValues(alpha: 0.10),
                        AppColors.accent,
                        Curves.easeOut.transform(progress),
                      )!;
                      final borderColor = Color.lerp(
                        AppColors.accent.withValues(alpha: 0.82),
                        AppColors.accent,
                        Curves.easeOut.transform(progress),
                      )!;
                      return Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: fillColor,
                          border: Border.all(color: borderColor, width: 1.8),
                          boxShadow: progress > 0.5
                              ? [
                                  BoxShadow(
                                    color: AppColors.accent.withValues(
                                      alpha: 0.35 * progress,
                                    ),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ]
                              : null,
                        ),
                        child: FadeTransition(
                          opacity: _checkOpacity,
                          child: ScaleTransition(
                            scale: _checkScale,
                            child: const Icon(
                              Icons.check_rounded,
                              size: 15,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            // ── Content ──
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 200),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: task.isDone ? AppColors.muted : AppColors.fg,
                      decoration: task.isDone
                          ? TextDecoration.lineThrough
                          : TextDecoration.none,
                      decorationColor: AppColors.muted,
                      letterSpacing: -0.1,
                    ),
                    child: Text(task.title, maxLines: 2),
                  ),
                  if (hasMeta) ...[
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        if (dueLabel.isNotEmpty) ...[
                          Text(
                            dueLabel,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.accentRed,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (task.groupName != null ||
                              task.messages.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Text(
                              '·',
                              style: TextStyle(
                                color: AppColors.muted.withValues(alpha: 0.5),
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                        ],
                        if (task.groupName != null) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: task.groupColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              task.groupName!,
                              style: TextStyle(
                                fontSize: 11,
                                color: task.groupColor,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.1,
                              ),
                            ),
                          ),
                        ],
                        if (task.messages.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 11,
                            color: AppColors.muted.withValues(alpha: 0.7),
                          ),
                          const SizedBox(width: 3),
                          Text(
                            '${task.messages.length}',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.muted.withValues(alpha: 0.7),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            // ── Priority dot ──
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: task.priorityColor,
                boxShadow: [
                  BoxShadow(
                    color: task.priorityColor.withValues(alpha: 0.4),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
