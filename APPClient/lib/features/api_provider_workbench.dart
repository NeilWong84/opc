import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../data/provider_overview.dart';
import '../data/repository.dart';
import '../l10n/strings.dart';
import 'api_flow_charts.dart';
import 'api_milestone_page.dart' show phaseTitle;
import 'api_workbench_widgets.dart';
import 'api_workspace.dart' show apiError;

/// Real server-scoped workbench for internally authorized providers.
/// Displays responsibility distribution charts, pipeline metrics, and paginated
/// "My Tasks" (claim, agreement, stages, changes, final delivery) vs
/// "Waiting on Customer / Admin" queues from GET /mobile/workbench/tasks.
class ApiProviderWorkbench extends StatefulWidget {
  const ApiProviderWorkbench({
    super.key,
    required this.app,
    required this.overview,
    required this.hallCount,
    required this.onHall,
    required this.onFilter,
    required this.onTask,
    required this.onOpen,
    required this.statusText,
    required this.onNotifications,
    required this.unreadNotifications,
  });

  final AppController app;
  final ProviderOverview overview;
  final int hallCount;
  final VoidCallback onHall;
  final ValueChanged<ProviderProjectFilter> onFilter;
  final Future<void> Function(WorkbenchTask) onTask;
  final ValueChanged<WorkItem> onOpen;
  final String Function(WorkItem) statusText;
  final VoidCallback onNotifications;
  final int unreadNotifications;

  @override
  State<ApiProviderWorkbench> createState() => ApiProviderWorkbenchState();
}

