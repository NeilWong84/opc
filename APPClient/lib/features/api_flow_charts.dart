import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../data/project_milestones.dart';
import '../l10n/strings.dart';
import 'api_milestone_page.dart' show phaseState, phaseTitle;

/// Palette for data charts and workflow visualizers across light/dark themes.
class FlowChartColors {
  const FlowChartColors(this.dark);
  final bool dark;

  static FlowChartColors of(BuildContext context) =>
      FlowChartColors(Theme.of(context).brightness == Brightness.dark);

  Color get teal => dark ? const Color(0xFF64DDB4) : const Color(0xFF086E61);
  Color get blue => dark ? const Color(0xFF7CB7FF) : const Color(0xFF1F63B4);
  Color get amber => dark ? const Color(0xFFF2C078) : const Color(0xFFB56E14);
  Color get purple => dark ? const Color(0xFFC29BFF) : const Color(0xFF6B46C1);
  Color get green => dark ? const Color(0xFF7CE09B) : const Color(0xFF1D7A46);
  Color get coral => dark ? const Color(0xFFFF8F8F) : const Color(0xFFC0392B);
  Color get muted => dark ? const Color(0xFF425A5C) : const Color(0xFFD2DDD8);
}

class OpcFlowSegment {
  const OpcFlowSegment({
    required this.label,
    required this.count,
    required this.color,
    this.icon,
  });
  final String label;
  final int count;
  final Color color;
  final IconData? icon;
}

/// Proportional stacked horizontal bar chart with legend for real integer counts.
class OpcStackedBarChart extends StatelessWidget {
  const OpcStackedBarChart({
    super.key,
    required this.title,
    required this.segments,
    this.subtitle,
  });
  final String title;
  final String? subtitle;
  final List<OpcFlowSegment> segments;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final fc = FlowChartColors.of(context);
    final total = segments.fold<int>(0, (sum, s) => sum + math.max(0, s.count));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleSmall),
            Text(
              l10n(context).flowTotalCount(total),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        if (subtitle != null) ...[
          const Gap(4),
          Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
        ],
        const Gap(10),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            height: 12,
            child: total <= 0
                ? ColoredBox(color: fc.muted)
                : Row(
                    children: [
                      for (final seg in segments)
                        if (seg.count > 0)
                          Expanded(
                            flex: seg.count,
                            child: ColoredBox(color: seg.color),
                          ),
                    ],
                  ),
          ),
        ),
        const Gap(10),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            for (final seg in segments)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: seg.color,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      '${seg.label} (${seg.count})',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: c.text),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

class OpcPipelineRow {
  const OpcPipelineRow({
    required this.keyName,
    required this.label,
    required this.count,
    required this.color,
    required this.icon,
    this.onTap,
  });
  final String keyName;
  final String label;
  final int count;
  final Color color;
  final IconData icon;
  final VoidCallback? onTap;
}

/// Interactive horizontal bar chart showing real item counts per workflow phase.
class OpcPipelineBarChart extends StatelessWidget {
  const OpcPipelineBarChart({
    super.key,
    required this.title,
    required this.rows,
    this.hint,
  });
  final String title;
  final String? hint;
  final List<OpcPipelineRow> rows;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final fc = FlowChartColors.of(context);
    final maxCount = rows.fold<int>(
      0,
      (prev, r) => math.max(prev, math.max(0, r.count)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        if (hint != null) ...[
          const Gap(4),
          Text(hint!, style: Theme.of(context).textTheme.bodySmall),
        ],
        const Gap(12),
        for (final row in rows) ...[
          InkWell(
            key: ValueKey(row.keyName),
            onTap: row.onTap,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(row.icon, size: 16, color: row.color),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          row.label,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${row.count}',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: row.count > 0 ? row.color : c.secondary,
                        ),
                      ),
                      if (row.onTap != null) ...[
                        const SizedBox(width: 4),
                        Icon(Icons.chevron_right, size: 16, color: c.secondary),
                      ],
                    ],
                  ),
                  const Gap(6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final ratio = maxCount <= 0
                            ? 0.0
                            : (row.count / maxCount).clamp(0.0, 1.0);
                        final barWidth = row.count == 0
                            ? 0.0
                            : math.max(
                                8.0,
                                constraints.maxWidth * ratio,
                              );
                        return Stack(
                          children: [
                            Container(
                              height: 8,
                              width: constraints.maxWidth,
                              color: fc.muted.withValues(alpha: 0.45),
                            ),
                            Container(
                              height: 8,
                              width: barWidth,
                              decoration: BoxDecoration(
                                color: row.color,
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Gap(4),
        ],
      ],
    );
  }
}

/// Custom-painted progress ring strictly tied to real confirmed/total integer counts.
class OpcRingMetric extends StatelessWidget {
  const OpcRingMetric({
    super.key,
    required this.completed,
    required this.total,
    this.size = 64,
    this.color,
  });
  final int completed;
  final int total;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final fc = FlowChartColors.of(context);
    final ratio = total <= 0 ? 0.0 : (completed / total).clamp(0.0, 1.0);
    final ringColor = color ?? c.primary;
    return Semantics(
      label: '$completed / $total',
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(
            ratio: ratio,
            activeColor: ringColor,
            trackColor: fc.muted,
            strokeWidth: 7,
          ),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  '$completed/$total',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: c.text,
                    fontWeight: FontWeight.w800,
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

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.ratio,
    required this.activeColor,
    required this.trackColor,
    required this.strokeWidth,
  });
  final double ratio;
  final Color activeColor;
  final Color trackColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, trackPaint);
    if (ratio > 0) {
      final activePaint = Paint()
        ..color = activeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * ratio,
        false,
        activePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.ratio != ratio ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.trackColor != trackColor;
}

