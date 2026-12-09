import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../data/project_milestones.dart';
import '../data/repository.dart';
import '../l10n/strings.dart';
import 'api_workspace.dart';
import 'api_rich_content.dart';
import 'api_milestone_page.dart';
import 'api_file_card.dart';
import 'api_negotiation_page.dart';
import 'api_request_dates.dart';
import 'api_project_overview.dart';
import 'api_project_timeline.dart';
import 'api_flow_charts.dart';

class ApiWorkPage extends StatefulWidget {
  const ApiWorkPage({
    super.key,
    required this.app,
    required this.id,
    this.showMessages = false,
    this.openDelivery = false,
    this.focus,
  });
  final AppController app;
  final String id;
  final bool showMessages;
  final bool openDelivery;

  /// Navigation evidence only. Current server state always determines actions.
  final WorkbenchTask? focus;
  @override
  State<ApiWorkPage> createState() => _ApiWorkPageState();
}

class _ApiWorkPageState extends State<ApiWorkPage> with WidgetsBindingObserver {
  final _message = TextEditingController();
  bool _loading = true;
  bool _loaded = false;
  bool _refreshing = false;
  bool _waitingForIdle = false;
  Object? _error;
  bool _deliveryOpened = false;
  bool _focusOpened = false;
  bool _focusChanged = false;
  ProjectMilestoneBoard? _board;
  List<WorkbenchTask> _tasks = const [];
  Object? _projectError;
  int _projectRefresh = 0;
  final _termsFocus = GlobalKey();
  bool _termsExpanded = false;
  final _deliveryFocus = <String, GlobalKey>{};
  late final _account = widget.app.repository.session?.id;

