import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../data/project_milestones.dart';
import '../l10n/strings.dart';
import 'api_rich_content.dart';
import 'api_workspace.dart';

String phaseTitle(BuildContext context, String key) {
  final s = l10n(context);
  return switch (key) {
    'prototype' => s.phasePrototype,
    'first_test' => s.phaseFirstTest,
    'integration' => s.phaseIntegration,
    'launch_test' => s.phaseLaunchTest,
    _ => s.phaseTitle,
  };
}

String phaseState(BuildContext context, MilestoneState state) {
  final s = l10n(context);
  return switch (state) {
    MilestoneState.notStarted => s.phaseNotStarted,
    MilestoneState.inProgress => s.phaseInProgress,
    MilestoneState.pendingConfirmation => s.phasePending,
    MilestoneState.revision => s.phaseRevision,
    MilestoneState.completed => s.phaseCompleted,
  };
}

String phaseEvent(BuildContext context, String kind) {
  final s = l10n(context);
  return switch (kind) {
    'started' => s.phaseEventStarted,
    'submitted' => s.phaseEventSubmitted,
    'confirmed' => s.phaseEventConfirmed,
    'revision_requested' => s.phaseEventReturned,
    'withdrawn' => s.phaseEventWithdrawn,
    'reopened' => s.phaseEventReopened,
    _ => s.phaseTimeline,
  };
}

class ApiMilestonePage extends StatefulWidget {
  const ApiMilestonePage({
    super.key,
    required this.app,
    required this.engagementId,
    this.initialBoard,
    this.stageKey,
    this.submissionId,
    this.changeId,
  });
  final AppController app;
  final String engagementId;
  final ProjectMilestoneBoard? initialBoard;
  final String? stageKey;
  final String? submissionId;
  final String? changeId;
  @override
  State<ApiMilestonePage> createState() => _ApiMilestonePageState();
}

