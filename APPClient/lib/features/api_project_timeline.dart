import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/strings.dart';
import 'api_workbench_widgets.dart';

String timelineEventLabel(BuildContext context, String eventType) {
  final s = l10n(context);
  return switch (eventType) {
    'request_submitted' => s.timelineRequestSubmitted,
    'request_revised' => s.timelineRequestRevised,
    'review_compliance' => s.timelineReviewCompliance,
    'review_technical' => s.timelineReviewTechnical,
    'request_published' => s.timelineRequestPublished,
    'request_unpublished' => s.timelineRequestUnpublished,
    'claim_proposed' => s.timelineClaimProposed,
    'agreement_confirmed' => s.timelineAgreementConfirmed,
    'engagement_claimed' => s.timelineEngagementClaimed,
    'engagement_recorded' => s.timelineEngagementRecorded,
    'engagement_reassigned' => s.timelineEngagementReassigned,
    'agreement_revised' => s.timelineAgreementRevised,
    'stage_started' => s.timelineStageStarted,
    'stage_submitted' => s.timelineStageSubmitted,
    'stage_withdrawn' => s.timelineStageWithdrawn,
    'stage_confirmed' => s.timelineStageConfirmed,
    'stage_revision_requested' => s.timelineStageRevisionRequested,
    'stage_reopened' => s.timelineStageReopened,
    'stage_change_proposed' => s.timelineStageChangeProposed,
    'stage_change_decided' => s.timelineStageChangeDecided,
    'schedule_revised' => s.timelineScheduleRevised,
    'delivery_submitted' => s.timelineDeliverySubmitted,
    'delivery_reviewed' => s.timelineDeliveryReviewed,
    'delivery_published' => s.timelineDeliveryPublished,
    'delivery_withdrawn' => s.timelineDeliveryWithdrawn,
    'acceptance_decided' => s.timelineAcceptanceDecided,
    'engagement_cancelled' => s.timelineEngagementCancelled,
    _ => s.timelineUnknownEvent,
  };
}

/// `summary` is a decision code scoped to an event, never arbitrary UI text.
String? timelineSummaryLabel(
  BuildContext context,
  String eventType,
  String? summary,
) {
  if (summary == null) return null;
  final s = l10n(context);
  return switch ((eventType, summary)) {
    (
      'review_compliance' || 'review_technical' || 'delivery_reviewed',
      'approved',
    ) =>
      s.timelineDecisionApproved,
    ('review_compliance' || 'review_technical', 'needs_info') =>
      s.timelineDecisionNeedsInfo,
    (
      'review_compliance' || 'review_technical' || 'delivery_reviewed',
      'rejected',
    ) =>
      s.timelineDecisionRejected,
    ('delivery_reviewed', 'changes_requested') =>
      s.timelineDecisionChangesRequested,
    ('acceptance_decided', 'accepted') => s.timelineDecisionAccepted,
    ('acceptance_decided', 'revision_requested') =>
      s.timelineDecisionRevisionRequested,
    ('stage_change_decided', 'approved') => s.timelineDecisionChangeApproved,
    ('stage_change_decided', 'rejected') => s.timelineDecisionChangeRejected,
    _ => s.timelineUnknownDecision,
  };
}

class TimelineEventCard extends StatelessWidget {
  const TimelineEventCard({super.key, required this.event});
  final WorkbenchTimelineEvent event;

  @override
  Widget build(BuildContext context) {
    final s = l10n(context);
    final summary = timelineSummaryLabel(
      context,
      event.eventType,
      event.summary,
    );
    final role = workbenchRoleLabel(context, event.actorRole);
    final name = event.actorName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          timelineEventLabel(context, event.eventType),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const Gap(4),
        Text(
          workbenchTimeLabel(context, event.occurredAt),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (event.actorRole != null || name != null) ...[
          const Gap(4),
          Text(name == null || name.trim().isEmpty ? role : '$role · $name'),
        ],
        if (event.stageKey != null ||
            (event.version != null && event.version! > 0)) ...[
          const Gap(6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (event.stageKey != null)
                StatusPill(workbenchStageLabel(context, event.stageKey)),
              if (event.version != null && event.version! > 0)
                StatusPill(s.wbVersion(event.version!)),
            ],
          ),
        ],
        if (summary != null) ...[const Gap(6), Text(summary)],
      ],
    );
  }
}

/// Lazy project history with replacing pages, independent of the full account
/// refresh. Late results are rejected after a project or session change.
class ApiProjectTimeline extends StatefulWidget {
  const ApiProjectTimeline({
    super.key,
    required this.repository,
    required this.engagementId,
    this.app,
    this.refreshKey,
    this.initiallyExpanded = false,
    this.pageSize = 10,
  }) : assert(pageSize >= 1 && pageSize <= 100);

  final WorkbenchRepository repository;
  final String engagementId;
  final AppController? app;
  final Object? refreshKey;
  final bool initiallyExpanded;
  final int pageSize;

  @override
  State<ApiProjectTimeline> createState() => _ApiProjectTimelineState();
}

class _ApiProjectTimelineState extends State<ApiProjectTimeline> {
  WorkbenchTimelinePage? _page;
  Object? _error;
  Object? _session;
  bool _loading = false;
  late bool _expanded;
  int _epoch = 0;
  int _offset = 0;

