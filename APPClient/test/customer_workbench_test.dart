import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opc_app/core/app_controller.dart';
import 'package:opc_app/core/theme.dart';
import 'package:opc_app/data/customer_overview.dart';
import 'package:opc_app/data/models.dart';
import 'package:opc_app/data/repository.dart';
import 'package:opc_app/features/api_customer_workbench.dart';
import 'package:opc_app/features/api_workbench_widgets.dart';
import 'package:opc_app/features/api_workspace.dart';
import 'package:opc_app/l10n/app_localizations.dart';

import 'api_ui_test.dart' show LiveUiRepository, record;
import 'layout_audit_support.dart';

WorkbenchTask task(
  String title,
  String role, {
  String kind = 'stage_confirm',
  int? count = 3,
  List<String>? keys = const ['first_test', 'integration', 'launch_test'],
}) => WorkbenchTask(
  requestId: 'request-1',
  engagementId: 'engagement-1',
  publicCode: 'REQ-1028',
  title: title,
  kind: kind,
  responsibleRole: role,
  actionTarget: kind == 'clarification' ? 'project' : 'milestone',
  stageKey: 'prototype',
  submissionId: 'submission-old',
  changeId: 'change-1',
  confirmedCount: count,
  confirmedStageKeys: keys,
);

class _Repo extends LiveUiRepository implements WorkbenchRepository {
  final reads = <(String?, int)>[];
  final mine = [
    for (var i = 0; i < 7; i++) task('customer-task-$i', 'customer'),
  ];
  final waiting = [task('provider-task', 'provider', kind: 'stage_revise')];
  bool fail = false;
  int fullReads = 0;
  int itemReads = 0;
  int timelineReads = 0;
  Completer<WorkbenchTaskPage>? pending;
  @override
  Future<void> refresh() async {
    fullReads++;
  }

  @override
  Future<WorkItem> refreshItem(String id) async {
    itemReads++;
    return item;
  }

  @override
  Future<WorkbenchTaskPage> workbenchTasks({
    int limit = 20,
    int offset = 0,
    String q = '',
    DateTime? dateFrom,
    DateTime? dateTo,
    String? responsibleRole,
    String? requestId,
    String? engagementId,
    String sortOrder = 'asc',
  }) async {
    reads.add((responsibleRole, offset));
    if (pending != null) return pending!.future;
    if (fail) throw const RepositoryException('network_unavailable', 'offline');
    final rows = responsibleRole == 'customer'
        ? mine
        : responsibleRole == 'provider'
        ? waiting
        : <WorkbenchTask>[];
    return WorkbenchTaskPage(
      items: rows.skip(offset).take(limit).toList(),
      total: rows.length,
      limit: limit,
      offset: offset,
      counts: WorkbenchCounts(
        admin: 0,
        customer: mine.length,
        provider: waiting.length,
      ),
    );
  }

  @override
  Future<WorkbenchTimelinePage> engagementTimeline(
    String engagementId, {
    int limit = 30,
    int offset = 0,
  }) async {
    timelineReads++;
    return WorkbenchTimelinePage(
      items: [],
      total: 0,
      limit: limit,
      offset: offset,
    );
  }
}

