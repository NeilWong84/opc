import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/workbench_models.dart';
import '../l10n/strings.dart';

/// Service codes are not user-facing copy, including codes added by a newer API.
String workbenchKindLabel(BuildContext context, String kind) {
  final s = l10n(context);
  return switch (kind) {
    'request_review' => s.wbRequestReview,
    'clarification' => s.wbClarification,
    'publish' => s.wbPublish,
    'proposal_confirm' => s.wbProposalConfirm,
    'claim' => s.wbClaim,
    'agreement_confirm' => s.wbAgreementConfirm,
    'stage_confirm' => s.wbStageConfirm,
    'stage_revise' => s.wbStageRevise,
    'stage_prepare' => s.wbStagePrepare,
    'change_decide' => s.wbChangeDecide,
    'change_refresh' => s.wbChangeRefresh,
    'final_prepare' => s.wbFinalPrepare,
    'delivery_review' => s.wbDeliveryReview,
    'delivery_publish' => s.wbDeliveryPublish,
    'waiting_delivery' => s.wbWaitingDelivery,
    'acceptance' => s.wbAcceptance,
    'final_revise' => s.wbFinalRevise,
    _ => s.wbKindUnknown,
  };
}

String workbenchRoleLabel(BuildContext context, String? role) => switch (role) {
  'admin' => l10n(context).wbRoleAdmin,
  'customer' => l10n(context).wbRoleCustomer,
  'provider' => l10n(context).wbRoleProvider,
  _ => l10n(context).wbRoleUnknown,
};

String workbenchStageLabel(BuildContext context, String? stage) =>
    switch (stage) {
      'prototype' => l10n(context).phasePrototype,
      'first_test' => l10n(context).phaseFirstTest,
      'integration' => l10n(context).phaseIntegration,
      'launch_test' => l10n(context).phaseLaunchTest,
      _ => l10n(context).wbStageUnknown,
    };

String workbenchTargetLabel(BuildContext context, String target) =>
    switch (target) {
      'review' => l10n(context).wbTargetReview,
      'publication' => l10n(context).wbTargetPublication,
      'proposal' => l10n(context).wbTargetProposal,
      'agreement' => l10n(context).wbTargetAgreement,
      'milestone' => l10n(context).wbTargetMilestone,
      'change' => l10n(context).wbTargetChange,
      'delivery' => l10n(context).wbTargetDelivery,
      'project' => l10n(context).wbTargetProject,
      _ => l10n(context).wbTargetUnknown,
    };

IconData workbenchKindIcon(String kind) => switch (kind) {
  'request_review' => Icons.fact_check_outlined,
  'clarification' => Icons.question_answer_outlined,
  'publish' => Icons.campaign_outlined,
  'proposal_confirm' => Icons.handshake_outlined,
  'claim' => Icons.assignment_turned_in_outlined,
  'agreement_confirm' => Icons.gavel_outlined,
  'stage_confirm' => Icons.check_circle_outline,
  'stage_revise' => Icons.edit_note,
  'stage_prepare' => Icons.build_outlined,
  'change_decide' => Icons.rule_outlined,
  'change_refresh' => Icons.refresh,
  'final_prepare' => Icons.cloud_upload_outlined,
  'delivery_review' => Icons.policy_outlined,
  'delivery_publish' => Icons.publish_outlined,
  'waiting_delivery' => Icons.hourglass_top,
  'acceptance' => Icons.verified_outlined,
  'final_revise' => Icons.build_circle_outlined,
  _ => Icons.work_outline,
};

/// These are instants, always shown in Japan time irrespective of device zone.
String workbenchTimeLabel(BuildContext context, DateTime? time) {
  if (time == null) return l10n(context).wbTimeUnknown;
  final jst = time.toUtc().add(const Duration(hours: 9));
  String two(int value) => value.toString().padLeft(2, '0');
  return '${jst.year}/${two(jst.month)}/${two(jst.day)} '
      '${two(jst.hour)}:${two(jst.minute)} JST';
}

class WorkbenchTaskLabel extends StatelessWidget {
  const WorkbenchTaskLabel({super.key, required this.kind});
  final String kind;

  @override
  Widget build(BuildContext context) =>
      StatusPill(workbenchKindLabel(context, kind));
}

/// A task is a navigation hint. Opening it must still refresh the actual object.
class WorkbenchTaskCard extends StatelessWidget {
  const WorkbenchTaskCard({super.key, required this.task, this.onTap});
  final WorkbenchTask task;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = l10n(context);
    final c = AppColors.of(context);
    final role = workbenchRoleLabel(context, task.responsibleRole);
    final name = task.responsibleName;
    final responsible = name == null || name.trim().isEmpty
        ? role
        : '$role · $name';
    // This public projection must not reveal internal delivery versions/times.
    final waitingDelivery = task.kind == 'waiting_delivery';
    final confirmed = task.confirmedCount;
    return OpcCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ExcludeSemantics(
                child: Icon(
                  workbenchKindIcon(task.kind),
                  size: 16,
                  color: c.primary,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  task.publicCode,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
          const Gap(8),
          Text(task.title, style: Theme.of(context).textTheme.titleMedium),
          const Gap(10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              WorkbenchTaskLabel(kind: task.kind),
              if (task.stageKey != null)
                StatusPill(workbenchStageLabel(context, task.stageKey)),
              if (!waitingDelivery && task.version != null && task.version! > 0)
                StatusPill(s.wbVersion(task.version!)),
            ],
          ),
          const Gap(10),
          Text(s.wbResponsible(responsible)),
          if (!waitingDelivery) ...[
            const Gap(6),
            Text(
              s.wbWaitingSince(workbenchTimeLabel(context, task.waitingSince)),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (task.engagementId != null) ...[
            const Gap(8),
            Text(
              confirmed != null && confirmed >= 0 && confirmed <= 4
                  ? s.wbConfirmedCount(confirmed)
                  : s.wbProgressUnknown,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (onTap != null) ...[
            const Gap(12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    workbenchTargetLabel(
                      context,
                      waitingDelivery ? 'project' : task.actionTarget,
                    ),
                    style: TextStyle(
                      color: c.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ExcludeSemantics(
                  child: Icon(Icons.chevron_right, color: c.primary),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
