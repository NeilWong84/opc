import 'package:flutter/material.dart';

import '../core/widgets.dart';
import '../data/project_milestones.dart';
import '../data/models.dart';
import '../data/workbench_models.dart';
import '../l10n/strings.dart';
import 'api_flow_charts.dart';
import 'api_milestone_page.dart';
import 'api_workbench_widgets.dart';
import 'api_workspace.dart';

/// A projection of the current authorized task queue and milestone board.
/// Dates and submitted artifacts never stand in for a valid customer decision.
class ApiProjectOverview extends StatelessWidget {
  const ApiProjectOverview({
    super.key,
    required this.board,
    required this.tasks,
    required this.onStage,
    required this.onTask,
    required this.onRetry,
    this.error,
    this.hideInternalDelivery = false,
    this.enabled = true,
  });

  final ProjectMilestoneBoard? board;
  final List<WorkbenchTask> tasks;
  final ValueChanged<String> onStage;
  final ValueChanged<WorkbenchTask> onTask;
  final VoidCallback onRetry;
  final Object? error;
  final bool hideInternalDelivery;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final s = l10n(context);
    final board = this.board;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(s.projectNextStep),
        const Gap(12),
        if (error != null) ...[
          InfoNote(apiError(context, error!), warning: true),
          PrimaryButton(label: s.apiRetry, onPressed: onRetry),
        ] else if (tasks.isEmpty)
          InfoNote(s.projectNoNextStep)
        else
          for (var i = 0; i < tasks.length; i++) ...[
            () {
              final task = tasks[i];
              return OpcCard(
                key: ValueKey(
                  'project-next-${task.kind}-${task.responsibleRole}-${task.stageKey ?? task.changeId ?? task.deliveryId ?? task.actionTarget}-$i',
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      hideInternalDelivery &&
                              const [
                                'delivery_review',
                                'delivery_publish',
                              ].contains(task.kind)
                          ? s.projectWaitingDelivery
                          : workbenchKindLabel(context, task.kind),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (task.stageKey != null) ...[
                      const Gap(6),
                      Text(phaseTitle(context, task.stageKey!)),
                    ],
                    const Gap(8),
                    Text(
                      [
                        workbenchRoleLabel(context, task.responsibleRole),
                        if (task.responsibleName?.isNotEmpty == true)
                          task.responsibleName!,
                      ].join(' · '),
                    ),
                    // Waiting delivery deliberately discloses no internal
                    // quality-check time, unpublished version or artifact.
                    if (task.kind == 'waiting_delivery' ||
                        hideInternalDelivery &&
                            const [
                              'delivery_review',
                              'delivery_publish',
                            ].contains(task.kind)) ...[
                      const Gap(8),
                      Text(s.projectWaitingDeliveryBody),
                    ] else ...[
                      if (task.version != null) ...[
                        const Gap(6),
                        Text('${s.apiVersion} ${task.version}'),
                      ],
                      if (task.waitingSince != null)
                        Text(
                          jst(task.waitingSince!),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      const Gap(12),
                      PrimaryButton(
                        key: ValueKey(
                          'project-task-${task.kind}-${task.responsibleRole}-$i',
                        ),
                        label: workbenchTargetLabel(context, task.actionTarget),
                        secondary: true,
                        onPressed: enabled ? () => onTask(task) : null,
                      ),
                    ],
                  ],
                ),
              );
            }(),
            const Gap(12),
          ],
        if (board != null && board.legacy)
          InfoNote(s.phaseLegacy)
        else if (board != null) ...[
          const Gap(8),
          SectionLabel(s.phaseTitle),
          const Gap(12),
          OpcMilestoneTrack(
            board: board,
            onTapStage: enabled ? onStage : null,
          ),
          const Gap(12),
          for (final stage in board.stages) ...[
            OpcCard(
              key: ValueKey('project-stage-${stage.key}'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 6,
                    children: [
                      Text(
                        phaseTitle(context, stage.key),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      StatusPill(phaseState(context, stage.state)),
                    ],
                  ),
                  if (stage.planDate != null) ...[
                    const Gap(6),
                    Text(
                      '${s.phasePlan}: ${requestDateValue(stage.planDate!)}',
                    ),
                  ],
                  if (stage.current != null) ...[
                    const Gap(6),
                    Text(
                      '${s.phaseSubmittedAt}: ${jst(stage.current!.submittedAt)} · v${stage.current!.version}',
                    ),
                    if (stageSubmissionTimeliness(
                          context,
                          stage.planDate,
                          stage.current!.submittedAt,
                        )
                        case final timeliness?) ...[
                      const Gap(6),
                      Wrap(
                        children: [
                          StatusPill(
                            timeliness.label,
                            warning: !timeliness.onTime,
                          ),
                        ],
                      ),
                    ],
                  ],
                  if (stage.confirmationValid && stage.completedAt != null) ...[
                    const Gap(6),
                    Text('${s.phaseConfirmedAt}: ${jst(stage.completedAt!)}'),
                  ],
                  const Gap(10),
                  PrimaryButton(
                    key: ValueKey('project-open-${stage.key}'),
                    label: s.phaseEntry,
                    secondary: true,
                    onPressed: enabled ? () => onStage(stage.key) : null,
                  ),
                ],
              ),
            ),
            const Gap(12),
          ],
        ],
      ],
    );
  }
}
