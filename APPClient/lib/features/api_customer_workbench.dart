import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/customer_overview.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/strings.dart';
import 'api_flow_charts.dart';
import 'api_milestone_page.dart' show phaseTitle;
import 'api_workbench_widgets.dart';
import 'api_workspace.dart' show apiError, jst;

/// Server-scoped queues never infer pending work from a partially loaded list.
/// Projects and messages keep the existing account snapshot; no per-project
/// milestone/timeline reads are made here.
class ApiCustomerWorkbench extends StatefulWidget {
  const ApiCustomerWorkbench({
    super.key,
    required this.app,
    required this.overview,
    required this.onTask,
    required this.onOpen,
    required this.onNewRequest,
    required this.onFilter,
    required this.onMessages,
    required this.onNotifications,
    required this.unreadNotifications,
  });
  final AppController app;
  final CustomerOverview overview;
  final Future<void> Function(WorkbenchTask) onTask;
  final Future<void> Function(WorkItem, bool messages) onOpen;
  final VoidCallback onNewRequest;
  final ValueChanged<CustomerRequestFilter> onFilter;
  final VoidCallback onMessages;
  final VoidCallback onNotifications;
  final int unreadNotifications;
  @override
  State<ApiCustomerWorkbench> createState() => ApiCustomerWorkbenchState();
}

class ApiCustomerWorkbenchState extends State<ApiCustomerWorkbench> {
  WorkbenchTaskPage? _mine;
  WorkbenchTaskPage? _waiting;
  Object? _error;
  bool _loading = true;
  int _generation = 0;
  int _mineOffset = 0;
  int _waitingOffset = 0;
  String _waitingRole = 'provider';
  bool _roleChosen = false;
  late final _accountId = widget.app.repository.session?.id;
  late final _accountRole = widget.app.repository.session?.role;
  WorkbenchRepository get _repository =>
      widget.app.repository as WorkbenchRepository;
  bool get _sameAccount =>
      _accountId != null &&
      _accountId == widget.app.repository.session?.id &&
      _accountRole == widget.app.repository.session?.role;

  @override
  void initState() {
    super.initState();
    widget.app.addListener(_sessionChanged);
    refresh();
  }

  @override
  void dispose() {
    ++_generation;
    widget.app.removeListener(_sessionChanged);
    super.dispose();
  }

  void _sessionChanged() {
    if (_sameAccount || !mounted) return;
    ++_generation;
    setState(() {
      _mine = null;
      _waiting = null;
      _loading = false;
      _error = const RepositoryException('unauthenticated', 'Session changed');
    });
  }

