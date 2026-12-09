import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opc_app/core/app_controller.dart';
import 'package:opc_app/core/theme.dart';
import 'package:opc_app/data/models.dart';
import 'package:opc_app/data/project_milestones.dart';
import 'package:opc_app/data/repository.dart';
import 'package:opc_app/features/api_flow_charts.dart';
import 'package:opc_app/features/api_project_overview.dart';
import 'package:opc_app/features/api_workspace.dart';
import 'package:opc_app/l10n/app_localizations.dart';

import 'api_ui_test.dart' show tapKey;
import 'layout_audit_support.dart';
import 'provider_delivery_entry_test.dart' show EntryRepository, provider;
import 'provider_overview_test.dart' show project;

class _ProviderWorkbenchRepo extends EntryRepository
    implements WorkbenchRepository {
  final reads = <(String?, int)>[];
  final projects = [
    project('active-1'),
    project('rev-1', status: WorkStatus.revision),
    project('done-1', status: WorkStatus.completed),
  ];
  final hallItems = [
    WorkItem(
      id: 'hall-1',
      publicCode: 'REQ-5001',
      title: '大厅公开开发任务',
      description: '已双审发布的公开范围摘要',
      category: 'development',
      duration: '2026-12-20',
      status: WorkStatus.published,
      ownerId: '',
      version: 2,
      publishedVersion: 2,
      complianceApproved: true,
      technicalApproved: true,
      createdAt: DateTime.utc(2026, 11, 20),
      references: [
        TaskReference(
          id: 'ref-1',
          fileName: 'spec.pdf',
          kind: ReferenceKind.pdf,
          sizeBytes: 4096,
          assetPath: '',
          publishedVersion: 2,
          remote: true,
        ),
      ],
    ),
    WorkItem(
      id: 'hall-2',
      publicCode: 'REQ-5002',
      title: '无参考资料任务',
      description: '纯文本开发任务',
      category: 'development',
      duration: '',
      status: WorkStatus.published,
      ownerId: '',
      version: 1,
      publishedVersion: 1,
      complianceApproved: true,
      technicalApproved: true,
      createdAt: DateTime.utc(2026, 11, 21),
    ),
  ];

  @override
  List<WorkItem> myRequests() => projects;

  @override
  List<WorkItem> conversationRequests() => [...projects, hallItems.first];

  @override
  List<WorkItem> hall({String query = '', String category = 'すべて'}) =>
      hallItems
          .where((item) => query.isEmpty || item.title.contains(query))
          .toList();

  @override
  WorkItem detail(String id) => [
    ...projects,
    ...hallItems,
  ].firstWhere((item) => item.id == id);

  @override
  Future<WorkItem> refreshItem(String id) async => detail(id);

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
    final myTasks = [
      WorkbenchTask(
        requestId: 'active-1',
        engagementId: 'engagement-active-1',
        publicCode: 'REQ-6001',
        title: '预约系统四阶段开发',
        kind: 'stage_prepare',
        responsibleRole: 'provider',
        responsibleName: provider.name,
        stageKey: 'first_test',
        confirmedCount: 1,
        confirmedStageKeys: ['prototype'],
        actionTarget: 'milestone',
      ),
    ];
    final customerWaiting = [
      WorkbenchTask(
        requestId: 'rev-1',
        engagementId: 'engagement-rev-1',
        publicCode: 'REQ-6002',
        title: '客户待确认阶段成果',
        kind: 'stage_confirm',
        responsibleRole: 'customer',
        responsibleName: '测试客户',
        stageKey: 'prototype',
        confirmedCount: 0,
        confirmedStageKeys: const [],
        actionTarget: 'milestone',
      ),
    ];
    final adminWaiting = [
      WorkbenchTask(
        requestId: 'done-1',
        engagementId: 'engagement-done-1',
        publicCode: 'REQ-6003',
        title: '待后台内部质检',
        kind: 'delivery_review',
        responsibleRole: 'admin',
        actionTarget: 'delivery',
        confirmedCount: 4,
        confirmedStageKeys: const [
          'prototype',
          'first_test',
          'integration',
          'launch_test',
        ],
      ),
    ];
    final rows = switch (responsibleRole) {
      'provider' => myTasks,
      'customer' => customerWaiting,
      'admin' => adminWaiting,
      _ => [...myTasks, ...customerWaiting, ...adminWaiting],
    };
    return WorkbenchTaskPage(
      items: rows.skip(offset).take(limit).toList(),
      total: rows.length,
      limit: limit,
      offset: offset,
      counts: WorkbenchCounts(
        admin: adminWaiting.length,
        customer: customerWaiting.length,
        provider: myTasks.length,
      ),
    );
  }

  @override
  Future<WorkbenchTimelinePage> engagementTimeline(
    String engagementId, {
    int limit = 30,
    int offset = 0,
  }) async => WorkbenchTimelinePage(
    items: const [],
    total: 0,
    limit: limit,
    offset: offset,
  );
}

