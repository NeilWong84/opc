import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:opc_app/core/app_controller.dart';
import 'package:opc_app/data/models.dart';
import 'package:opc_app/data/project_milestones.dart';
import 'package:opc_app/features/api_milestone_page.dart';
import 'package:opc_app/core/widgets.dart';

import 'api_repository_test.dart' show Server, engagementRow;
import 'api_ui_test.dart' show LiveUiRepository, host, tapKey;

const phaseKeys = ['prototype', 'first_test', 'integration', 'launch_test'];
Map<String, dynamic> phaseBoard({
  String policy = 'four_stage',
  String firstState = 'pending_confirmation',
}) => {
  'engagement_id': 'engagement-1',
  'request_id': 'request-1',
  'policy': policy,
  'engagement_version': 12,
  'engagement_state': 'executing',
  'agreement_version': 3,
  'can_submit_final': policy == 'legacy',
  'stages': policy == 'legacy'
      ? []
      : [
          for (var i = 0; i < 4; i++)
            {
              'id': 'stage-$i',
              'stage_key': phaseKeys[i],
              'position': i + 1,
              'row_version': 3,
              'state': i == 0 ? firstState : 'not_started',
              'recorded_state': i == 0 ? firstState : 'not_started',
              'plan_date': '2026-11-01',
              'started_at': i == 0 ? '2026-10-29T01:00:00Z' : null,
              'completed_at': null,
              'confirmation_valid': false,
              'current_submission_id': i == 0 ? 'sub-1' : null,
              'submitted_on_time': i == 0 ? true : null,
              'submissions': i == 0
                  ? [
                      {
                        'id': 'sub-1',
                        'version': 1,
                        'agreement_version': 3,
                        'assignment_id': 'assignment-1',
                        'artifact_version': 'fixed-build-1',
                        'summary': '本次固定成果原文',
                        'instructions': '按此版本逐项验证',
                        'repository_url': null,
                        'source_commit': null,
                        'submitted_by': 'provider-1',
                        'submitted_name': '担当者',
                        'submitted_at': '2026-10-29T02:00:00Z',
                        'files_available': true,
                        'files': [],
                        'decision': null,
                      },
                    ]
                  : [],
              'events': i == 0
                  ? [
                      {
                        'id': 'event-1',
                        'submission_id': 'sub-1',
                        'event_type': 'submitted',
                        'actor_id': 'provider-1',
                        'actor_role': 'provider',
                        'actor_name': '担当者',
                        'occurred_at': '2026-10-29T02:00:00Z',
                        'reason': '',
                      },
                    ]
                  : [],
            },
        ],
};

class StageRepository extends LiveUiRepository
    implements ProjectMilestoneRepository {
  Map<String, dynamic> data = phaseBoard();
  final actions = <String>[];
  bool conflict = false;
  @override
  Future<void> proposeMilestoneChange(
    ProjectMilestoneBoard b,
    String reason,
    List<String> affected,
  ) async {
    actions.add('propose:$reason:${affected.join(",")}');
  }

  @override
  Future<void> decideMilestoneChange(
    ProjectMilestoneBoard b,
    MilestoneChange change,
    String decision,
    String feedback,
  ) async {
    actions.add('change:$decision:${change.id}:$feedback');
  }

  @override
  Future<ProjectMilestoneBoard> projectMilestones(String engagementId) async {
    if (offline) {
      throw const RepositoryException('network_unavailable', 'offline');
    }
    return ProjectMilestoneBoard.fromJson(data);
  }

  @override
  Future<void> startMilestone(
    ProjectMilestoneBoard b,
    ProjectMilestone s,
  ) async {
    actions.add('start:${s.key}');
  }

  @override
  Future<void> submitMilestone(
    ProjectMilestoneBoard b,
    ProjectMilestone s,
    Map<String, dynamic> c,
  ) async {
    actions.add('submit:${s.key}');
  }

  @override
  Future<void> withdrawMilestone(
    ProjectMilestoneBoard b,
    ProjectMilestone s,
    String id,
    String reason,
  ) async {
    actions.add('withdraw:$id:$reason');
  }

  @override
  Future<void> decideMilestone(
    ProjectMilestoneBoard b,
    ProjectMilestone s,
    String id,
    String decision,
    String feedback,
  ) async {
    actions.add('$decision:$id:$feedback');
    if (conflict) {
      throw const RepositoryException('version_conflict', 'Changed');
    }
    final stage = (data['stages'] as List).first as Map<String, dynamic>;
    stage['state'] = decision == 'confirmed' ? 'completed' : 'revision';
    stage['recorded_state'] = stage['state'];
    stage['confirmation_valid'] = decision == 'confirmed';
  }
}