  Object? _currentSession() {
    final repository = widget.repository;
    final UserSession? session;
    if (repository is RemoteOpcRepository) {
      session = (repository as RemoteOpcRepository).session;
    } else {
      session = widget.app?.repository.session;
    }
    // Detail refreshes may clone UserSession. Compare account and authorization
    // identity; the repository's API epoch separately rejects stale re-login.
    return session == null
        ? null
        : (session.id, session.role, session.active, session.authorized);
  }

  bool get _requiresSession =>
      widget.repository is RemoteOpcRepository || widget.app != null;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
    _session = _currentSession();
    widget.app?.addListener(_onAppChanged);
    if (_expanded) _load(0);
  }

  @override
  void didUpdateWidget(covariant ApiProjectTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.app != widget.app) {
      oldWidget.app?.removeListener(_onAppChanged);
      widget.app?.addListener(_onAppChanged);
    }
    final changedProject =
        oldWidget.repository != widget.repository ||
        oldWidget.engagementId != widget.engagementId;
    if (changedProject ||
        oldWidget.refreshKey != widget.refreshKey ||
        oldWidget.app != widget.app ||
        oldWidget.pageSize != widget.pageSize ||
        _session != _currentSession()) {
      final offset = changedProject ? 0 : _offset;
      _reset();
      if (_expanded) _load(offset);
    }
  }

  void _reset() {
    _epoch++;
    _offset = 0;
    _page = null;
    _error = null;
    _loading = false;
    _session = _currentSession();
  }

  void _onAppChanged() {
    if (_session == _currentSession()) return;
    setState(_reset);
    if (_expanded) _load(0);
  }

  bool _valid(int epoch, Object? session) =>
      mounted && epoch == _epoch && session == _currentSession();

  Future<void> _load(int offset) async {
    final epoch = ++_epoch;
    final session = _currentSession();
    setState(() {
      _session = session;
      _offset = offset;
      _page = null;
      _error = null;
      _loading = !_requiresSession || session != null;
    });
    if (!_loading) return;
    try {
      final page = await widget.repository.engagementTimeline(
        widget.engagementId,
        limit: widget.pageSize,
        offset: offset,
      );
      if (!_valid(epoch, session)) {
        if (mounted && epoch == _epoch) setState(_reset);
        return;
      }
      setState(() {
        _page = page;
        _loading = false;
      });
    } catch (error) {
      if (error is RepositoryException &&
          (error.code == 'unauthenticated' ||
              error.code == 'session_changed')) {
        widget.app?.syncSession();
      }
      if (!_valid(epoch, session)) {
        if (mounted && epoch == _epoch) setState(_reset);
        return;
      }
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _epoch++;
    widget.app?.removeListener(_onAppChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = l10n(context);
    final validSession =
        _session == _currentSession() &&
        (!_requiresSession || _session != null);
    final page = validSession ? _page : null;
    final error = validSession ? _error : null;
    return OpcCard(
      key: const Key('project-timeline'),
      padding: EdgeInsets.zero,
      child: ExpansionTile(
        title: Text(s.projectRecords),
        initiallyExpanded: widget.initiallyExpanded,
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        onExpansionChanged: (expanded) {
          _expanded = expanded;
          if (expanded && _page == null && !_loading) _load(_offset);
        },
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!validSession)
                InfoNote(s.errorSessionChanged, warning: true)
              else if (_loading)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: CircularProgressIndicator(
                      semanticsLabel: s.apiRefresh,
                    ),
                  ),
                )
              else if (error != null) ...[
                InfoNote(
                  error is RepositoryException
                      ? repositoryError(context, error)
                      : s.timelineUnavailable,
                  warning: true,
                ),
                const Gap(12),
                PrimaryButton(
                  key: const Key('timeline-retry'),
                  label: s.timelineRetry,
                  onPressed: () => _load(_offset),
                  secondary: true,
                ),
              ] else if (page != null) ...[
                if (page.items.isEmpty) Text(s.timelineEmpty),
                for (var i = 0; i < page.items.length; i++) ...[
                  if (i > 0) const Divider(height: 24),
                  TimelineEventCard(
                    key: ValueKey(page.items[i].eventId),
                    event: page.items[i],
                  ),
                ],
                if (page.items.isNotEmpty) ...[
                  const Gap(12),
                  Text(
                    s.timelinePage(
                      page.offset + 1,
                      page.offset + page.items.length,
                      page.total,
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
              if (validSession &&
                  !_loading &&
                  (_offset > 0 || page?.hasMore == true)) ...[
                const Gap(12),
                AdaptiveActions(
                  children: [
                    if (_offset > 0)
                      PrimaryButton(
                        key: const Key('timeline-previous'),
                        label: s.wbPrevious,
                        onPressed: () => _load(
                          (_offset - widget.pageSize).clamp(0, _offset),
                        ),
                        secondary: true,
                      ),
                    if (page?.hasMore == true)
                      PrimaryButton(
                        key: const Key('timeline-more'),
                        label: s.projectLoadMore,
                        onPressed: () => _load(page!.offset + page.limit),
                        secondary: true,
                      ),
                  ],
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