Widget _host(AppController app, Widget home, {double scale = 1}) => MaterialApp(
  locale: app.locale,
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  theme: layoutAuditTheme(opcTheme(Brightness.dark)),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: home,
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Widget _standalone(
  AppController app, {
  GlobalKey<ApiCustomerWorkbenchState>? key,
  Future<void> Function(WorkbenchTask)? onTask,
}) => Scaffold(
  body: SingleChildScrollView(
    child: ApiCustomerWorkbench(
      key: key,
      app: app,
      overview: CustomerOverview(app.repository.myRequests(), 'customer-1'),
      onTask: onTask ?? (_) async {},
      onOpen: (_, __) async {},
      onNewRequest: () {},
      onFilter: (_) {},
      onMessages: () {},
      onNotifications: () {},
      unreadNotifications: 0,
    ),
  ),
);

void main() {
  setUpAll(loadLayoutAuditFonts);
  testWidgets(
    'real workspace selects server home; queues paginate independently',
    (tester) async {
      final repo = _Repo();
      final app = AppController(repo);
      addTearDown(app.dispose);
      await app.setLocale(const Locale('zh'));
      await tester.pumpWidget(_host(app, ApiWorkspace(app: app)));
      await tester.pumpAndSettle();
      expect(find.byType(ApiCustomerWorkbench), findsOneWidget);
      expect(repo.reads, [('customer', 0), ('provider', 0)]);
      expect(find.text('我的待办 · 7'), findsOneWidget);
      expect(find.text('等待其他人 · 1'), findsOneWidget);
      expect(find.text('customer-task-0'), findsOneWidget);
      expect(find.text('provider-task'), findsOneWidget);
      await _tap(tester, find.byKey(const Key('workbench-mine-next')));
      expect(repo.reads.skip(2), [('customer', 5), ('provider', 0)]);
      expect(find.text('customer-task-0'), findsNothing);
      expect(find.text('customer-task-5'), findsOneWidget);
      expect(find.text('我的待办 · 7'), findsOneWidget);
      expect(repo.fullReads, 0);
      expect(repo.itemReads, 0);
      expect(repo.timelineReads, 0);
      await _tap(tester, find.byKey(const Key('home-stat-completed')));
      expect(find.byType(ApiCustomerWorkbench), findsNothing);
      expect(find.byKey(const Key('api-item-request-1')), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'non-contiguous confirmed keys do not mark the reopened prototype',
    (tester) async {
      final repo = _Repo();
      final app = AppController(repo);
      addTearDown(app.dispose);
      await tester.pumpWidget(_host(app, ApiWorkspace(app: app)));
      await tester.pumpAndSettle();
      for (final stage in [
        'prototype',
        'first_test',
        'integration',
        'launch_test',
      ]) {
        final row = find.byKey(Key('home-stage-request-1-$stage'));
        expect(row, findsOneWidget);
        expect(
          find.descendant(
            of: row,
            matching: find.byIcon(
              stage == 'prototype'
                  ? Icons.radio_button_unchecked
                  : Icons.check_circle_outline,
            ),
          ),
          findsOneWidget,
        );
      }
      expect(repo.timelineReads, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'count alone displays only 3/4; absent progress never fabricates zero',
    (tester) async {
      final repo = _Repo()
        ..mine.clear()
        ..waiting.clear();
      repo.mine.add(task('count-only', 'customer', keys: null));
      final app = AppController(repo);
      addTearDown(app.dispose);
      await app.setLocale(const Locale('zh'));
      final key = GlobalKey<ApiCustomerWorkbenchState>();
      await tester.pumpWidget(_host(app, _standalone(app, key: key)));
      await tester.pumpAndSettle();
      expect(find.text('3/4 阶段已有效确认'), findsWidgets);
      expect(
        find.byKey(const Key('home-stage-request-1-prototype')),
        findsNothing,
      );
      repo.mine[0] = task('unknown', 'customer', count: null, keys: null);
      await key.currentState!.refresh();
      await tester.pumpAndSettle();
      expect(find.text('阶段进度尚未提供'), findsWidgets);
      expect(find.text('0/4 阶段已有效确认'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'home route revalidates selected request and refreshes queues without full read',
    (tester) async {
      final repo = _Repo()
        ..mine.clear()
        ..waiting.clear();
      repo.mine.add(task('clarify-only', 'customer', kind: 'clarification'));
      repo.item = WorkItem(
        id: 'request-1',
        title: 'Current request',
        description: '原文',
        category: 'development',
        duration: '',
        status: WorkStatus.needsInfo,
        ownerId: 'customer-1',
        createdAt: DateTime.utc(2026, 11, 11),
        question: '人数？',
      );
      final app = AppController(repo);
      addTearDown(app.dispose);
      await tester.pumpWidget(_host(app, ApiWorkspace(app: app)));
      await tester.pumpAndSettle();
      await _tap(tester, find.byType(WorkbenchTaskCard).first);
      final detail = tester.widget<ApiWorkPage>(find.byType(ApiWorkPage));
      expect(detail.focus?.submissionId, 'submission-old');
      expect(detail.focus?.changeId, 'change-1');
      expect(detail.showMessages, isTrue);
      expect(repo.itemReads, 1);
      Navigator.of(tester.element(find.byType(ApiWorkPage))).pop();
      await tester.pumpAndSettle();
      expect(repo.itemReads, 2);
      expect(repo.fullReads, 0);
      expect(repo.reads.length, 4);
      expect(repo.timelineReads, 0);
      // Explicit user refresh still keeps existing project/message snapshots fresh.
      await _tap(tester, find.byKey(const Key('api-refresh')));
      expect(repo.fullReads, 1);
      expect(repo.reads.length, 6);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'same account object refresh works; different account rejects late rows',
    (tester) async {
      final repo = _Repo();
      final app = AppController(repo);
      addTearDown(app.dispose);
      final key = GlobalKey<ApiCustomerWorkbenchState>();
      await tester.pumpWidget(_host(app, _standalone(app, key: key)));
      await tester.pumpAndSettle();
      repo.user = const UserSession(
        id: 'customer-1',
        name: 'updated',
        email: 'same@example.jp',
        role: UserRole.customer,
      );
      app.syncSession();
      await key.currentState!.refresh();
      await tester.pumpAndSettle();
      expect(find.text('customer-task-0'), findsOneWidget);
      repo.pending = Completer<WorkbenchTaskPage>();
      final late = key.currentState!.refresh();
      await tester.pump();
      repo.user = const UserSession(
        id: 'other',
        name: 'other',
        email: 'other@example.jp',
        role: UserRole.customer,
      );
      app.syncSession();
      await tester.pump();
      repo.pending!.complete(
        WorkbenchTaskPage(
          items: [task('stale-secret', 'customer')],
          total: 1,
          limit: 5,
          offset: 0,
          counts: const WorkbenchCounts(admin: 0, customer: 1, provider: 0),
        ),
      );
      await late;
      await tester.pumpAndSettle();
      expect(find.text('stale-secret'), findsNothing);
      expect(find.byType(WorkbenchTaskCard), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'queue failure stays visible and never falls back to inferred todos',
    (tester) async {
      final repo = _Repo()
        ..fail = true
        ..item = record(pending: true);
      final app = AppController(repo);
      addTearDown(app.dispose);
      await tester.pumpWidget(_host(app, ApiWorkspace(app: app)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('workbench-retry')), findsOneWidget);
      expect(find.byType(WorkbenchTaskCard), findsNothing);
      repo.fail = false;
      await _tap(tester, find.byKey(const Key('workbench-retry')));
      expect(find.byType(WorkbenchTaskCard), findsWidgets);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final language in ['zh', 'ja']) {
    testWidgets('server home remains reachable at 320dp and 2x $language', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final repo = _Repo();
      final app = AppController(repo);
      addTearDown(app.dispose);
      await app.setLocale(Locale(language));
      await tester.pumpWidget(_host(app, ApiWorkspace(app: app), scale: 2));
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(const Key('workbench-wait-admin')));
      expect(repo.reads.last, ('admin', 0));
      final all = find.text(lookupAppLocalizations(app.locale).homeAll).last;
      await tester.ensureVisible(all);
      await tester.pumpAndSettle();
      expect(all.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