Widget _wrap(
  Widget child, {
  Locale locale = const Locale('zh'),
  Brightness brightness = Brightness.light,
  double scale = 1.0,
}) => MaterialApp(
  locale: locale,
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  theme: layoutAuditTheme(opcTheme(brightness)),
  builder: (context, inner) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: inner!,
  ),
  home: child,
);

void main() {
  setUpAll(loadLayoutAuditFonts);

  test('lifecycleStepIndex maps PDF 6-stage lifecycle accurately', () {
    WorkItem make({
      String intake = 'in_review',
      WorkStatus status = WorkStatus.reviewing,
      String? engagementId,
      bool pending = false,
      bool pub = false,
    }) => WorkItem(
      id: '1',
      title: 'T',
      description: 'D',
      category: 'development',
      duration: '',
      status: status,
      ownerId: 'c1',
      createdAt: DateTime.utc(2026, 11, 1),
      intakeState: intake,
      engagementId: engagementId,
      pendingConfirmation: pending,
      complianceApproved: pub,
      technicalApproved: pub,
      publishedVersion: pub ? 1 : null,
    );

    expect(lifecycleStepIndex(make(intake: 'draft')), 0);
    expect(lifecycleStepIndex(make()), 1);
    expect(lifecycleStepIndex(make(status: WorkStatus.published, pub: true)), 2);
    expect(
      lifecycleStepIndex(make(engagementId: 'e1', pending: true)),
      2,
    );
    expect(
      lifecycleStepIndex(
        make(engagementId: 'e1', status: WorkStatus.developing),
      ),
      3,
    );
    expect(
      lifecycleStepIndex(
        make(engagementId: 'e1', status: WorkStatus.internalReview),
      ),
      4,
    );
    expect(
      lifecycleStepIndex(
        make(engagementId: 'e1', status: WorkStatus.awaitingAcceptance),
      ),
      5,
    );
    expect(
      lifecycleStepIndex(
        make(engagementId: 'e1', status: WorkStatus.completed),
      ),
      5,
    );
  });

  testWidgets(
    'PDF P8 submission timeliness checks JST calendar day without penalizing confirmation wait',
    (tester) async {
      ({String label, bool onTime})? onTimeResult;
      ({String label, bool onTime})? lateResult;
      await tester.pumpWidget(
        _wrap(
          Builder(
            builder: (context) {
              // Plan: 2026-11-10; Submitted: 2026-11-10 23:00 JST (14:00 UTC) -> On time
              onTimeResult = stageSubmissionTimeliness(
                context,
                DateTime(2026, 11, 10),
                DateTime.utc(2026, 11, 10, 14, 0),
              );
              // Plan: 2026-11-10; Submitted: 2026-11-11 01:00 JST (16:00 UTC Nov 10) -> Late
              lateResult = stageSubmissionTimeliness(
                context,
                DateTime(2026, 11, 10),
                DateTime.utc(2026, 11, 10, 16, 0),
              );
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(onTimeResult?.onTime, isTrue);
      expect(onTimeResult?.label, contains('2026-11-10'));
      expect(lateResult?.onTime, isFalse);
      expect(lateResult?.label, contains('2026-11-10'));
    },
  );

  for (final (locale, brightness, scale) in [
    (const Locale('zh'), Brightness.light, 1.0),
    (const Locale('ja'), Brightness.dark, 2.0),
  ]) {
    testWidgets(
      'Provider real workbench renders charts, queues, and hall reference filter ($locale $brightness ${scale}x)',
      (tester) async {
        tester.view.physicalSize = const Size(320, 760);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final repo = _ProviderWorkbenchRepo();
        final app = AppController(repo);
        addTearDown(app.dispose);
        await app.setLocale(locale);
        await tester.pumpWidget(
          _wrap(
            ApiWorkspace(app: app),
            locale: locale,
            brightness: brightness,
            scale: scale,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('provider-workbench')), findsOneWidget);
        expect(find.byKey(const Key('provider-analytics-card')), findsOneWidget);
        expect(
          find.byKey(const Key('provider-responsibility-chart')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('provider-pipeline-chart')), findsOneWidget);
        expect(find.text('REQ-6001'), findsOneWidget);
        expect(find.text('REQ-6002'), findsOneWidget);

        await tapKey(tester, 'provider-wait-admin');
        expect(find.text('REQ-6003'), findsOneWidget);

        await tapKey(tester, 'provider-open-hall');
        expect(find.byKey(const Key('api-item-hall-1')), findsOneWidget);
        expect(find.byKey(const Key('api-item-hall-2')), findsOneWidget);
        await tapKey(tester, 'hall-filter-references');
        expect(find.byKey(const Key('api-item-hall-1')), findsOneWidget);
        expect(find.byKey(const Key('api-item-hall-2')), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('OpcMilestoneTrack renders ring metric and 4 stage tiles safely', (
    tester,
  ) async {
    final board = ProjectMilestoneBoard(
      engagementId: 'e1',
      requestId: 'r1',
      policy: 'four_stage',
      engagementVersion: 1,
      engagementState: 'executing',
      agreementVersion: 1,
      canSubmitFinal: false,
      stages: [
        ProjectMilestone(
          id: 's1',
          key: 'prototype',
          rowVersion: 1,
          state: MilestoneState.completed,
          confirmationValid: true,
          recordedState: 'completed',
          submissions: const [],
          events: const [],
          planDate: DateTime(2026, 11, 10),
        ),
        ProjectMilestone(
          id: 's2',
          key: 'first_test',
          rowVersion: 1,
          state: MilestoneState.pendingConfirmation,
          confirmationValid: false,
          recordedState: 'pending_confirmation',
          submissions: const [],
          events: const [],
        ),
        ProjectMilestone(
          id: 's3',
          key: 'integration',
          rowVersion: 1,
          state: MilestoneState.notStarted,
          confirmationValid: false,
          recordedState: 'not_started',
          submissions: const [],
          events: const [],
        ),
        ProjectMilestone(
          id: 's4',
          key: 'launch_test',
          rowVersion: 1,
          state: MilestoneState.notStarted,
          confirmationValid: false,
          recordedState: 'not_started',
          submissions: const [],
          events: const [],
        ),
      ],
      changes: const [],
    );

    String? tapped;
    await tester.pumpWidget(
      _wrap(
        Scaffold(
          body: SingleChildScrollView(
            child: OpcMilestoneTrack(
              board: board,
              onTapStage: (key) => tapped = key,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1/4'), findsOneWidget);
    await tester.tap(find.textContaining('01'));
    expect(tapped, 'prototype');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'ApiProjectOverview renders both customer and provider agreement_confirm tasks without duplicate key crash',
    (tester) async {
      final tasks = [
        WorkbenchTask(
          requestId: 'r1',
          engagementId: 'e1',
          publicCode: 'REQ-9999',
          title: '条款待双方确认项目',
          kind: 'agreement_confirm',
          responsibleRole: 'customer',
          responsibleName: '客户A',
          actionTarget: 'agreement',
          version: 1,
        ),
        WorkbenchTask(
          requestId: 'r1',
          engagementId: 'e1',
          publicCode: 'REQ-9999',
          title: '条款待双方确认项目',
          kind: 'agreement_confirm',
          responsibleRole: 'provider',
          responsibleName: '承接者B',
          actionTarget: 'agreement',
          version: 1,
        ),
      ];
      await tester.pumpWidget(
        _wrap(
          Scaffold(
            body: SingleChildScrollView(
              child: ApiProjectOverview(
                board: null,
                tasks: tasks,
                onStage: (_) {},
                onTask: (_) {},
                onRetry: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('客户A'), findsOneWidget);
      expect(find.textContaining('承接者B'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