  Future<void> refresh() async {
    if (!_sameAccount) return;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _mine = null;
      _waiting = null;
      _error = null;
    });
    try {
      var mine = await _repository.workbenchTasks(
        responsibleRole: 'customer',
        limit: 5,
        offset: _mineOffset,
      );
      if (!mounted || generation != _generation || !_sameAccount) return;
      // A completed task may remove the last page. Return to a valid page
      // rather than leaving an empty page with an obsolete offset.
      if (mine.items.isEmpty && _mineOffset > 0) {
        _mineOffset = 0;
        mine = await _repository.workbenchTasks(
          responsibleRole: 'customer',
          limit: 5,
        );
      }
      if (!mounted || generation != _generation || !_sameAccount) return;
      if (!_roleChosen &&
          _waitingRole != 'admin' &&
          mine.counts.provider == 0 &&
          mine.counts.admin > 0) {
        _waitingRole = 'admin';
        _waitingOffset = 0;
      }
      var waiting = await _repository.workbenchTasks(
        responsibleRole: _waitingRole,
        limit: 5,
        offset: _waitingOffset,
      );
      if (!mounted || generation != _generation || !_sameAccount) return;
      if (waiting.items.isEmpty && _waitingOffset > 0) {
        _waitingOffset = 0;
        waiting = await _repository.workbenchTasks(
          responsibleRole: _waitingRole,
          limit: 5,
        );
      }
      if (!mounted || generation != _generation || !_sameAccount) return;
      setState(() {
        _mine = mine;
        _waiting = waiting;
      });
    } catch (error) {
      if (!mounted || generation != _generation || !_sameAccount) return;
      setState(() => _error = error);
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
        if (widget.app.repository.session == null) widget.app.syncSession();
      }
    }
  }

  Future<void> _openTask(WorkbenchTask task) async {
    if (!_sameAccount || widget.app.busy) return;
    await widget.onTask(task);
    // The workspace owns the return refresh. This page never submits commands
    // using task fields and does not independently re-fetch every project.
  }

  @override
  Widget build(BuildContext context) {
    final s = l10n(context);
    final c = AppColors.of(context);
    final fc = FlowChartColors.of(context);
    final mine = _mine;
    final waiting = _waiting;
    return Column(
      key: const Key('customer-workbench'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OpcCard(
          color: c.hero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                s.homeGreeting(widget.app.repository.session?.name ?? ''),
                style: TextStyle(color: c.heroMuted),
              ),
              const Gap(8),
              Text(
                s.wbHomeTitle,
                style: Theme.of(
                  context,
                ).textTheme.headlineSmall?.copyWith(color: c.heroText),
              ),
              const Gap(6),
              Text(
                s.homeSummary(
                  widget.overview.items.length,
                  widget.overview.projects.length,
                ),
                style: TextStyle(color: c.heroMuted),
              ),
              const Gap(16),
              PrimaryButton(
                key: const Key('home-new-request'),
                label: widget.app.repository.draft == null
                    ? s.apiNewRequest
                    : s.homeDraft,
                icon: Icons.add,
                onPressed: widget.onNewRequest,
              ),
            ],
          ),
        ),
        if (widget.unreadNotifications > 0) ...[
          const Gap(8),
          TextButton.icon(
            onPressed: widget.onNotifications,
            icon: const Icon(Icons.notifications_active_outlined),
            label: Text(s.homeUnread(widget.unreadNotifications)),
          ),
        ],
        const Gap(16),
        OpcCard(
          key: const Key('customer-analytics-card'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionLabel(s.flowDashboardTitle),
              if (mine != null) ...[
                const Gap(12),
                OpcStackedBarChart(
                  key: const Key('customer-responsibility-chart'),
                  title: s.flowResponsibilityTitle,
                  segments: [
                    OpcFlowSegment(
                      label: s.wbMyTasks,
                      count: mine.counts.customer,
                      color: fc.teal,
                    ),
                    OpcFlowSegment(
                      label: s.wbWaitingProvider,
                      count: mine.counts.provider,
                      color: fc.amber,
                    ),
                    OpcFlowSegment(
                      label: s.wbWaitingAdmin,
                      count: mine.counts.admin,
                      color: fc.blue,
                    ),
                  ],
                ),
                const Gap(16),
                Divider(height: 1, color: c.border),
              ],
              const Gap(14),
              OpcPipelineBarChart(
                key: const Key('customer-pipeline-chart'),
                title: s.flowPipelineTitle,
                hint: s.flowPipelineTapHint,
                rows: [
                  OpcPipelineRow(
                    keyName: 'home-stat-${CustomerRequestFilter.reviewing.name}',
                    label: s.homeReviewing,
                    count: widget.overview
                        .filtered(CustomerRequestFilter.reviewing)
                        .length,
                    color: fc.blue,
                    icon: Icons.fact_check_outlined,
                    onTap: () => widget.onFilter(CustomerRequestFilter.reviewing),
                  ),
                  OpcPipelineRow(
                    keyName:
                        'home-stat-${CustomerRequestFilter.waitingClaim.name}',
                    label: s.flowWaitingClaim,
                    count: widget.overview
                        .filtered(CustomerRequestFilter.waitingClaim)
                        .length,
                    color: fc.purple,
                    icon: Icons.campaign_outlined,
                    onTap: () =>
                        widget.onFilter(CustomerRequestFilter.waitingClaim),
                  ),
                  OpcPipelineRow(
                    keyName: 'home-stat-${CustomerRequestFilter.active.name}',
                    label: s.homeActive,
                    count: widget.overview
                        .filtered(CustomerRequestFilter.active)
                        .length,
                    color: fc.teal,
                    icon: Icons.work_outline,
                    onTap: () => widget.onFilter(CustomerRequestFilter.active),
                  ),
                  OpcPipelineRow(
                    keyName: 'home-stat-${CustomerRequestFilter.acceptance.name}',
                    label: s.homeAcceptance,
                    count: widget.overview
                        .filtered(CustomerRequestFilter.acceptance)
                        .length,
                    color: fc.amber,
                    icon: Icons.task_alt,
                    onTap: () =>
                        widget.onFilter(CustomerRequestFilter.acceptance),
                  ),
                  OpcPipelineRow(
                    keyName: 'home-stat-${CustomerRequestFilter.completed.name}',
                    label: s.homeCompleted,
                    count: widget.overview
                        .filtered(CustomerRequestFilter.completed)
                        .length,
                    color: fc.green,
                    icon: Icons.verified_outlined,
                    onTap: () => widget.onFilter(CustomerRequestFilter.completed),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Gap(20),
        if (_loading) const LinearProgressIndicator(),
        if (_error != null) ...[
          InfoNote(apiError(context, _error!), warning: true),
          PrimaryButton(
            key: const Key('workbench-retry'),
            label: s.apiRetry,
            onPressed: _sameAccount ? refresh : null,
          ),
        ],
        if (mine != null && waiting != null) ...[
          SectionLabel('${s.wbMyTasks} · ${mine.counts.customer}'),
          const Gap(10),
          if (mine.items.isEmpty) InfoNote(s.wbNoTasks),
          for (final task in mine.items) ...[
            WorkbenchTaskCard(task: task, onTap: () => _openTask(task)),
            const Gap(10),
          ],
          _pagination(mine, false),
          const Gap(20),
          SectionLabel(
            '${s.wbWaiting} · ${mine.counts.admin + mine.counts.provider}',
          ),
          const Gap(8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final role in ['provider', 'admin'])
                Semantics(
                  key: ValueKey('workbench-wait-$role'),
                  selected: _waitingRole == role,
                  inMutuallyExclusiveGroup: true,
                  // Chip labels inherit a forced single line and fade. A
                  // naturally sized button keeps the role and count readable.
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      visualDensity: VisualDensity.standard,
                      textStyle: Theme.of(context).textTheme.labelLarge,
                      foregroundColor: _waitingRole == role
                          ? c.primary
                          : c.text,
                      backgroundColor: _waitingRole == role ? c.soft : null,
                      side: BorderSide(
                        color: _waitingRole == role ? c.primary : c.border,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _loading
                        ? null
                        : () {
                            setState(() {
                              _waitingRole = role;
                              _roleChosen = true;
                              _waitingOffset = 0;
                            });
                            refresh();
                          },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_waitingRole == role) ...[
                          const ExcludeSemantics(
                            child: Icon(Icons.check, size: 18),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Flexible(
                          child: Text(
                            '${role == 'provider' ? s.wbWaitingProvider : s.wbWaitingAdmin} · '
                            '${role == 'provider' ? mine.counts.provider : mine.counts.admin}',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const Gap(10),
          if (waiting.items.isEmpty) InfoNote(s.wbNoWaiting),
          for (final task in waiting.items) ...[
            WorkbenchTaskCard(task: task, onTap: () => _openTask(task)),
            const Gap(10),
          ],
          _pagination(waiting, true),
        ],
        const Gap(20),
        SectionLabel(s.homeProjects),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(
            onPressed: () => widget.onFilter(CustomerRequestFilter.projects),
            child: Text(s.homeAll),
          ),
        ),
        if (widget.overview.projects.isEmpty) InfoNote(s.homeNoProjects),
        for (final item in widget.overview.projects.take(3)) ...[
          _project(item),
          const Gap(12),
        ],
        const Gap(16),
        SectionLabel(s.homeReviews),
        if (widget.overview.reviews.isEmpty) InfoNote(s.homeNoReviews),
        for (final item in widget.overview.reviews.take(2)) ...[
          OpcCard(
            onTap: () => widget.onOpen(item, false),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  item.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const Gap(8),
                Text(item.question ?? s.homeReviewHelp),
              ],
            ),
          ),
          const Gap(10),
        ],
        const Gap(16),
        SectionLabel(s.homeFeedback),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(
            onPressed: widget.onMessages,
            child: Text(s.homeAll),
          ),
        ),
        if (widget.overview.feedback.isEmpty) InfoNote(s.homeNoFeedback),
        for (final feedback in widget.overview.feedback.take(3)) ...[
          OpcCard(
            onTap: () => widget.onOpen(feedback.item, true),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  feedback.item.title,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Text(feedback.message.author),
                const Gap(8),
                Text(feedback.message.text),
                const Gap(8),
                Text(
                  jst(feedback.message.sentAt),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const Gap(10),
        ],
      ],
    );
  }

  Widget _pagination(WorkbenchTaskPage page, bool waiting) {
    if (page.offset == 0 && !page.hasMore) return const SizedBox.shrink();
    final s = l10n(context);
    return Column(
      children: [
        Text(
          '${page.offset + (page.items.isEmpty ? 0 : 1)}–'
          '${page.offset + page.items.length} / ${page.total}',
        ),
        AdaptiveActions(
          children: [
            PrimaryButton(
              key: Key(waiting ? 'workbench-wait-prev' : 'workbench-mine-prev'),
              label: s.wbPrevious,
              secondary: true,
              onPressed: page.offset == 0 || _loading
                  ? null
                  : () {
                      if (waiting) {
                        _waitingOffset = (page.offset - page.limit).clamp(
                          0,
                          page.total,
                        );
                      } else {
                        _mineOffset = (page.offset - page.limit).clamp(
                          0,
                          page.total,
                        );
                      }
                      refresh();
                    },
            ),
            PrimaryButton(
              key: Key(waiting ? 'workbench-wait-next' : 'workbench-mine-next'),
              label: s.wbLoadMore,
              secondary: true,
              onPressed: !page.hasMore || _loading
                  ? null
                  : () {
                      if (waiting) {
                        _waitingOffset = page.offset + page.limit;
                      } else {
                        _mineOffset = page.offset + page.limit;
                      }
                      refresh();
                    },
            ),
          ],
        ),
      ],
    );
  }

  Widget _project(WorkItem item) {
    final s = l10n(context);
    final tasks = [...?_mine?.items, ...?_waiting?.items];
    final task = tasks
        .where(
          (row) =>
              row.requestId == item.id && row.engagementId == item.engagementId,
        )
        .firstOrNull;
    final count = task?.confirmedCount;
    final known = count != null && count >= 0 && count <= 4;
    const stageKeys = ['prototype', 'first_test', 'integration', 'launch_test'];
    final confirmedKeys = task?.confirmedStageKeys;
    final showStages =
        confirmedKeys != null &&
        confirmedKeys.toSet().length == confirmedKeys.length &&
        confirmedKeys.every(stageKeys.contains) &&
        (count == null || count == confirmedKeys.length);
    return OpcCard(
      key: ValueKey('home-project-${item.id}'),
      onTap: () => widget.onOpen(item, false),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            item.publicCode ?? '',
            style: Theme.of(context).textTheme.labelSmall,
          ),
          Text(item.title, style: Theme.of(context).textTheme.titleMedium),
          const Gap(12),
          if (task != null) Text(workbenchKindLabel(context, task.kind)),
          Text(
            known
                ? s.wbConfirmedCount(count)
                : showStages
                ? s.wbConfirmedCount(confirmedKeys.length)
                : s.wbProgressUnknown,
          ),
          if (showStages) ...[
            const Gap(8),
            for (final key in stageKeys)
              MergeSemantics(
                child: Semantics(
                  label: confirmedKeys.contains(key)
                      ? s.wbStageConfirmed
                      : s.wbStageUnconfirmed,
                  child: Row(
                    key: ValueKey('home-stage-${item.id}-$key'),
                    children: [
                      Icon(
                        confirmedKeys.contains(key)
                            ? Icons.check_circle_outline
                            : Icons.radio_button_unchecked,
                        size: 18,
                        color: AppColors.of(context).primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(phaseTitle(context, key))),
                    ],
                  ),
                ),
              ),
          ],
          const Gap(8),
          Text(
            s.apiDetails,
            style: TextStyle(color: AppColors.of(context).primary),
          ),
        ],
      ),
    );
  }
}