/// Computes the 0-based active step index (0..5) in the PDF 6-phase lifecycle:
/// 0: Intake, 1: Dual Review & Publish, 2: Claim / Agreement,
/// 3: Four-Stage Milestones, 4: Final Delivery & Internal Check, 5: Acceptance/Done.
int lifecycleStepIndex(WorkItem item) {
  if (item.intakeState == 'draft') return 0;
  if (item.engagementId == null) {
    if (item.isPublished) return 2;
    return 1;
  }
  if (item.pendingConfirmation || item.intakeState == 'pending_confirmation') {
    return 2;
  }
  return switch (item.status) {
    WorkStatus.developing || WorkStatus.revision => 3,
    WorkStatus.internalReview => 4,
    WorkStatus.awaitingAcceptance || WorkStatus.completed => 5,
    _ => 1,
  };
}

/// Visual 6-step end-to-end PDF lifecycle stepper for request & project detail.
class OpcLifecycleStepper extends StatelessWidget {
  const OpcLifecycleStepper({
    super.key,
    required this.item,
    this.hideInternalDelivery = false,
  });
  final WorkItem item;
  final bool hideInternalDelivery;

  @override
  Widget build(BuildContext context) {
    final s = l10n(context);
    final c = AppColors.of(context);
    final fc = FlowChartColors.of(context);
    final active = lifecycleStepIndex(item);
    final completed = item.status == WorkStatus.completed && !item.isVoided;
    final terminated =
        item.isVoided ||
        const {
          'rejected',
          'withdrawn',
          'cancelled',
        }.contains(item.intakeState);
    final steps = [
      (s.flowStepIntake, Icons.description_outlined),
      (s.flowStepReviewPublish, Icons.fact_check_outlined),
      (s.flowStepClaim, Icons.handshake_outlined),
      (s.flowStepMilestones, Icons.view_timeline_outlined),
      (s.flowStepFinalDelivery, Icons.inventory_2_outlined),
      (s.flowStepAcceptance, Icons.verified_outlined),
    ];

    return OpcCard(
      key: const Key('opc-lifecycle-stepper'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              SectionLabel(s.flowLifecycleTitle),
              StatusPill(
                item.engagementId != null
                    ? s.flowObjectProject
                    : s.flowObjectRequest,
                warning: terminated,
              ),
            ],
          ),
          const Gap(14),
          LayoutBuilder(
            builder: (context, constraints) {
              final textScale = MediaQuery.textScalerOf(context).scale(12) / 12;
              final cols = constraints.maxWidth / textScale >= 340
                  ? 3
                  : (constraints.maxWidth / textScale >= 220 ? 2 : 1);
              final tileWidth =
                  (constraints.maxWidth - (cols - 1) * 8) / cols;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < steps.length; i++)
                    _stepNode(
                      context,
                      width: tileWidth,
                      index: i,
                      label: steps[i].$1,
                      icon: steps[i].$2,
                      done: completed || (!terminated && i < active),
                      current: !completed && i == active,
                      terminated: terminated && i == active,
                      c: c,
                      fc: fc,
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _stepNode(
    BuildContext context, {
    required double width,
    required int index,
    required String label,
    required IconData icon,
    required bool done,
    required bool current,
    required bool terminated,
    required AppColors c,
    required FlowChartColors fc,
  }) {
    final accent = terminated
        ? fc.coral
        : done
        ? fc.green
        : current
        ? c.primary
        : c.secondary;
    final bg = terminated
        ? fc.coral.withValues(alpha: 0.12)
        : current
        ? c.soft
        : done
        ? fc.green.withValues(alpha: 0.1)
        : c.raised;
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: current || terminated ? accent : c.border,
          width: current || terminated ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          Icon(
            done
                ? Icons.task_alt
                : terminated
                ? Icons.block
                : icon,
            size: 16,
            color: accent,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '${index + 1}. $label',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: current || done || terminated ? c.text : c.secondary,
                fontWeight: current || done ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Independent dual-review & publication visibility card per PDF Page 5.
class OpcDualReviewCard extends StatelessWidget {
  const OpcDualReviewCard({super.key, required this.item});
  final WorkItem item;

  @override
  Widget build(BuildContext context) {
    final s = l10n(context);
    final c = AppColors.of(context);
    final fc = FlowChartColors.of(context);
    final publishText = item.isPublished
        ? s.flowDualReviewPublished
        : (item.technicalApproved && item.complianceApproved)
        ? s.flowDualReviewReadyToPublish
        : s.flowDualReviewNotPublished;
    final publishColor = item.isPublished
        ? fc.green
        : (item.technicalApproved && item.complianceApproved)
        ? fc.amber
        : c.secondary;

    Widget row(String label, String status, bool ok, Color color) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle : Icons.schedule,
            size: 18,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              status,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

    return OpcCard(
      key: const Key('opc-dual-review-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionLabel(s.flowDualReviewTitle),
          const Gap(8),
          row(
            s.flowDualReviewTech,
            item.technicalApproved
                ? s.flowDualReviewApproved
                : s.flowDualReviewPending,
            item.technicalApproved,
            item.technicalApproved ? fc.green : fc.amber,
          ),
          Divider(height: 1, color: c.border),
          row(
            s.flowDualReviewCompliance,
            item.complianceApproved
                ? s.flowDualReviewApproved
                : s.flowDualReviewPending,
            item.complianceApproved,
            item.complianceApproved ? fc.green : fc.amber,
          ),
          Divider(height: 1, color: c.border),
          row(
            s.flowDualReviewPublish,
            publishText,
            item.isPublished,
            publishColor,
          ),
          const Gap(8),
          Text(
            s.flowDualReviewNote,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// Visual 4-stage milestone track built from a real ProjectMilestoneBoard.
class OpcMilestoneTrack extends StatelessWidget {
  const OpcMilestoneTrack({
    super.key,
    required this.board,
    this.onTapStage,
  });
  final ProjectMilestoneBoard board;
  final ValueChanged<String>? onTapStage;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final fc = FlowChartColors.of(context);
    final s = l10n(context);
    final confirmedCount = board.stages.where((st) => st.confirmationValid).length;

    Color stageColor(ProjectMilestone stage) {
      if (stage.confirmationValid) return fc.green;
      return switch (stage.state) {
        MilestoneState.pendingConfirmation => fc.amber,
        MilestoneState.revision => fc.coral,
        MilestoneState.inProgress => fc.blue,
        MilestoneState.completed => fc.green,
        MilestoneState.notStarted => c.secondary,
      };
    }

    IconData stageIcon(ProjectMilestone stage) {
      if (stage.confirmationValid) return Icons.check_circle;
      return switch (stage.state) {
        MilestoneState.pendingConfirmation => Icons.hourglass_top,
        MilestoneState.revision => Icons.edit_note,
        MilestoneState.inProgress => Icons.play_circle_outline,
        MilestoneState.completed => Icons.check_circle,
        MilestoneState.notStarted => Icons.radio_button_unchecked,
      };
    }

    return OpcCard(
      key: const Key('opc-milestone-track'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              OpcRingMetric(
                completed: confirmedCount,
                total: 4,
                size: 62,
                color: confirmedCount == 4 ? fc.green : c.primary,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$confirmedCount / 4 · ${s.phaseConfirmedCount}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const Gap(4),
                    Text(
                      s.flowScheduleConfirmNote,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Gap(14),
          LayoutBuilder(
            builder: (context, constraints) {
              final textScale = MediaQuery.textScalerOf(context).scale(12) / 12;
              final cols = constraints.maxWidth / textScale >= 340
                  ? 2
                  : 1;
              final width = (constraints.maxWidth - (cols - 1) * 8) / cols;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < board.stages.length; i++)
                    () {
                      final stage = board.stages[i];
                      final accent = stageColor(stage);
                      return SizedBox(
                        width: width,
                        child: InkWell(
                          onTap: onTapStage == null
                              ? null
                              : () => onTapStage!(stage.key),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: stage.confirmationValid
                                    ? accent
                                    : c.border,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(stageIcon(stage), size: 18, color: accent),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '0${i + 1} ${phaseTitle(context, stage.key)}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall,
                                      ),
                                      Text(
                                        phaseState(context, stage.state),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(color: accent),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }(),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// PDF Page 8 schedule timeliness comparison:
/// Compares the JST calendar date of actual submission against the customer plan date.
/// Never treats customer confirmation wait time as provider delivery delay.
({String label, bool onTime})? stageSubmissionTimeliness(
  BuildContext context,
  DateTime? planDate,
  DateTime? submittedAt,
) {
  if (planDate == null || submittedAt == null) return null;
  final s = l10n(context);
  final submittedJst = submittedAt.toUtc().add(const Duration(hours: 9));
  final submittedDay = DateTime.utc(
    submittedJst.year,
    submittedJst.month,
    submittedJst.day,
  );
  final plannedDay = DateTime.utc(planDate.year, planDate.month, planDate.day);
  final planStr = requestDateValue(planDate);
  final onTime = !submittedDay.isAfter(plannedDay);
  return (
    label: onTime
        ? s.flowScheduleOnTime(planStr)
        : s.flowScheduleLate(planStr),
    onTime: onTime,
  );
}