  bool get _hasWorkbench => widget.app.repository is WorkbenchRepository;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.app.addListener(_onAppChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.app.removeListener(_onAppChanged);
    _message.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        ModalRoute.of(context)?.isCurrent == true) {
      _refresh();
    }
  }

  void _onAppChanged() {
    if (_account != widget.app.repository.session?.id) {
      _board = null;
      _tasks = const [];
      if (mounted) {
        setState(
          () => _error = const RepositoryException(
            'unauthenticated',
            'Session changed',
          ),
        );
      }
      return;
    }
    if (_waitingForIdle && !widget.app.busy) {
      _waitingForIdle = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
      WidgetsBinding.instance.ensureVisualUpdate();
    }
  }

  Future<void> _refresh() async {
    if (!mounted || _refreshing) return;
    if (widget.app.busy) {
      // 首页刷新尚未结束时排队，不能直接退出并留下永远不结束的加载状态。
      _waitingForIdle = true;
      return;
    }
    _waitingForIdle = false;
    _refreshing = true;
    setState(() {
      _loading = !_loaded;
      _error = null;
    });
    try {
      await widget.app.run(() => remote(widget.app).refreshItem(widget.id));
      if (!mounted || _account != widget.app.repository.session?.id) return;
      final item = widget.app.repository.detail(widget.id);
      _board = null;
      _tasks = const [];
      _projectError = null;
      if (_hasWorkbench && item.engagementId != null) {
        try {
          final repository = widget.app.repository;
          final results = await Future.wait<Object>([
            (repository as WorkbenchRepository).workbenchTasks(
              engagementId: item.engagementId,
              limit: 100,
            ),
            if (repository is ProjectMilestoneRepository)
              (repository as ProjectMilestoneRepository).projectMilestones(
                item.engagementId!,
              ),
          ]);
          if (!mounted || _account != widget.app.repository.session?.id) return;
          _tasks = (results.first as WorkbenchTaskPage).items;
          if (results.length > 1) _board = results[1] as ProjectMilestoneBoard;
          _projectRefresh++;
          final focus = widget.focus;
          _focusChanged =
              focus != null &&
              !_tasks.any(
                (t) =>
                    t.kind == focus.kind &&
                    t.actionTarget == focus.actionTarget &&
                    t.stageKey == focus.stageKey &&
                    t.submissionId == focus.submissionId &&
                    t.changeId == focus.changeId &&
                    t.deliveryId == focus.deliveryId &&
                    t.version == focus.version,
              );
        } catch (error) {
          if (widget.app.repository.session == null) rethrow;
          if (mounted) _projectError = error;
        }
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
      if (mounted && widget.app.repository.session == null) {
        widget.app.syncSession();
        Navigator.of(context).popUntil((r) => r.isFirst);
      }
    } finally {
      _refreshing = false;
      if (mounted) {
        setState(() {
          _loading = false;
          _loaded = _error == null;
        });
      }
    }
    if (mounted &&
        _error == null &&
        _projectError == null &&
        widget.focus != null &&
        !_focusOpened) {
      _focusOpened = true;
      await _openFocus();
    }
    if (mounted && _error == null && widget.openDelivery && !_deliveryOpened) {
      _deliveryOpened = true;
      if (widget.app.repository
              .detail(widget.id)
              .canSubmitDeliveryBy(widget.app.repository.session) &&
          _canDeliver(widget.app.repository.detail(widget.id))) {
        await _openDelivery();
      }
    }
  }

  Future<void> _openFocus() async {
    final focus = widget.focus!;
    if (focus.requestId != widget.id) return;
    final item = widget.app.repository.detail(widget.id);
    if (focus.engagementId != null && focus.engagementId != item.engagementId) {
      return;
    }
    if (const ['milestone', 'change'].contains(focus.actionTarget)) {
      await _openMilestones(
        stageKey: focus.stageKey,
        submissionId: focus.submissionId,
        changeId: focus.changeId,
      );
    } else if (focus.actionTarget == 'agreement') {
      await _showTerms();
    } else if (focus.actionTarget == 'delivery') {
      if (focus.deliveryId != null) {
        await _showTarget(_deliveryFocus[focus.deliveryId]);
      } else if (!_focusChanged && _canDeliver(item)) {
        await _openDelivery();
      }
    }
  }

  Future<void> _showTarget(GlobalKey? key) async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || key?.currentContext == null) return;
    await Scrollable.ensureVisible(
      key!.currentContext!,
      duration: const Duration(milliseconds: 250),
      alignment: 0.05,
    );
  }

  Future<void> _showTerms() async {
    if (!mounted) return;
    setState(() => _termsExpanded = true);
    await _showTarget(_termsFocus);
  }

  bool _canDeliver(WorkItem item) =>
      item.canSubmitDeliveryBy(widget.app.repository.session) &&
      (!_hasWorkbench || _board?.canSubmitFinal == true);

  bool _canRequestRevision(WorkItem item, Delivery delivery) {
    final session = widget.app.repository.session;
    return session != null &&
        session.active &&
        session.role == UserRole.customer &&
        session.id == item.ownerId &&
        item.engagementId != null &&
        item.status == WorkStatus.awaitingAcceptance &&
        delivery.published &&
        delivery.files.every((file) => file.isReady) &&
        !item.deliveries.any((other) => other.version > delivery.version);
  }

  bool _canAccept(WorkItem item, Delivery delivery) =>
      _canRequestRevision(item, delivery) &&
      (!_hasWorkbench ||
          (_projectError == null &&
              !_refreshing &&
              delivery.id != null &&
              _tasks.any(
                (task) =>
                    task.kind == 'acceptance' &&
                    task.responsibleRole == 'customer' &&
                    task.requestId == item.id &&
                    task.engagementId == item.engagementId &&
                    task.deliveryId == delivery.id &&
                    task.version == delivery.version,
              )));

  Future<void> _openMilestones({
    String? stageKey,
    String? submissionId,
    String? changeId,
  }) async {
    final item = widget.app.repository.detail(widget.id);
    if (item.engagementId == null ||
        widget.app.repository is! ProjectMilestoneRepository) {
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ApiMilestonePage(
          app: widget.app,
          engagementId: item.engagementId!,
          initialBoard: _board,
          stageKey: stageKey,
          submissionId: submissionId,
          changeId: changeId,
        ),
      ),
    );
    if (mounted) await _refresh();
  }

  Future<void> _openDelivery() async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ApiDeliveryPage(app: widget.app, id: widget.id),
      ),
    );
    if (mounted) await _refresh();
  }

  Future<void> _openCustomerEdit() async {
    await _refresh();
    if (!mounted || _error != null) return;
    final item = widget.app.repository.detail(widget.id);
    if (!item.canEditRequestBy(widget.app.repository.session)) {
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ApiRequestPage(app: widget.app, item: item),
      ),
    );
    if (mounted) await _refresh();
  }

  Future<void> _openNegotiation([String? threadId]) async {
    var id = threadId;
    if (id == null) {
      final ok = await apiAction(context, widget.app, () async {
        id = await remote(widget.app).startNegotiation(widget.id);
      });
      if (!ok) return;
    }
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ApiNegotiationPage(app: widget.app, threadId: id!),
      ),
    );
    if (mounted) await _refresh();
  }

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          scrollable: true,
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n(context).apiCancel),
            ),
            FilledButton(
              key: const Key('api-confirm-dialog'),
              onPressed: () => Navigator.pop(context, true),
              child: Text(title),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _confirmAgreement(WorkItem item) async {
    final s = l10n(context);
    if (!await _confirm(
      s.apiConfirmTerms,
      '${s.apiConfirmTermsBody}\n\nv${item.agreementVersion}\n${item.agreementTerms}',
    )) {
      return;
    }
    if (!mounted) return;
    final ok = await apiAction(
      context,
      widget.app,
      () => remote(widget.app).confirmAgreement(widget.id),
      success: s.apiConfirmed,
    );
    if (ok && mounted && _hasWorkbench) await _refresh();
  }

  Future<void> _send(WorkItem item) async {
    if (_message.text.trim().isEmpty) return;
    final repo = widget.app.repository;
    final provider = repo.session?.role == UserRole.provider;
    final text = _message.text.trim();
    final ok = await apiAction(context, widget.app, () async {
      if (item.engagementId == null && provider) {
        await repo.consult(widget.id, text);
      } else if (item.question != null && !provider) {
        await repo.answerQuestion(widget.id, text);
      } else {
        await repo.sendMessage(widget.id, text);
      }
    }, success: l10n(context).apiMessageSent);
    if (ok) _message.clear();
    if (ok && mounted && _hasWorkbench) await _refresh();
  }

  Future<void> _accept(Delivery delivery) async {
    if (!_canAccept(widget.app.repository.detail(widget.id), delivery)) return;
    final s = l10n(context);
    if (!await _confirm(
      s.apiAccept,
      '${s.apiAcceptBody}\n\nv${delivery.version}',
    )) {
      return;
    }
    if (!mounted) return;
    if (!_canAccept(widget.app.repository.detail(widget.id), delivery)) return;
    final ok = await apiAction(
      context,
      widget.app,
      () => widget.app.repository.acceptDelivery(widget.id, delivery.version),
      success: s.apiChanged,
    );
    if (ok && mounted && _hasWorkbench) await _refresh();
  }

  Future<void> _revision(Delivery delivery) async {
    final s = l10n(context);
    final reason = TextEditingController();
    final form = GlobalKey<FormState>();
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.apiRevision),
        scrollable: true,
        content: LocalizedForm(
          key: form,
          child: OpcLabeledField(
            label: s.apiRevisionReason,
            child: TextFormField(
              key: const Key('api-revision-reason'),
              controller: reason,
              minLines: 4,
              maxLines: 8,
              maxLength: 4000,
              validator: (text) =>
                  (text ?? '').trim().isEmpty ? s.apiRequired : null,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(s.apiCancel),
          ),
          FilledButton(
            key: const Key('api-revision-confirm'),
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(context, reason.text.trim());
              }
            },
            child: Text(s.apiRevision),
          ),
        ],
      ),
    );
    // A dialog may finish its closing animation after its Future resolves.
    Future<void>.delayed(const Duration(seconds: 1), reason.dispose);
    if (value == null || !mounted) return;
    final ok = await apiAction(
      context,
      widget.app,
      () => widget.app.repository.requestRevision(
        widget.id,
        delivery.version,
        value,
      ),
      success: s.apiChanged,
    );
    if (ok && mounted && _hasWorkbench) await _refresh();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.app,
    builder: (context, _) {
      final s = l10n(context);
      final busy = widget.app.busy || _refreshing;
      if (_loading) {
        return OpcPage(
          title: s.apiDetails,
          child: const Center(child: CircularProgressIndicator()),
        );
      }
      if (_error != null) {
        return OpcPage(
          title: s.apiDetails,
          child: Column(
            children: [
              InfoNote(apiError(context, _error!), warning: true),
              const Gap(20),
              PrimaryButton(label: s.apiRetry, onPressed: _refresh),
            ],
          ),
        );
      }
      final WorkItem item;
      try {
        item = widget.app.repository.detail(widget.id);
      } on RepositoryException catch (error) {
        return OpcPage(
          title: s.apiDetails,
          actions: [ApiRefreshButton(app: widget.app, onRefresh: _refresh)],
          child: InfoNote(apiError(context, error), warning: true),
        );
      }
      final provider = widget.app.repository.session?.role == UserRole.provider;
      final canDeliver = _canDeliver(item);
      final project = _hasWorkbench && item.engagementId != null;
      final waitingDelivery =
          !provider &&
          project &&
          (_tasks.any((t) => t.kind == 'waiting_delivery') ||
              item.status == WorkStatus.internalReview);
      final published = item.deliveries.where((d) => d.published).toList()
        ..sort((a, b) => b.version.compareTo(a.version));
      final latest = published.firstOrNull;
      final focusedDeliveryCurrent =
          widget.focus?.deliveryId == null ||
          widget.focus?.deliveryId == latest?.id;
      final canRevise =
          latest != null &&
          focusedDeliveryCurrent &&
          _canRequestRevision(item, latest);
      final canAccept =
          latest != null && focusedDeliveryCurrent && _canAccept(item, latest);
      final c = AppColors.of(context);
      return OpcPage(
        title: widget.showMessages
            ? s.apiMessages
            : project
            ? s.projectOverview
            : s.apiDetails,
        actions: [ApiRefreshButton(app: widget.app, onRefresh: _refresh)],
        bottom: item.pendingConfirmation
            ? item.confirmedByMe
                  ? InfoNote(s.apiTermsConfirmed)
                  : PrimaryButton(
                      key: const Key('api-confirm-agreement'),
                      label: s.apiConfirmTerms,
                      onPressed: busy ? null : () => _confirmAgreement(item),
                    )
            : canDeliver
            ? PrimaryButton(
                key: const Key('api-open-delivery'),
                label: s.apiOpenDelivery,
                icon: Icons.cloud_upload_outlined,
                onPressed: busy ? null : _openDelivery,
              )
            : canRevise || canAccept
            ? AdaptiveActions(
                children: [
                  if (canRevise)
                    PrimaryButton(
                      key: const Key('api-revision'),
                      label: s.apiRevision,
                      secondary: true,
                      onPressed: busy ? null : () => _revision(latest),
                    ),
                  if (canAccept)
                    PrimaryButton(
                      key: const Key('api-accept-delivery'),
                      label: s.apiAccept,
                      onPressed: busy ? null : () => _accept(latest),
                    ),
                ],
              )
            : provider && item.engagementId == null && item.isPublished
            ? PrimaryButton(
                key: const Key('api-start-negotiation'),
                label: s.negotiationStart,
                icon: Icons.chat_bubble_outline,
                onPressed: busy ? null : () => _openNegotiation(),
              )
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OpcCard(
              color: c.hero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    item.publicCode ?? item.id,
                    style: TextStyle(color: c.heroMuted),
                  ),
                  const Gap(12),
                  Text(
                    item.title,
                    style: Theme.of(
                      context,
                    ).textTheme.headlineSmall?.copyWith(color: c.heroText),
                  ),
                  const Gap(16),
                  Text(
                    '${waitingDelivery ? s.projectWaitingDelivery : apiStatus(context, item)} · ${s.apiVersion} ${item.version}',
                    style: TextStyle(color: c.heroMuted),
                  ),
                ],
              ),
            ),
            const Gap(16),
            if (!widget.showMessages) ...[
              OpcLifecycleStepper(
                item: item,
                hideInternalDelivery: !provider,
              ),
              const Gap(16),
            ],
            if (!widget.showMessages &&
                item.engagementId == null &&
                !item.isVoided &&
                item.intakeState != 'draft' &&
                !provider) ...[
              OpcDualReviewCard(item: item),
              const Gap(16),
            ],
            if (item.isVoided && item.voidReason != null) ...[
              InfoNote(s.apiIntakeStopReason(item.voidReason!)),
              const Gap(16),
            ],
            if (project && !widget.showMessages) ...[
              if (_focusChanged) ...[
                InfoNote(s.projectFocusChanged),
                const Gap(12),
              ],
              ApiProjectOverview(
                board: _board,
                tasks: _tasks,
                hideInternalDelivery: !provider,
                enabled: !busy,
                error: _projectError,
                onRetry: _refresh,
                onStage: (stage) => _openMilestones(stageKey: stage),
                onTask: (task) async {
                  if (const [
                    'milestone',
                    'change',
                  ].contains(task.actionTarget)) {
                    await _openMilestones(
                      stageKey: task.stageKey,
                      submissionId: task.submissionId,
                      changeId: task.changeId,
                    );
                  } else if (task.actionTarget == 'agreement') {
                    await _showTerms();
                  } else if (task.deliveryId != null) {
                    await _showTarget(_deliveryFocus[task.deliveryId]);
                  } else if (task.actionTarget == 'delivery' && canDeliver) {
                    await _openDelivery();
                  }
                },
              ),
              const Gap(20),
            ],
            if (item.canEditRequestBy(widget.app.repository.session)) ...[
              InfoNote(
                item.customerEditMode == 'full'
                    ? s.flowEditModeFull
                    : s.flowEditModeSchedule,
              ),
              const Gap(10),
              PrimaryButton(
                key: const Key('api-edit-request'),
                label: item.customerEditMode == 'full'
                    ? s.requestEdit
                    : s.requestEditScheduleFiles,
                icon: Icons.edit_outlined,
                secondary: true,
                onPressed: busy ? null : _openCustomerEdit,
              ),
              const Gap(20),
            ],
            if (!widget.showMessages) ...[
              ApiRichContent(app: widget.app, text: item.description),
              const Gap(16),
              ApiRequestTimeline(schedule: item.customerSchedule),
              const Gap(16),
              if (item.duration.isNotEmpty &&
                  item.customerSchedule.completionDate == null)
                Text('${s.apiTiming}: ${item.duration}'),
              if (item.budget.isNotEmpty)
                Text('${s.apiBudget}: ${item.budget}'),
              if (item.latestNote?.isNotEmpty ?? false) ...[
                const Gap(12),
                InfoNote(item.latestNote!),
              ],
              const Gap(20),
              if (!project &&
                  item.engagementId != null &&
                  widget.app.repository is ProjectMilestoneRepository) ...[
                PrimaryButton(
                  key: const Key('api-open-milestones'),
                  label: s.phaseEntry,
                  icon: Icons.timeline,
                  secondary: true,
                  onPressed: busy
                      ? null
                      : () async {
                          await _openMilestones();
                        },
                ),
                const Gap(16),
              ],
              if (item.engagementId != null) ...[
                OpcCard(
                  key: _termsFocus,
                  child: ExpansionTile(
                    key: ValueKey('project-terms-$_termsExpanded'),
                    tilePadding: EdgeInsets.zero,
                    initiallyExpanded:
                        !project ||
                        _termsExpanded ||
                        widget.focus?.actionTarget == 'agreement',
                    title: Text(project ? s.projectScopeTerms : s.apiTerms),
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SectionLabel(
                            '${s.apiTerms} · v${item.agreementVersion}',
                          ),
                          const Gap(12),
                          ApiRichContent(
                            app: widget.app,
                            text: item.agreementTerms,
                          ),
                          if (item.quotedAmount != null) ...[
                            const Gap(12),
                            Text('${s.apiAmount}: ${item.quotedAmount}'),
                          ],
                          if (item.dueAt != null) ...[
                            const Gap(8),
                            Text('${s.apiDueAt}: ${jst(item.dueAt!)}'),
                          ],
                          const Gap(16),
                          ApiScopeDetails(scope: item.scope, app: widget.app),
                        ],
                      ),
                    ],
                  ),
                ),
                const Gap(20),
              ] else if (item.scope.isNotEmpty) ...[
                ApiScopeDetails(scope: item.scope, app: widget.app),
                const Gap(20),
              ],
              if (item.files.isNotEmpty) ...[
                SectionLabel(s.apiFiles),
                ApiFileList(app: widget.app, files: item.files),
                const Gap(16),
              ],
              if (item.references.isNotEmpty) ...[
                SectionLabel(s.refTitle),
                const Gap(8),
                for (final reference in item.references)
                  ApiFileCard(
                    key: ValueKey('api-reference-${reference.id}'),
                    name: reference.fileName,
                    sizeBytes: reference.sizeBytes,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            ApiFilePage(app: widget.app, fileId: reference.id),
                      ),
                    ),
                  ),
                const Gap(16),
              ],
              if (waitingDelivery) ...[
                InfoNote(s.projectWaitingDeliveryBody),
                const Gap(16),
              ],
              for (final delivery in item.deliveries.reversed.where(
                (d) => provider || d.published,
              )) ...[
                ApiDeliveryCard(
                  key: delivery.id == null
                      ? null
                      : _deliveryFocus.putIfAbsent(
                          delivery.id!,
                          () => GlobalKey(),
                        ),
                  app: widget.app,
                  delivery: delivery,
                ),
                const Gap(16),
              ],
              if (project) ...[
                ApiProjectTimeline(
                  key: ValueKey('project-timeline-${item.engagementId}'),
                  repository: widget.app.repository as WorkbenchRepository,
                  engagementId: item.engagementId!,
                  refreshKey: _projectRefresh,
                  app: widget.app,
                ),
                const Gap(20),
              ],
            ],
            for (final thread in remote(
              widget.app,
            ).negotiations(widget.id)) ...[
              PrimaryButton(
                key: ValueKey('api-negotiation-${thread.id}'),
                label: '${s.negotiationTitle} · ${thread.name}',
                secondary: true,
                icon: Icons.handshake_outlined,
                onPressed: busy ? null : () => _openNegotiation(thread.id),
              ),
              const Gap(12),
            ],
            SectionLabel(s.apiMessages),
            const Gap(12),
            if (!item.isVoided && item.question != null) ...[
              InfoNote(item.question!, warning: true),
              const Gap(16),
            ],
            if (provider && item.engagementId == null) ...[
              InfoNote(s.apiConsultNotice),
              const Gap(12),
            ],
            for (final message in item.messages) ...[
              OpcCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      message.author,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const Gap(8),
                    ApiRichContent(app: widget.app, text: message.text),
                    const Gap(8),
                    Text(
                      jst(message.sentAt),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const Gap(10),
            ],
            if (!item.isVoided) ...[
              OpcLabeledField(
                label: s.apiMessageInput,
                child: TextField(
                  key: const Key('api-message-input'),
                  controller: _message,
                  minLines: 2,
                  maxLines: 5,
                  maxLength: 2000,
                  enabled: !busy,
                ),
              ),
              const Gap(12),
              PrimaryButton(
                key: const Key('api-message-send'),
                label: item.question != null && !provider
                    ? s.apiReply
                    : s.apiSend,
                onPressed: busy ? null : () => _send(item),
                icon: Icons.send_outlined,
              ),
            ],
          ],
        ),
      );
    },
  );
}