void main() {
  test(
    'stage projections keep calendar dates separate from actual UTC events',
    () {
      final board = ProjectMilestoneBoard.fromJson(phaseBoard());
      expect(board.stages.first.planDate, DateTime(2026, 11, 1));
      expect(
        board.stages.first.current!.submittedAt,
        DateTime.utc(2026, 10, 29, 2),
      );
      expect(board.stages.first.confirmationValid, false);
      expect(board.canSubmitFinal, false);
      expect(
        ProjectMilestoneBoard.fromJson(phaseBoard(policy: 'legacy')).stages,
        isEmpty,
      );
    },
  );

  test(
    'stage commands only refresh the current project and preserve lost-response idempotency',
    () async {
      final server = Server()..engagement = engagementRow();
      final repo = server.repo();
      await repo.login('x', 'y');
      var attempts = 0;
      server.override = (r) {
        if (r.method == 'GET' && r.url.path.endsWith('/milestones')) {
          return server.json(phaseBoard());
        }
        if (r.method == 'POST' &&
            r.url.path.endsWith('/prototype/submissions')) {
          if (attempts++ == 0) throw http.ClientException('lost response');
          return server.json({'stage_id': 'stage-0'}, 201);
        }
        return null;
      };
      final board = await repo.projectMilestones('engagement-1');
      final content = {
        'artifact_version': 'fixed-2',
        'summary': '新成果',
        'instructions': '核对说明',
        'file_ids': [],
      };
      server.requests.clear();
      await expectLater(
        repo.submitMilestone(board, board.stages.first, content),
        throwsA(isA<RepositoryException>()),
      );
      await repo.submitMilestone(board, board.stages.first, content);
      final posts = server.requests.where((r) => r.method == 'POST').toList();
      expect(posts, hasLength(2));
      expect(
        posts[0].headers['Idempotency-Key'],
        posts[1].headers['Idempotency-Key'],
      );
      expect(posts[0].body, posts[1].body);
      expect(jsonDecode(posts[1].body)['expected_version'], 3);
      expect(
        server.requests.any(
          (r) =>
              r.url.path.endsWith('/notifications') ||
              r.url.path.endsWith('/draft') ||
              r.url.path.endsWith('/mobile/requests'),
        ),
        false,
      );
    },
  );

  testWidgets(
    'customer confirms an explicit version through a separate confirmation dialog',
    (tester) async {
      final repo = StageRepository();
      final app = AppController(repo);
      await app.setLocale(const Locale('zh'));
      await tester.pumpWidget(
        host(app, ApiMilestonePage(app: app, engagementId: 'engagement-1')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('phase-start-prototype')), findsNothing);
      await tapKey(tester, 'phase-confirm-prototype');
      expect(repo.actions, isEmpty);
      expect(find.textContaining('不代表最终整体验收'), findsOneWidget);
      await tapKey(tester, 'phase-confirm-dialog');
      expect(repo.actions, ['confirmed:sub-1:']);
      expect(repo.accepted, 0);
      await tester.pumpWidget(const SizedBox());
      app.dispose();
    },
  );

  testWidgets(
    'return requires feedback and a conflict never creates a completed stage',
    (tester) async {
      final repo = StageRepository()..conflict = true;
      final app = AppController(repo);
      await app.setLocale(const Locale('zh'));
      await tester.pumpWidget(
        host(app, ApiMilestonePage(app: app, engagementId: 'engagement-1')),
      );
      await tester.pumpAndSettle();
      await tapKey(tester, 'phase-return-prototype');
      await tapKey(tester, 'phase-confirm-dialog');
      expect(repo.actions, isEmpty);
      await tester.enterText(
        find.byKey(const Key('phase-feedback')),
        '请补充异常页面',
      );
      await tapKey(tester, 'phase-confirm-dialog');
      expect(repo.actions, ['revision_requested:sub-1:请补充异常页面']);
      expect(
        (repo.data['stages'] as List).first['state'],
        'pending_confirmation',
      );
      await tester.pumpWidget(const SizedBox());
      app.dispose();
    },
  );

  testWidgets(
    'provider can prepare later stages but cannot confirm or submit ahead',
    (tester) async {
      final repo = StageRepository();
      repo.user = const UserSession(
        id: 'provider-1',
        name: '担当者',
        email: 'p@example.test',
        role: UserRole.provider,
        authorized: true,
      );
      final app = AppController(repo);
      await tester.pumpWidget(
        host(app, ApiMilestonePage(app: app, engagementId: 'engagement-1')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('phase-confirm-prototype')), findsNothing);
      expect(find.byKey(const Key('phase-withdraw-prototype')), findsOneWidget);
      expect(find.byKey(const Key('phase-start-launch_test')), findsOneWidget);
      expect(find.byKey(const Key('phase-submit-first_test')), findsNothing);
      await tester.pumpWidget(const SizedBox());
      app.dispose();
    },
  );

  testWidgets('legacy projects do not synthesize four completed stages', (
    tester,
  ) async {
    final repo = StageRepository()..data = phaseBoard(policy: 'legacy');
    final app = AppController(repo);
    await app.setLocale(const Locale('zh'));
    await tester.pumpWidget(
      host(app, ApiMilestonePage(app: app, engagementId: 'engagement-1')),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('未补造'), findsOneWidget);
    expect(find.byKey(const Key('phase-prototype')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    app.dispose();
  });

  testWidgets(
    'provider must list a completed stage and a reason before proposing a reopen',
    (tester) async {
      final repo = StageRepository()
        ..data = phaseBoard(firstState: 'completed');
      repo.user = const UserSession(
        id: 'provider-1',
        name: '担当者',
        email: 'p@example.test',
        role: UserRole.provider,
        authorized: true,
      );
      final app = AppController(repo);
      await app.setLocale(const Locale('zh'));
      await tester.pumpWidget(
        host(app, ApiMilestonePage(app: app, engagementId: 'engagement-1')),
      );
      await tester.pumpAndSettle();
      await tapKey(tester, 'phase-propose-change');
      await tapKey(tester, 'phase-change-confirm');
      expect(repo.actions, isEmpty);
      expect(find.byKey(const Key('phase-affect-first_test')), findsNothing);
      await tester.enterText(
        find.byKey(const Key('phase-change-reason')),
        '入口修改影响原型',
      );
      await tapKey(tester, 'phase-affect-prototype');
      expect(repo.actions, isEmpty);
      await tapKey(tester, 'phase-change-confirm');
      expect(repo.actions, ['propose:入口修改影响原型:prototype']);
      await tester.pumpWidget(const SizedBox());
      app.dispose();
    },
  );

  testWidgets(
    'customer explicitly approves the exact impact list through a separate dialog',
    (tester) async {
      final repo = StageRepository();
      repo.data['changes'] = [
        {
          'id': 'change-1',
          'status': 'pending',
          'can_approve': true,
          'can_reject': true,
          'reason': '影响原型入口',
          'proposed_name': '担当者',
          'proposed_at': '2026-10-29T03:00:00Z',
          'affected_stage_keys': ['prototype'],
          'decision': null,
        },
      ];
      final app = AppController(repo);
      await app.setLocale(const Locale('zh'));
      await tester.pumpWidget(
        host(app, ApiMilestonePage(app: app, engagementId: 'engagement-1')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('phase-propose-change')), findsNothing);
      await tapKey(tester, 'phase-approve-change');
      expect(repo.actions, isEmpty);
      expect(find.textContaining('未受影响阶段保留原确认'), findsOneWidget);
      await tapKey(tester, 'phase-change-confirm');
      expect(repo.actions, ['change:approved:change-1:']);
      await tester.pumpWidget(const SizedBox());
      app.dispose();
    },
  );

  for (final locale in ['zh', 'ja']) {
    testWidgets('phase cards fit 320px large text in $locale', (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final app = AppController(StageRepository());
      await app.setLocale(Locale(locale));
      await tester.pumpWidget(
        host(
          app,
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
            child: ApiMilestonePage(app: app, engagementId: 'engagement-1'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(PrimaryButton), findsWidgets);
      await tester.pumpWidget(const SizedBox());
      app.dispose();
    });
  }
}
