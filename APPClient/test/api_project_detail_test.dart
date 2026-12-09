import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opc_app/core/app_controller.dart';
import 'package:opc_app/core/widgets.dart';
import 'package:opc_app/data/models.dart';
import 'package:opc_app/data/project_milestones.dart';
import 'package:opc_app/data/repository.dart';
import 'package:opc_app/features/api_milestone_page.dart';
import 'package:opc_app/features/api_work_page.dart';

import 'api_ui_test.dart' show host, record, tapKey;
import 'project_milestone_test.dart' show StageRepository, phaseBoard;

WorkbenchTask task({
  String kind = 'stage_confirm',
  String target = 'milestone',
  String? stage = 'prototype',
  String? submission = 'sub-1',
  String? delivery,
  String? change,
  int? version = 1,
}) => WorkbenchTask(
  requestId: 'request-1',
  engagementId: 'engagement-1',
  publicCode: 'REQ-9001',
  title: '项目原文',
  kind: kind,
  responsibleRole: kind == 'waiting_delivery' ? 'admin' : 'customer',
  responsibleName: kind == 'waiting_delivery' ? null : '客户本人',
  waitingSince: DateTime.utc(2026, 11, 11, 4, 50),
  actionTarget: target,
  stageKey: stage,
  submissionId: submission,
  deliveryId: delivery,
  changeId: change,
  version: version,
  confirmedCount: 0,
);

class ProjectRepository extends StageRepository implements WorkbenchRepository {
  int itemReads = 0, boardReads = 0, taskReads = 0, fullReads = 0;
  final timelineOffsets = <int>[];
  List<WorkbenchTask> tasks = [task()];
  bool boardOffline = false;

  @override
  Future<void> refresh() async {
    fullReads++;
  }

  @override
  Future<WorkItem> refreshItem(String id) async {
    expect(id, 'request-1');
    itemReads++;
    return item;
  }

  @override
  Future<ProjectMilestoneBoard> projectMilestones(String id) async {
    expect(id, 'engagement-1');
    boardReads++;
    if (boardOffline) {
      throw const RepositoryException('network_unavailable', 'Offline');
    }
    return ProjectMilestoneBoard.fromJson(data);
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
    expect(engagementId, 'engagement-1');
    taskReads++;
    return WorkbenchTaskPage(
      items: tasks,
      total: tasks.length,
      limit: limit,
      offset: offset,
      counts: WorkbenchCounts(admin: 0, customer: tasks.length, provider: 0),
    );
  }

  @override
  Future<WorkbenchTimelinePage> engagementTimeline(
    String id, {
    int limit = 30,
    int offset = 0,
  }) async {
    expect(id, 'engagement-1');
    timelineOffsets.add(offset);
    return WorkbenchTimelinePage(
      items: [
        WorkbenchTimelineEvent(
          eventId: 'stage-confirmed',
          eventType: 'stage_confirmed',
          occurredAt: DateTime.utc(2026, 11, 11),
          actorRole: 'customer',
          stageKey: 'prototype',
          version: 2,
        ),
      ],
      total: 1,
      limit: limit,
      offset: offset,
    );
  }
}

Future<AppController> mount(
  WidgetTester tester,
  ProjectRepository repo, {
  WorkbenchTask? focus,
  String locale = 'zh',
}) async {
  final app = AppController(repo);
  addTearDown(app.dispose);
  await app.setLocale(Locale(locale));
  await tester.pumpWidget(
    host(app, ApiWorkPage(app: app, id: 'request-1', focus: focus)),
  );
  await tester.pumpAndSettle();
  return app;
}

void secondVersion(ProjectRepository repo) {
  final stage = (repo.data['stages'] as List).first as Map<String, dynamic>;
  final first = (stage['submissions'] as List).first as Map<String, dynamic>;
  first['summary'] = '第一版历史成果';
  first['decision'] = {
    'decision': 'revision_requested',
    'feedback': '请拦截时段冲突',
    'decided_name': '客户本人',
    'decided_at': '2026-11-10T02:00:00Z',
  };
  stage['submissions'] = [
    first,
    {
      ...first,
      'id': 'sub-2',
      'version': 2,
      'artifact_version': 'fixed-build-2',
      'summary': '第二版当前成果',
      'decision': null,
    },
  ];
  stage['current_submission_id'] = 'sub-2';
}