class _ApiMilestonePageState extends State<ApiMilestonePage>
    with WidgetsBindingObserver {
  ProjectMilestoneBoard? _board;
  Object? _error;
  bool _reading = false;
  bool _reloadRequested = false;
  int _generation = 0;
  late final _account = widget.app.repository.session?.id;
  bool _overview = false;
  ProjectMilestoneRepository get _repo =>
      widget.app.repository as ProjectMilestoneRepository;
  bool get _provider =>
      widget.app.repository.session?.role == UserRole.provider;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.app.addListener(_sessionChanged);
    final initial = widget.initialBoard;
    if (initial != null && initial.engagementId == widget.engagementId) {
      _board = initial;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    ++_generation;
    WidgetsBinding.instance.removeObserver(this);
    widget.app.removeListener(_sessionChanged);
    super.dispose();
  }

  void _sessionChanged() {
    if (widget.app.repository.session?.id == _account || !mounted) return;
    ++_generation;
    setState(() {
      _board = null;
      _error = const RepositoryException('unauthenticated', 'Session changed');
      _reading = false;
      _reloadRequested = false;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        ModalRoute.of(context)?.isCurrent == true) {
      _load();
    }
  }

  Future<void> _load() async {
    if (!mounted) return;
    if (_reading) {
      _reloadRequested = true;
      return;
    }
    final generation = ++_generation;
    setState(() {
      _reading = true;
      _board = null;
      _error = null;
    });
    try {
      final value = await _repo.projectMilestones(widget.engagementId);
      if (!mounted ||
          generation != _generation ||
          _account != widget.app.repository.session?.id) {
        return;
      }
      setState(() => _board = value);
    } catch (error) {
      if (mounted && generation == _generation) setState(() => _error = error);
      if (mounted && widget.app.repository.session == null) {
        widget.app.syncSession();
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _reading = false);
        if (_reloadRequested) {
          _reloadRequested = false;
          _load();
        }
      }
    }
  }

  Future<void> _action(Future<void> Function() action) async {
    if (await apiAction(context, widget.app, action) && mounted) await _load();
  }

  Future<void> _changeDialog(
    ProjectMilestoneBoard board, {
    MilestoneChange? change,
    bool approve = false,
  }) async {
    final s = l10n(context);
    final proposing = change == null;
    if (!proposing && (approve ? !change.canApprove : !change.canReject)) {
      return;
    }
    final title = proposing
        ? s.phaseProposeChange
        : approve
        ? s.phaseApproveChange
        : s.phaseRejectChange;
    final reason = TextEditingController();
    final selected = <String>{};
    final form = GlobalKey<FormState>();
    String? selectionError;
    final dialog = DialogRoute<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(title),
          scrollable: true,
          content: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(s.phaseChangeWarning),
                const Gap(12),
                if (proposing) ...[
                  Text(s.phaseAffectedStages),
                  for (final stage in board.stages.where(
                    (v) => v.recordedState != 'not_started',
                  ))
                    CheckboxListTile(
                      key: ValueKey('phase-affect-${stage.key}'),
                      contentPadding: EdgeInsets.zero,
                      title: Text(phaseTitle(context, stage.key)),
                      value: selected.contains(stage.key),
                      onChanged: (value) => update(() {
                        if (value == true) {
                          selected.add(stage.key);
                        } else {
                          selected.remove(stage.key);
                        }
                        selectionError = null;
                      }),
                    ),
                  if (selectionError != null)
                    Text(
                      selectionError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                ] else ...[
                  Text(change.reason),
                  const Gap(8),
                  Text(
                    change.affected
                        .map((key) => phaseTitle(context, key))
                        .join(' / '),
                  ),
                ],
                if (proposing || !approve) ...[
                  const Gap(12),
                  OpcLabeledField(
                    label: proposing ? s.phaseChangeReason : s.phaseReason,
                    child: ApiLengthCounter(
                      controller: reason,
                      maxLength: 4000,
                      builder: (overLimit) => TextFormField(
                        key: const Key('phase-change-reason'),
                        controller: reason,
                        minLines: 3,
                        maxLines: 6,
                        maxLength: 4000,
                        buildCounter: ApiLengthCounter.inputCounter,
                        decoration: InputDecoration(
                          errorText: overLimit ? ' ' : null,
                        ),
                        validator: (v) =>
                            (v ?? '').trim().isEmpty ? s.apiRequired : null,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(s.apiCancel),
            ),
            FilledButton(
              key: const Key('phase-change-confirm'),
              onPressed: () {
                final valid = form.currentState!.validate();
                if (proposing &&
                    !board.stages.any(
                      (v) =>
                          selected.contains(v.key) &&
                          v.recordedState == 'completed',
                    )) {
                  update(() => selectionError = s.phaseChooseAffected);
                  return;
                }
                if (valid) Navigator.pop(context, true);
              },
              child: Text(title),
            ),
          ],
        ),
      ),
    );
    final confirmed = await Navigator.of(context).push(dialog);
    final feedback = reason.text.trim();
    dialog.completed.then((_) => reason.dispose());
    if (confirmed != true || !mounted) return;
    await _action(
      () => proposing
          ? _repo.proposeMilestoneChange(
              board,
              feedback,
              board.stages
                  .where((v) => selected.contains(v.key))
                  .map((v) => v.key)
                  .toList(),
            )
          : _repo.decideMilestoneChange(
              board,
              change,
              approve ? 'approved' : 'rejected',
              feedback,
            ),
    );
  }

  Widget _changeCard(ProjectMilestoneBoard board, MilestoneChange change) {
    final s = l10n(context);
    final title = switch (change.status) {
      'approved' => s.phaseChangeApproved,
      'rejected' => s.phaseChangeRejected,
      'superseded' => s.phaseChangeSuperseded,
      _ => s.phaseChangePending,
    };
    final decision = change.decision;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleSmall),
            const Gap(8),
            Text(
              '${s.phaseAffectedStages}: ${change.affected.map((key) => phaseTitle(context, key)).join(' / ')}',
            ),
            ApiRichContent(app: widget.app, text: change.reason),
            Text(
              '${change.author} · ${jst(change.proposedAt)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (decision != null) ...[
              const Gap(8),
              Text(
                '${decision['decided_name']} · ${jst(DateTime.parse(decision['decided_at'] as String))}',
              ),
              if ((decision['feedback'] as String).isNotEmpty)
                ApiRichContent(
                  app: widget.app,
                  text: decision['feedback'] as String,
                ),
            ],
            if (!_provider &&
                change.status == 'pending' &&
                board.editable &&
                (change.canApprove || change.canReject)) ...[
              const Gap(12),
              if (change.canApprove)
                PrimaryButton(
                  key: const Key('phase-approve-change'),
                  label: s.phaseApproveChange,
                  onPressed: widget.app.busy
                      ? null
                      : () =>
                            _changeDialog(board, change: change, approve: true),
                ),
              if (change.canApprove && change.canReject) const Gap(8),
              if (change.canReject)
                PrimaryButton(
                  key: const Key('phase-reject-change'),
                  label: s.phaseRejectChange,
                  secondary: true,
                  onPressed: widget.app.busy
                      ? null
                      : () => _changeDialog(board, change: change),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _decision(ProjectMilestone stage, String decision) async {
    final board = _board;
    if (board == null) return;
    final s = l10n(context);
    final withdrawal = decision == 'withdraw';
    final confirmation = decision == 'confirmed';
    final title = withdrawal
        ? s.phaseWithdraw
        : confirmation
        ? s.phaseConfirm
        : s.phaseReturn;
    final reason = TextEditingController();
    final form = GlobalKey<FormState>();
    final dialog = DialogRoute<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        scrollable: true,
        content: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${phaseTitle(context, stage.key)} · v${stage.current!.version}',
              ),
              const Gap(12),
              Text(s.phaseDecisionWarning),
              if (!confirmation) ...[
                const Gap(12),
                OpcLabeledField(
                  label: s.phaseReason,
                  child: ApiLengthCounter(
                    controller: reason,
                    maxLength: 4000,
                    builder: (overLimit) => TextFormField(
                      key: const Key('phase-feedback'),
                      controller: reason,
                      minLines: 3,
                      maxLines: 6,
                      maxLength: 4000,
                      buildCounter: ApiLengthCounter.inputCounter,
                      decoration: InputDecoration(
                        errorText: overLimit ? ' ' : null,
                      ),
                      validator: (v) =>
                          (v ?? '').trim().isEmpty ? s.apiRequired : null,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(s.apiCancel),
          ),
          FilledButton(
            key: const Key('phase-confirm-dialog'),
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(context, reason.text.trim());
              }
            },
            child: Text(title),
          ),
        ],
      ),
    );
    final response = await Navigator.of(context).push(dialog);
    dialog.completed.then((_) => reason.dispose());
    if (response == null || !mounted) return;
    await _action(
      () => withdrawal
          ? _repo.withdrawMilestone(board, stage, stage.current!.id, response)
          : _repo.decideMilestone(
              board,
              stage,
              stage.current!.id,
              decision,
              response,
            ),
    );
  }

  Widget _submission(MilestoneSubmission sub) {
    final s = l10n(context);
    final decision = sub.decision;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${s.phaseVersion} ${sub.version}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (sub.data['agreement_version'] != null)
          Text('${s.apiTerms} · v${sub.data['agreement_version']}'),
        const Gap(8),
        Text(
          '${s.phaseArtifactVersion}: ${sub.artifactVersion}',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const Gap(8),
        ApiRichContent(app: widget.app, text: sub.summary),
        const Gap(12),
        Text(
          s.phaseInstructions,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const Gap(6),
        ApiRichContent(app: widget.app, text: sub.instructions),
        const Gap(8),
        Text(
          '${s.phaseSubmittedAt}: ${jst(sub.submittedAt)} · ${sub.author}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (sub.data['repository_url'] != null) ...[
          const Gap(8),
          SelectableText(
            '${sub.data['repository_url']}\n${sub.data['source_commit']}',
          ),
        ],
        if (!sub.filesAvailable) ...[
          const Gap(8),
          InfoNote(s.phaseUnavailable, warning: true),
        ],
        if (sub.files.isNotEmpty)
          ApiFileList(app: widget.app, files: sub.files),
        if (decision != null) ...[
          const Gap(12),
          InfoNote(
            '${decision['decision'] == 'confirmed' ? s.phaseEventConfirmed : s.phaseEventReturned}\n${decision['decided_name']} · ${jst(DateTime.parse(decision['decided_at'] as String))}${(decision['feedback'] as String).isEmpty ? '' : '\n${decision['feedback']}'}',
            warning: decision['decision'] != 'confirmed',
          ),
        ],
      ],
    );
  }

  Widget _stageCard(ProjectMilestone stage, ProjectMilestoneBoard board) {
    final s = l10n(context);
    final predecessors = board.stages
        .takeWhile((v) => v.id != stage.id)
        .every((v) => v.confirmationValid);
    final enabled = board.editable && !widget.app.busy;
    final pending = stage.recordedState == 'pending_confirmation';
    final requested = !_overview && widget.submissionId != null
        ? stage.submissions
              .where((s) => s.id == widget.submissionId)
              .firstOrNull
        : null;
    final shown = requested ?? stage.current;
    final historical =
        requested != null && requested.id != stage.currentSubmissionId;
    final missingSubmission =
        !_overview && widget.submissionId != null && requested == null;
    final canAct = enabled && !historical && !missingSubmission;
    return OpcCard(
      key: ValueKey('phase-${stage.key}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 6,
            children: [
              Text(
                phaseTitle(context, stage.key),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              StatusPill(
                phaseState(context, stage.state),
                key: ValueKey('phase-status-${stage.key}'),
                warning: stage.state == MilestoneState.revision,
              ),
            ],
          ),
          if (stage.planDate != null)
            Text(
              '${s.phasePlan}: ${requestDateValue(stage.planDate!)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          if (stage.startedAt != null)
            Text(
              '${s.phaseStartedAt}: ${jst(stage.startedAt!)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          if (stage.completedAt != null)
            Text(
              '${s.phaseConfirmedAt}: ${jst(stage.completedAt!)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          if (stage.onTime == true) ...[const Gap(8), InfoNote(s.phaseOnTime)],
          if (stage.state == MilestoneState.revision &&
              stage.current?.decision?['decision'] == 'confirmed') ...[
            const Gap(8),
            InfoNote(s.phaseStale, warning: true),
          ],
          if (historical) ...[
            const Gap(10),
            InfoNote(s.projectFocusVersionChanged),
          ],
          if (missingSubmission) ...[
            const Gap(10),
            InfoNote(s.projectFocusChanged),
          ],
          if (shown != null) ...[
            const Gap(16),
            SectionLabel(
              historical ? s.projectHistoryVersion : s.projectCurrentVersion,
            ),
            const Gap(8),
            _submission(shown),
          ] else ...[
            const Gap(10),
            Text(s.phaseNoHistory),
          ],
          const Gap(12),
          if (_provider && stage.state == MilestoneState.notStarted)
            PrimaryButton(
              key: ValueKey('phase-start-${stage.key}'),
              label: s.phaseStart,
              onPressed: canAct
                  ? () => _action(() => _repo.startMilestone(board, stage))
                  : null,
            ),
          if (_provider &&
              !pending &&
              [
                MilestoneState.inProgress,
                MilestoneState.revision,
              ].contains(stage.state)) ...[
            if (!predecessors) InfoNote(s.phasePreviousRequired),
            PrimaryButton(
              key: ValueKey('phase-submit-${stage.key}'),
              label: s.phaseSubmit,
              onPressed: canAct && predecessors
                  ? () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => ApiStageSubmissionPage(
                            app: widget.app,
                            board: board,
                            stage: stage,
                          ),
                        ),
                      );
                      if (mounted) await _load();
                    }
                  : null,
            ),
          ],
          if (_provider && pending && stage.current != null)
            PrimaryButton(
              key: ValueKey('phase-withdraw-${stage.key}'),
              label: s.phaseWithdraw,
              secondary: true,
              onPressed: canAct ? () => _decision(stage, 'withdraw') : null,
            ),
          if (!_provider &&
              stage.state == MilestoneState.pendingConfirmation &&
              stage.current != null) ...[
            PrimaryButton(
              key: ValueKey('phase-confirm-${stage.key}'),
              label: s.phaseConfirm,
              onPressed: canAct && stage.current!.filesAvailable
                  ? () => _decision(stage, 'confirmed')
                  : null,
            ),
            const Gap(8),
            PrimaryButton(
              key: ValueKey('phase-return-${stage.key}'),
              label: s.phaseReturn,
              secondary: true,
              onPressed: canAct
                  ? () => _decision(stage, 'revision_requested')
                  : null,
            ),
          ],
          if (stage.submissions.isNotEmpty) ...[
            const Gap(12),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(s.phaseHistory),
              children: [
                for (final sub in stage.submissions)
                  ExpansionTile(
                    key: ValueKey('phase-history-${sub.id}'),
                    initiallyExpanded:
                        !_overview && widget.submissionId == sub.id,
                    title: Text(
                      '${s.phaseVersion} ${sub.version} · ${sub.artifactVersion}',
                    ),
                    children: [_submission(sub), const Gap(16)],
                  ),
              ],
            ),
          ],
          if (stage.events.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(s.phaseTimeline),
              children: [
                for (final event in stage.events)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          phaseEvent(context, event.kind),
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        if (stage.submissions.any(
                          (sub) => sub.id == event.data['submission_id'],
                        ))
                          Text(
                            '${s.phaseVersion} ${stage.submissions.firstWhere((sub) => sub.id == event.data['submission_id']).version}',
                          ),
                        Text(
                          '${event.author} · ${event.role == 'customer' ? s.phaseCustomer : s.phaseProvider} · ${jst(event.occurredAt)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (event.reason.isNotEmpty)
                          ApiRichContent(app: widget.app, text: event.reason),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.app,
    builder: (context, _) {
      final s = l10n(context), board = _board;
      final focusedStage = !_overview
          ? board?.stages
                .where(
                  (stage) =>
                      stage.key == widget.stageKey ||
                      stage.submissions.any((s) => s.id == widget.submissionId),
                )
                .firstOrNull
          : null;
      final focusedChange = !_overview
          ? board?.changes
                .where((change) => change.id == widget.changeId)
                .firstOrNull
          : null;
      final hasFocus =
          !_overview &&
          (widget.stageKey != null ||
              widget.submissionId != null ||
              widget.changeId != null);
      final missingFocus =
          board != null &&
          hasFocus &&
          ((widget.changeId != null && focusedChange == null) ||
              (widget.stageKey != null && focusedStage == null) ||
              (widget.submissionId != null &&
                  (focusedStage == null ||
                      !focusedStage.submissions.any(
                        (submission) => submission.id == widget.submissionId,
                      ))));
      return OpcPage(
        title: focusedStage != null && !missingFocus
            ? phaseTitle(context, focusedStage.key)
            : s.phaseTitle,
        actions: [
          IconButton(
            tooltip: s.apiRefresh,
            onPressed: _reading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
        child: _reading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? Column(
                children: [
                  if (hasFocus) ...[
                    PrimaryButton(
                      key: const Key('phase-back-overview'),
                      label: s.projectBackOverview,
                      secondary: true,
                      onPressed: () => setState(() => _overview = true),
                    ),
                    const Gap(12),
                  ],
                  if (missingFocus) ...[
                    InfoNote(s.projectFocusChanged),
                    const Gap(12),
                  ],
                  InfoNote(apiError(context, _error!), warning: true),
                  const Gap(12),
                  PrimaryButton(label: s.apiRetry, onPressed: _load),
                ],
              )
            : board == null
            ? const SizedBox()
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (hasFocus) ...[
                    PrimaryButton(
                      key: const Key('phase-back-overview'),
                      label: s.projectBackOverview,
                      secondary: true,
                      onPressed: () => setState(() => _overview = true),
                    ),
                    const Gap(12),
                  ],
                  if (missingFocus)
                    InfoNote(s.projectFocusChanged)
                  else if (board.legacy)
                    InfoNote(s.phaseLegacy)
                  else ...[
                    if (!hasFocus) ...[
                      Text(
                        '${board.stages.where((v) => v.confirmationValid).length} / 4 · ${s.phaseConfirmedCount}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const Gap(12),
                      InfoNote(s.phaseFlowHint),
                      const Gap(12),
                      InfoNote(
                        !board.editable
                            ? s.phaseReadOnly
                            : board.canSubmitFinal
                            ? s.phaseFinalReady
                            : board.pendingChange != null
                            ? s.phaseChangePending
                            : s.phaseFinalBlocked,
                        warning: board.editable && !board.canSubmitFinal,
                      ),
                      const Gap(16),
                      if (_provider &&
                          board.editable &&
                          board.stages.any(
                            (v) => v.recordedState == 'completed',
                          )) ...[
                        PrimaryButton(
                          key: const Key('phase-propose-change'),
                          label: s.phaseProposeChange,
                          secondary: true,
                          onPressed: widget.app.busy
                              ? null
                              : () => _changeDialog(board),
                        ),
                        const Gap(12),
                      ],
                    ],
                    for (final change
                        in focusedChange != null
                            ? [focusedChange]
                            : focusedStage != null
                            ? <MilestoneChange>[]
                            : board.changes) ...[
                      _changeCard(board, change),
                      const Gap(12),
                    ],
                    for (final stage
                        in focusedChange != null
                            ? <ProjectMilestone>[]
                            : focusedStage != null
                            ? [focusedStage]
                            : board.stages) ...[
                      _stageCard(stage, board),
                      const Gap(16),
                    ],
                  ],
                ],
              ),
      );
    },
  );
}

class ApiStageSubmissionPage extends StatefulWidget {
  const ApiStageSubmissionPage({
    super.key,
    required this.app,
    required this.board,
    required this.stage,
  });
  final AppController app;
  final ProjectMilestoneBoard board;
  final ProjectMilestone stage;
  @override
  State<ApiStageSubmissionPage> createState() => _ApiStageSubmissionPageState();
}

class _ApiStageSubmissionPageState extends State<ApiStageSubmissionPage> {
  final _form = GlobalKey<FormState>();
  final _version = TextEditingController(),
      _summary = TextEditingController(),
      _instructions = TextEditingController(),
      _url = TextEditingController(),
      _commit = TextEditingController();
  final _files = <RemoteFile>[];
  @override
  void dispose() {
    for (final c in [_version, _summary, _instructions, _url, _commit]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final ok = await apiAction(context, widget.app, () async {
      for (var i = 0; i < _files.length; i++) {
        final fresh = await remote(widget.app).fileMetadata(_files[i].id);
        if (!fresh.isReady) {
          throw const RepositoryException(
            'file_not_ready',
            'Stage files require safety review',
          );
        }
        _files[i] = fresh;
      }
      await (widget.app.repository as ProjectMilestoneRepository)
          .submitMilestone(widget.board, widget.stage, {
            'artifact_version': _version.text.trim(),
            'summary': _summary.text.trim(),
            'instructions': _instructions.text.trim(),
            'file_ids': _files.map((f) => f.id).toList(),
            'repository_url': _url.text.trim().isEmpty
                ? null
                : _url.text.trim(),
            'source_commit': _commit.text.trim().isEmpty
                ? null
                : _commit.text.trim(),
          });
    });
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.app,
    builder: (context, _) {
      final s = l10n(context);
      String? required(String? value) =>
          (value ?? '').trim().isEmpty ? s.apiRequired : null;
      return OpcPage(
        title: phaseTitle(context, widget.stage.key),
        bottom: PrimaryButton(
          key: const Key('phase-submit-confirm'),
          label: s.phaseSubmit,
          onPressed: widget.app.busy ? null : _submit,
        ),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InfoNote(s.phaseDecisionWarning),
              const Gap(16),
              OpcLabeledField(
                label: s.phaseArtifactVersion,
                child: ApiLengthCounter(
                  controller: _version,
                  maxLength: 200,
                  enabled: !widget.app.busy,
                  builder: (overLimit) => TextFormField(
                    key: const Key('phase-artifact-version'),
                    controller: _version,
                    maxLength: 200,
                    buildCounter: ApiLengthCounter.inputCounter,
                    decoration: InputDecoration(
                      errorText: overLimit ? ' ' : null,
                    ),
                    validator: required,
                    enabled: !widget.app.busy,
                  ),
                ),
              ),
              const Gap(12),
              OpcLabeledField(
                label: s.phaseSummary,
                child: ApiLengthCounter(
                  controller: _summary,
                  maxLength: 4000,
                  enabled: !widget.app.busy,
                  builder: (overLimit) => TextFormField(
                    key: const Key('phase-summary'),
                    controller: _summary,
                    minLines: 4,
                    maxLines: 8,
                    maxLength: 4000,
                    buildCounter: ApiLengthCounter.inputCounter,
                    decoration: InputDecoration(
                      errorText: overLimit ? ' ' : null,
                    ),
                    validator: required,
                    enabled: !widget.app.busy,
                  ),
                ),
              ),
              const Gap(12),
              OpcLabeledField(
                label: s.phaseInstructions,
                child: ApiLengthCounter(
                  controller: _instructions,
                  maxLength: 4000,
                  enabled: !widget.app.busy,
                  builder: (overLimit) => TextFormField(
                    key: const Key('phase-instructions'),
                    controller: _instructions,
                    minLines: 3,
                    maxLines: 6,
                    maxLength: 4000,
                    buildCounter: ApiLengthCounter.inputCounter,
                    decoration: InputDecoration(
                      errorText: overLimit ? ' ' : null,
                    ),
                    validator: required,
                    enabled: !widget.app.busy,
                  ),
                ),
              ),
              const Gap(12),
              OpcLabeledField(
                label: s.phaseRepository,
                child: TextFormField(
                  controller: _url,
                  enabled: !widget.app.busy,
                  validator: (value) {
                    final clean = (value ?? '').trim();
                    if (clean.isEmpty) {
                      return _commit.text.trim().isEmpty ? null : s.apiRequired;
                    }
                    final uri = Uri.tryParse(clean);
                    return uri != null &&
                            uri.scheme == 'https' &&
                            uri.host.isNotEmpty &&
                            uri.userInfo.isEmpty &&
                            !uri.hasFragment
                        ? null
                        : s.apiRequired;
                  },
                ),
              ),
              const Gap(12),
              OpcLabeledField(
                label: s.phaseCommit,
                child: TextFormField(
                  controller: _commit,
                  enabled: !widget.app.busy,
                  validator: (value) {
                    final clean = (value ?? '').trim();
                    return _url.text.trim().isEmpty && clean.isEmpty ||
                            RegExp(
                              r'^([a-f0-9]{40}|[a-f0-9]{64})$',
                            ).hasMatch(clean)
                        ? null
                        : s.apiRequired;
                  },
                ),
              ),
              const Gap(16),
              InfoNote(s.phaseFilesReady),
              ApiFileList(
                app: widget.app,
                files: _files,
                onRemove: (file) => setState(() => _files.remove(file)),
              ),
              const Gap(12),
              PrimaryButton(
                label: s.apiPickFile,
                icon: Icons.attach_file,
                secondary: true,
                onPressed: widget.app.busy || _files.length >= 20
                    ? null
                    : () async {
                        final value = await pickAndUpload(context, widget.app);
                        if (value != null &&
                            mounted &&
                            !_files.any((f) => f.id == value.id)) {
                          setState(() => _files.add(value));
                        }
                      },
              ),
            ],
          ),
        ),
      );
    },
  );
}