class ApiProviderWorkbenchState extends State<ApiProviderWorkbench> {
  WorkbenchTaskPage? _mine;
  WorkbenchTaskPage? _waiting;
  Object? _error;
  bool _loading = true;
  int _generation = 0;
  int _mineOffset = 0;
  int _waitingOffset = 0;
  String _waitingRole = 'customer';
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
        responsibleRole: 'provider',
        limit: 5,
        offset: _mineOffset,
      );
      if (!mounted || generation != _generation || !_sameAccount) return;
      if (mine.items.isEmpty && _mineOffset > 0) {
        _mineOffset = 0;
        mine = await _repository.workbenchTasks(
          responsibleRole: 'provider',
          limit: 5,
        );
      }
      if (!mounted || generation != _generation || !_sameAccount) return;
      if (!_roleChosen &&
          _waitingRole != 'admin' &&
          mine.counts.customer == 0 &&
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
  }

  @override
  Widget build(BuildContext context) {
    final s = l10n(context);
    final c = AppColors.of(context);
    final fc = FlowChartColors.of(context);
    final mine = _mine;
    final waiting = _waiting;
    final communicating = widget.overview
        .filtered(ProviderProjectFilter.communicating)
        .length;
    final activeList = widget.overview.filtered(ProviderProjectFilter.active);
    final deliveredList = widget.overview.filtered(
      ProviderProjectFilter.delivered,
    );

    return Column(
      key: const Key('provider-overview'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OpcCard(
          key: const Key('provider-workbench'),
          color: c.hero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Text(
                    s.homeGreeting(widget.app.repository.session?.name ?? ''),
                    style: TextStyle(color: c.heroMuted),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: c.heroText.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      s.flowProviderAuthBadge,
                      style: Theme.of(
                        context,
                      ).textTheme.labelSmall?.copyWith(color: c.heroText),
                    ),
                  ),
                ],
              ),
              const Gap(8),
              Text(
                s.flowProviderWorkbenchTitle,
                style: Theme.of(
                  context,
                ).textTheme.headlineSmall?.copyWith(color: c.heroText),
              ),
              const Gap(6),
              Text(
                s.flowProviderHallCount(widget.hallCount),
                style: TextStyle(color: c.heroMuted),
              ),
              const Gap(16),
              PrimaryButton(
                key: const Key('provider-open-hall'),
                label: s.providerHall,
                icon: Icons.search,
                onPressed: widget.onHall,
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
          key: const Key('provider-analytics-card'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionLabel(s.flowDashboardTitle),
              if (mine != null) ...[
                const Gap(12),
                OpcStackedBarChart(
                  key: const Key('provider-responsibility-chart'),
                  title: s.flowResponsibilityTitle,
                  segments: [
                    OpcFlowSegment(
                      label: s.wbMyTasks,
                      count: mine.counts.provider,
                      color: fc.teal,
                    ),
                    OpcFlowSegment(
                      label: s.flowProviderWaitingCustomer,
                      count: mine.counts.customer,
                      color: fc.amber,
                    ),
                    OpcFlowSegment(
                      label: s.flowProviderWaitingAdmin,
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
                key: const Key('provider-pipeline-chart'),
                title: s.flowPipelineTitle,
                hint: s.flowPipelineTapHint,
                rows: [
                  OpcPipelineRow(
                    keyName: 'provider-stat-hall',
                    label: s.providerHall,
                    count: widget.hallCount,
                    color: fc.purple,
                    icon: Icons.storefront_outlined,
                    onTap: widget.onHall,
                  ),
                  OpcPipelineRow(
                    keyName: 'provider-stat-communicating',
                    label: s.providerCommunicating,
                    count: communicating,
                    color: fc.amber,
                    icon: Icons.chat_bubble_outline,
                    onTap: () =>
                        widget.onFilter(ProviderProjectFilter.communicating),
                  ),
                  OpcPipelineRow(
                    keyName: 'provider-stat-active',
                    label: s.homeActive,
                    count: activeList.length,
                    color: fc.teal,
                    icon: Icons.work_outline,
                    onTap: () => widget.onFilter(ProviderProjectFilter.active),
                  ),
                  OpcPipelineRow(
                    keyName: 'provider-stat-delivered',
                    label: s.providerDelivered,
                    count: deliveredList.length,
                    color: fc.green,
                    icon: Icons.inventory_2_outlined,
                    onTap: () =>
                        widget.onFilter(ProviderProjectFilter.delivered),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Gap(18),
        if (_loading) const LinearProgressIndicator(),
        if (_error != null) ...[
          InfoNote(apiError(context, _error!), warning: true),
          PrimaryButton(
            key: const Key('provider-workbench-retry'),
            label: s.apiRetry,
            onPressed: _sameAccount ? refresh : null,
          ),
        ],
        if (mine != null && waiting != null) ...[
          SectionLabel('${s.wbMyTasks} · ${mine.counts.provider}'),
          const Gap(10),
          if (mine.items.isEmpty) InfoNote(s.wbNoTasks),
          for (final task in mine.items) ...[
            WorkbenchTaskCard(task: task, onTap: () => _openTask(task)),
            const Gap(10),
          ],
          _pagination(mine, false),
          const Gap(20),
          SectionLabel(
            '${s.wbWaiting} · ${mine.counts.customer + mine.counts.admin}',
          ),
          const Gap(8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final role in ['customer', 'admin'])
                Semantics(
                  key: ValueKey('provider-wait-$role'),
                  selected: _waitingRole == role,
                  inMutuallyExclusiveGroup: true,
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
                            '${role == 'customer' ? s.flowProviderWaitingCustomer : s.flowProviderWaitingAdmin} · '
                            '${role == 'customer' ? mine.counts.customer : mine.counts.admin}',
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
        InfoNote(s.providerDeliveredHelp),
        const Gap(20),
        SectionLabel(s.homeProjects),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(
            key: const Key('provider-all-active'),
            onPressed: () => widget.onFilter(ProviderProjectFilter.active),
            child: Text(s.providerViewAll),
          ),
        ),
        if (activeList.isEmpty) InfoNote(s.flowProviderNoActiveProjects),
        for (final item in activeList.take(3)) ...[
          _projectCard(item),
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
              key: Key(
                waiting ? 'provider-wait-prev' : 'provider-mine-prev',
              ),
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
              key: Key(
                waiting ? 'provider-wait-next' : 'provider-mine-next',
              ),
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

  Widget _projectCard(WorkItem item) {
    final s = l10n(context);
    final c = AppColors.of(context);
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
      key: ValueKey('provider-recent-${item.id}'),
      onTap: () => widget.onOpen(item),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                item.publicCode ?? '',
                style: Theme.of(context).textTheme.labelSmall,
              ),
              StatusPill(
                widget.statusText(item),
                warning: item.pendingConfirmation,
              ),
            ],
          ),
          const Gap(8),
          Text(item.title, style: Theme.of(context).textTheme.titleMedium),
          const Gap(8),
          if (task != null)
            Text(
              workbenchKindLabel(context, task.kind),
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: c.primary),
            ),
          if (known || showStages) ...[
            const Gap(6),
            Text(
              s.wbConfirmedCount(known ? count : confirmedKeys!.length),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (showStages) ...[
            const Gap(8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final key in stageKeys)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        confirmedKeys.contains(key)
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked,
                        size: 16,
                        color: confirmedKeys.contains(key)
                            ? c.primary
                            : c.secondary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        phaseTitle(context, key),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
              ],
            ),
          ],
          if (item.messages.isNotEmpty) ...[
            const Gap(8),
            Text(
              item.messages.last.text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}