class ApiDeliveryCard extends StatelessWidget {
  const ApiDeliveryCard({super.key, required this.app, required this.delivery});
  final AppController app;
  final Delivery delivery;
  @override
  Widget build(BuildContext context) {
    final s = l10n(context);
    return OpcCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionLabel('${s.apiDelivery} · v${delivery.version}'),
          const Gap(10),
          StatusPill(
            delivery.published
                ? s.apiPublishedDelivery
                : s.apiUnpublishedDelivery,
          ),
          const Gap(14),
          ApiRichContent(app: app, text: delivery.note),
          const Gap(16),
          if (delivery.repositoryUrl != null) ...[
            Text(
              s.apiSourceRepo,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const Gap(6),
            SelectableText(delivery.repositoryUrl!),
            const Gap(8),
            SelectableText(delivery.sourceRef),
            if (delivery.sourceArchiveRef != null) ...[
              const Gap(8),
              SelectableText(delivery.sourceArchiveRef!),
            ],
            const Gap(16),
          ],
          Text(s.apiGuide, style: Theme.of(context).textTheme.titleSmall),
          const Gap(6),
          ApiRichContent(app: app, text: delivery.guideName),
          const Gap(16),
          Text(
            s.apiTestEvidence,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const Gap(6),
          ApiRichContent(app: app, text: delivery.testName),
          const Gap(12),
          ApiFileList(app: app, files: delivery.files),
        ],
      ),
    );
  }
}