void main() {
  test(
    'change decision capabilities are explicit and absent values stay read-only',
    () {
      final old = MilestoneChange({'can_approve': false, 'can_reject': true});
      expect(old.canApprove, false);
      expect(old.canReject, true);
      expect(MilestoneChange({}).canApprove, false);
      expect(MilestoneChange({}).canReject, false);
    },
  );

  testWidgets(
    'outdated change focus offers rejection only from current server capabilities',
    (tester) async {
      final repo = ProjectRepository();
      repo.data['changes'] = [
        {
          'id': 'change-1',
          'status': 'pending',
          'can_approve': false,
          'can_reject': true,
          'reason': '旧协议下的阶段影响清单',
          'proposed_name': '担当者',
          'proposed_at': '2026-11-10T03:00:00Z',
          'affected_stage_keys': ['prototype'],
          'decision': null,
        },
      ];
      final focus = task(
        kind: 'change_decide',
        target: 'change',
        stage: null,
        submission: null,
        change: 'change-1',
      );
      repo.tasks = [focus];
      await mount(tester, repo, focus: focus);
      expect(find.byKey(const Key('phase-approve-change')), findsNothing);
      expect(find.byKey(const Key('phase-reject-change')), findsOneWidget);
      expect(find.byKey(const Key('phase-prototype')), findsNothing);
      expect(repo.actions, isEmpty);
      await tapKey(tester, 'phase-reject-change');
      await tapKey(tester, 'phase-change-confirm');
      expect(repo.actions, isEmpty);
      await tester.enterText(
        find.byKey(const Key('phase-change-reason')),
        '重新核对影响范围',
      );
      await tapKey(tester, 'phase-change-confirm');
      expect(repo.actions, ['change:rejected:change-1:重新核对影响范围']);
      expect(repo.fullReads, 0);
    },
  );

  testWidgets(
    'expanded timeline refresh stays on this engagement and reads current events again',
    (tester) async {
      final repo = ProjectRepository();
      await mount(tester, repo);
      await tester.ensureVisible(find.text('项目记录'));
      await tester.tap(find.text('项目记录'));
      await tester.pumpAndSettle();
      expect(repo.timelineOffsets, [0]);
      await tester.tap(find.byIcon(Icons.refresh).first);
      await tester.pumpAndSettle();
      expect(repo.itemReads, 2);
      expect(repo.taskReads, 2);
      expect(repo.boardReads, 2);
      expect(repo.timelineOffsets, [0, 0]);
      expect(repo.fullReads, 0);
    },
  );

  testWidgets(
    'provider final submission respects stage gate and legacy retains original final flow',
    (tester) async {
      final repo = ProjectRepository()
        ..user = const UserSession(
          id: 'provider-1',
          name: '担当者',
          email: 'provider@example.jp',
          role: UserRole.provider,
          authorized: true,
        );
      await mount(tester, repo);
      expect(find.byKey(const Key('api-open-delivery')), findsNothing);
      repo.data = phaseBoard(policy: 'legacy');
      await tester.tap(find.byIcon(Icons.refresh).first);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('api-open-delivery')), findsOneWidget);
      expect(repo.fullReads, 0);
    },
  );

  testWidgets(
    'overview reads only this item, queue and board once; phase opens without second board read',
    (tester) async {
      final repo = ProjectRepository();
      await mount(tester, repo);
      expect(find.text('项目概览'), findsOneWidget);
      expect(find.byKey(const Key('project-stage-prototype')), findsOneWidget);
      expect(find.textContaining('0 / 4'), findsOneWidget);
      expect(repo.itemReads, 1);
      expect(repo.taskReads, 1);
      expect(repo.boardReads, 1);
      expect(repo.fullReads, 0);
      expect(repo.timelineOffsets, isEmpty);
      await tapKey(tester, 'project-open-prototype');
      expect(find.byKey(const Key('phase-prototype')), findsOneWidget);
      expect(find.byKey(const Key('phase-first_test')), findsNothing);
      expect(repo.boardReads, 1);
      expect(repo.actions, isEmpty);
    },
  );

  testWidgets(
    'stale task opens exact old submission and cannot confirm current version accidentally',
    (tester) async {
      final repo = ProjectRepository();
      secondVersion(repo);
      repo.tasks = [task(submission: 'sub-2', version: 2)];
      await mount(tester, repo, focus: task());
      expect(find.byType(ApiMilestonePage), findsOneWidget);
      expect(find.text('第一版历史成果'), findsWidgets);
      expect(find.text('第二版当前成果'), findsNothing);
      final button = tester.widget<PrimaryButton>(
        find.byKey(const Key('phase-confirm-prototype')),
      );
      expect(button.onPressed, isNull);
      expect(repo.actions, isEmpty);
      await tapKey(tester, 'phase-back-overview');
      expect(find.text('第二版当前成果'), findsOneWidget);
      await tapKey(tester, 'phase-confirm-prototype');
      await tapKey(tester, 'phase-confirm-dialog');
      expect(repo.actions, ['confirmed:sub-2:']);
      expect(repo.accepted, 0);
      expect(repo.fullReads, 0);
    },
  );

  testWidgets(
    'unavailable task submission does not turn into an enabled current decision',
    (tester) async {
      final repo = ProjectRepository();
      await mount(tester, repo, focus: task(submission: 'removed-submission'));
      expect(find.textContaining('该待办已更新'), findsOneWidget);
      expect(find.byKey(const Key('phase-confirm-prototype')), findsNothing);
      expect(find.byKey(const Key('phase-prototype')), findsNothing);
      expect(find.byKey(const Key('phase-first_test')), findsNothing);
      expect(find.byKey(const Key('phase-propose-change')), findsNothing);
      expect(repo.actions, isEmpty);
      await tapKey(tester, 'phase-back-overview');
      expect(find.byKey(const Key('phase-prototype')), findsOneWidget);
      expect(find.byKey(const Key('phase-confirm-prototype')), findsOneWidget);
    },
  );

  testWidgets(
    'customer waiting delivery exposes no unpublished artifact, version or internal time',
    (tester) async {
      final repo = ProjectRepository()
        ..item = record(
          state: 'internal_review',
          deliveries: const [
            Delivery(
              id: 'secret-final',
              version: 87,
              sourceName: 'secret.zip',
              sourceRef: 'private-hash',
              guideName: '秘密使用说明',
              testName: '内部质检报告',
              note: '不得公开的交付内容',
            ),
          ],
        )
        ..tasks = [
          task(
            kind: 'waiting_delivery',
            target: 'project',
            stage: null,
            submission: null,
            version: 87,
          ),
        ];
      repo.data = phaseBoard(policy: 'legacy');
      await mount(tester, repo);
      expect(find.textContaining('等待最终交付'), findsWidgets);
      expect(find.textContaining('内部检查中'), findsNothing);
      expect(find.textContaining('87'), findsNothing);
      expect(find.textContaining('2026/11/11 13:50'), findsNothing);
      expect(find.text('不得公开的交付内容'), findsNothing);
      expect(find.text('内部质检报告'), findsNothing);
      expect(find.byKey(const Key('api-accept-delivery')), findsNothing);
      expect(repo.timelineOffsets, isEmpty);
    },
  );

  testWidgets(
    'legacy is explicit without fabricated confirmations; failed board has retry',
    (tester) async {
      final repo = ProjectRepository()
        ..data = phaseBoard(policy: 'legacy')
        ..tasks = [];
      await mount(tester, repo);
      expect(find.textContaining('历史项目'), findsOneWidget);
      expect(find.textContaining('4 / 4'), findsNothing);
      expect(find.byKey(const Key('project-stage-prototype')), findsNothing);
      repo.boardOffline = true;
      await tester.tap(find.byIcon(Icons.refresh).first);
      await tester.pumpAndSettle();
      expect(find.textContaining('历史项目'), findsNothing);
      expect(find.byKey(const Key('project-stage-prototype')), findsNothing);
      expect(find.text('重试'), findsOneWidget);
      expect(repo.fullReads, 0);
    },
  );

  for (final locale in ['zh', 'ja']) {
    testWidgets(
      'project and precise phase keep full content at 320dp 2x $locale',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final repo = ProjectRepository();
        final app = AppController(repo);
        addTearDown(app.dispose);
        await app.setLocale(Locale(locale));
        await tester.pumpWidget(
          host(
            app,
            Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(2)),
                child: ApiWorkPage(app: app, id: 'request-1'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tapKey(tester, 'project-open-prototype');
        expect(tester.takeException(), isNull);
        expect(find.textContaining('0 / 4'), findsNothing);
        expect(find.byKey(const Key('phase-propose-change')), findsNothing);
        expect(find.text('本次固定成果原文'), findsOneWidget);
        final status = find.descendant(
          of: find.byKey(const Key('phase-status-prototype')),
          matching: find.byType(Text),
        );
        final paragraph = tester.renderObject<RenderParagraph>(status);
        final painter = TextPainter(
          text: paragraph.text,
          textDirection: paragraph.textDirection,
          textScaler: paragraph.textScaler,
          locale: paragraph.locale,
          strutStyle: paragraph.strutStyle,
          textHeightBehavior: paragraph.textHeightBehavior,
        )..layout(maxWidth: paragraph.constraints.maxWidth);
        expect(painter.height, lessThanOrEqualTo(paragraph.size.height + .1));
        expect(paragraph.didExceedMaxLines, isFalse);
        painter.dispose();
        await tapKey(tester, 'phase-confirm-prototype');
        expect(tester.takeException(), isNull);
        expect(repo.actions, isEmpty);
      },
    );
  }
}