class ApiScopeDetails extends StatelessWidget {
  const ApiScopeDetails({super.key, required this.scope, this.app});
  final Map<String, dynamic> scope;
  final AppController? app;
  @override
  Widget build(BuildContext context) {
    final s = l10n(context);
    final labels = {
      'included_scope': s.apiScopeIncluded,
      'excluded_scope': s.apiScopeExcluded,
      'deliverables': s.apiScopeDeliverables,
      'acceptance_criteria': s.apiScopeAcceptance,
      'revision_terms': s.apiScopeRevision,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in labels.entries)
          if (scope[entry.key] != null) ...[
            Text(entry.value, style: Theme.of(context).textTheme.titleSmall),
            const Gap(6),
            if (app == null)
              SelectableText(
                scope[entry.key] is List
                    ? (scope[entry.key] as List).join('\n')
                    : scope[entry.key].toString(),
              )
            else
              ApiRichContent(
                app: app!,
                text: scope[entry.key] is List
                    ? (scope[entry.key] as List).join('\n')
                    : scope[entry.key].toString(),
              ),
            const Gap(14),
          ],
      ],
    );
  }
}

String apiStatus(BuildContext context, WorkItem item) {
  final s = l10n(context);
  if (item.isVoided) return s.apiIntakeStopped;
  return switch (item.intakeState) {
    'draft' => s.apiDraft,
    'pending_confirmation' => s.apiPendingTerms,
    'withdrawn' => s.apiWithdrawn,
    'rejected' => s.apiRejected,
    'cancelled' => s.apiCancelled,
    _ => statusLabel(context, item.status),
  };
}
