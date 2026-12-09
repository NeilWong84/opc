import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opc_app/core/app_controller.dart';
import 'package:opc_app/core/theme.dart';
import 'package:opc_app/data/mock_repository.dart';
import 'package:opc_app/data/models.dart';
import 'package:opc_app/data/repository.dart';
import 'package:opc_app/features/api_project_timeline.dart';
import 'package:opc_app/features/api_workbench_widgets.dart';
import 'package:opc_app/l10n/app_localizations.dart';
import 'package:opc_app/l10n/strings.dart';

import 'layout_audit_support.dart';

const kinds = [
  'request_review',
  'clarification',
  'publish',
  'proposal_confirm',
  'claim',
  'agreement_confirm',
  'stage_confirm',
  'stage_revise',
  'stage_prepare',
  'change_decide',
  'change_refresh',
  'final_prepare',
  'delivery_review',
  'delivery_publish',
  'waiting_delivery',
  'acceptance',
  'final_revise',
];
const targets = [
  'review',
  'publication',
  'proposal',
  'agreement',
  'milestone',
  'change',
  'delivery',
  'project',
];
const events = [
  'request_submitted',
  'request_revised',
  'review_compliance',
  'review_technical',
  'request_published',
  'request_unpublished',
  'claim_proposed',
  'agreement_confirmed',
  'engagement_claimed',
  'engagement_recorded',
  'engagement_reassigned',
  'agreement_revised',
  'stage_started',
  'stage_submitted',
  'stage_withdrawn',
  'stage_confirmed',
  'stage_revision_requested',
  'stage_reopened',
  'stage_change_proposed',
  'stage_change_decided',
  'schedule_revised',
  'delivery_submitted',
  'delivery_reviewed',
  'delivery_published',
  'delivery_withdrawn',
  'acceptance_decided',
  'engagement_cancelled',
];

WorkbenchTask task({
  String kind = 'stage_confirm',
  DateTime? since,
  int? count = 1,
}) => WorkbenchTask(
  requestId: 'r',
  engagementId: 'e',
  publicCode: 'REQ-20261111-00001',
  title: '顧客原文の予約管理システム／客户的完整需求标题',
  kind: kind,
  responsibleRole: 'provider',
  actionTarget: 'milestone',
  responsibleName: '長い担当者名と中文原文_担当者@example.co.jp',
  waitingSince: since,
  stageKey: 'first_test',
  version: 42,
  confirmedCount: count,
);

WorkbenchTimelineEvent event(
  String id, {
  String type = 'stage_submitted',
  String? summary,
}) => WorkbenchTimelineEvent(
  eventId: id,
  eventType: type,
  occurredAt: DateTime.utc(2026, 11, 11, 23, 50),
  actorRole: 'provider',
  actorName: '原文_$id',
  version: 42,
  stageKey: 'first_test',
  summary: summary,
);

WorkbenchTimelinePage page(String id, int offset, {int total = 2}) =>
    WorkbenchTimelinePage(
      items: [event(id)],
      total: total,
      limit: 1,
      offset: offset,
    );

class TimelineFake extends MockOpcRepository implements WorkbenchRepository {
  TimelineFake() : super(delay: Duration.zero);
  UserSession? user = const UserSession(
    id: 'u1',
    name: '顧客',
    email: 'u1@example.jp',
    role: UserRole.customer,
  );
  @override
  UserSession? get session => user;
  final calls = <(String, int, int)>[];
  late Future<WorkbenchTimelinePage> Function(String, int) read;
  @override
  Future<WorkbenchTimelinePage> engagementTimeline(
    String id, {
    int limit = 30,
    int offset = 0,
  }) {
    calls.add((id, limit, offset));
    return read(id, offset);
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
  }) => throw UnimplementedError();
}

// This capability test only invokes authenticated history reads.
class RemoteTimelineFake extends TimelineFake implements RemoteOpcRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget host(
  Widget child, {
  String locale = 'zh',
  bool dark = false,
  double scale = 1,
}) => MaterialApp(
  locale: Locale(locale),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  theme: layoutAuditTheme(opcTheme(dark ? Brightness.dark : Brightness.light)),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: Scaffold(
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: child,
    ),
  ),
);

void assertCompleteText(WidgetTester tester) {
  for (final element in find.byType(RichText).evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    expect(paragraph.didExceedMaxLines, isFalse);
    final painter =
        TextPainter(
          text: paragraph.text,
          textDirection: paragraph.textDirection,
          textScaler: paragraph.textScaler,
          locale: paragraph.locale,
          textWidthBasis: paragraph.textWidthBasis,
        )..layout(
          minWidth: paragraph.constraints.minWidth,
          maxWidth: paragraph.constraints.maxWidth,
        );
    expect(
      painter.height,
      lessThanOrEqualTo(paragraph.size.height + .1),
      reason: paragraph.text.toPlainText(),
    );
    painter.dispose();
    final rect = paragraph.localToGlobal(Offset.zero) & paragraph.size;
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(320.1));
  }
}

Future<void> tapVisible(WidgetTester tester, Key key) async {
  final finder = find.byKey(key);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadLayoutAuditFonts);
  for (final locale in ['zh', 'ja']) {
    testWidgets(
      'all service labels and domain-scoped decisions are translated $locale',
      (tester) async {
        late BuildContext context;
        await tester.pumpWidget(
          host(
            Builder(
              builder: (value) {
                context = value;
                return const SizedBox();
              },
            ),
            locale: locale,
          ),
        );
        final s = l10n(context);
        for (final kind in kinds) {
          expect(workbenchKindLabel(context, kind), isNot(s.wbKindUnknown));
          expect(workbenchKindLabel(context, kind), isNot(kind));
        }
        for (final target in targets) {
          expect(
            workbenchTargetLabel(context, target),
            isNot(s.wbTargetUnknown),
          );
        }
        for (final type in events) {
          expect(
            timelineEventLabel(context, type),
            isNot(s.timelineUnknownEvent),
          );
        }
        for (final role in ['admin', 'customer', 'provider']) {
          expect(workbenchRoleLabel(context, role), isNot(s.wbRoleUnknown));
        }
        for (final stage in [
          'prototype',
          'first_test',
          'integration',
          'launch_test',
        ]) {
          expect(workbenchStageLabel(context, stage), isNot(s.wbStageUnknown));
        }
        expect(workbenchKindLabel(context, 'future_secret'), s.wbKindUnknown);
        expect(
          workbenchTargetLabel(context, 'future_secret'),
          s.wbTargetUnknown,
        );
        expect(workbenchRoleLabel(context, 'future_secret'), s.wbRoleUnknown);
        expect(workbenchStageLabel(context, 'future_secret'), s.wbStageUnknown);
        expect(
          timelineEventLabel(context, 'future_secret'),
          s.timelineUnknownEvent,
        );
        expect(timelineSummaryLabel(context, 'stage_submitted', null), isNull);
        expect(
          timelineSummaryLabel(context, 'stage_submitted', 'approved'),
          s.timelineUnknownDecision,
        );
        expect(
          timelineSummaryLabel(context, 'acceptance_decided', 'approved'),
          s.timelineUnknownDecision,
        );
        expect(
          timelineSummaryLabel(context, 'stage_change_decided', 'approved'),
          s.timelineDecisionChangeApproved,
        );
        expect(
          timelineSummaryLabel(context, 'stage_change_decided', 'rejected'),
          s.timelineDecisionChangeRejected,
        );
        for (final (type, code) in [
          ('review_compliance', 'approved'),
          ('review_compliance', 'needs_info'),
          ('review_technical', 'rejected'),
          ('delivery_reviewed', 'approved'),
          ('delivery_reviewed', 'changes_requested'),
          ('delivery_reviewed', 'rejected'),
          ('acceptance_decided', 'accepted'),
          ('acceptance_decided', 'revision_requested'),
        ]) {
          expect(
            timelineSummaryLabel(context, type, code),
            isNot(s.timelineUnknownDecision),
          );
        }
        expect(
          workbenchTimeLabel(context, DateTime.utc(2026, 11, 11, 23, 50)),
          '2026/11/12 08:50 JST',
        );
        expect(workbenchTimeLabel(context, null), s.wbTimeUnknown);
        expect(
          s.apiConsultNotice.contains(locale == 'zh' ? '由后台记录' : '運営が記録'),
          isFalse,
        );
      },
    );

    for (final dark in [false, true]) {
      testWidgets(
        'full task and safe event text fit 320dp 2x $locale dark=$dark',
        (tester) async {
          tester.view.physicalSize = const Size(320, 800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          var taps = 0;
          await tester.pumpWidget(
            host(
              Column(
                children: [
                  WorkbenchTaskCard(task: task(), onTap: () => taps++),
                  const SizedBox(height: 20),
                  TimelineEventCard(
                    event: event(
                      'safe',
                      type: 'stage_change_decided',
                      summary: 'approved',
                    ),
                  ),
                  TimelineEventCard(
                    event: event(
                      'future',
                      type: 'server_secret_event',
                      summary: 'SECRET_BACKEND_FREE_TEXT',
                    ),
                  ),
                ],
              ),
              locale: locale,
              dark: dark,
              scale: 2,
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          assertCompleteText(tester);
          expect(find.text('SECRET_BACKEND_FREE_TEXT'), findsNothing);
          expect(find.text('server_secret_event'), findsNothing);
          await tester.tap(find.text(task().title));
          expect(taps, 1);
        },
      );
    }

    testWidgets(
      'public waiting delivery omits internal time/version and absent progress $locale',
      (tester) async {
        await tester.pumpWidget(
          host(
            WorkbenchTaskCard(
              task: task(
                kind: 'waiting_delivery',
                since: DateTime.utc(2026, 11, 11),
                count: null,
              ),
              onTap: () {},
            ),
            locale: locale,
          ),
        );
        final context = tester.element(find.byType(WorkbenchTaskCard));
        final s = l10n(context);
        expect(find.text(s.wbVersion(42)), findsNothing);
        expect(find.textContaining('2026/11/11'), findsNothing);
        expect(find.text(s.wbProgressUnknown), findsOneWidget);
        expect(find.text(s.wbTargetProject), findsOneWidget);
        expect(find.text(s.wbTargetMilestone), findsNothing);
      },
    );
  }

  testWidgets(
    'history loads only when expanded; pages replace and retry the failed offset',
    (tester) async {
      final repo = TimelineFake();
      var failNext = true;
      repo.read = (id, offset) async {
        if (offset == 1 && failNext) {
          failNext = false;
          throw const RepositoryException(
            'network_unavailable',
            'SECRET_ERROR',
          );
        }
        return page('record-$offset', offset);
      };
      await tester.pumpWidget(
        host(
          ApiProjectTimeline(repository: repo, engagementId: 'e', pageSize: 1),
        ),
      );
      expect(repo.calls, isEmpty);
      await tester.tap(find.byType(ExpansionTile));
      await tester.pumpAndSettle();
      expect(repo.calls, [('e', 1, 0)]);
      expect(find.byKey(const ValueKey('record-0')), findsOneWidget);
      await tapVisible(tester, const Key('timeline-more'));
      expect(find.byKey(const ValueKey('record-0')), findsNothing);
      expect(find.text('SECRET_ERROR'), findsNothing);
      expect(find.byKey(const Key('timeline-retry')), findsOneWidget);
      await tapVisible(tester, const Key('timeline-retry'));
      expect(find.byKey(const ValueKey('record-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('record-0')), findsNothing);
      await tapVisible(tester, const Key('timeline-previous'));
      expect(find.byKey(const ValueKey('record-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('record-1')), findsNothing);
      expect(repo.calls.map((call) => call.$3), [0, 1, 1, 0]);
    },
  );

  testWidgets('changing project and refresh key discard late records', (
    tester,
  ) async {
    final repo = TimelineFake();
    final old = Completer<WorkbenchTimelinePage>();
    repo.read = (id, offset) => id == 'old'
        ? old.future
        : Future.value(page('new-record', 0, total: 1));
    Widget view(String id, int refresh) => host(
      ApiProjectTimeline(
        key: const Key('history'),
        repository: repo,
        engagementId: id,
        refreshKey: refresh,
        initiallyExpanded: true,
      ),
    );
    await tester.pumpWidget(view('old', 0));
    await tester.pump();
    await tester.pumpWidget(view('new', 0));
    await tester.pumpAndSettle();
    old.complete(page('secret-old-record', 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('secret-old-record')), findsNothing);
    expect(find.byKey(const ValueKey('new-record')), findsOneWidget);
    await tester.pumpWidget(view('new', 1));
    await tester.pumpAndSettle();
    expect(repo.calls, [('old', 10, 0), ('new', 10, 0), ('new', 10, 0)]);
  });

  for (final withApp in [false, true]) {
    testWidgets(
      'remote history rejects logout/login late result app=$withApp',
      (tester) async {
        final repo = RemoteTimelineFake();
        final app = AppController(repo);
        addTearDown(app.dispose);
        final old = Completer<WorkbenchTimelinePage>();
        repo.read = (id, offset) => old.future;
        await tester.pumpWidget(
          host(
            ApiProjectTimeline(
              repository: repo,
              engagementId: 'e',
              app: withApp ? app : null,
              initiallyExpanded: true,
            ),
          ),
        );
        await tester.pump();
        repo.user = const UserSession(
          id: 'u2',
          name: '別顧客',
          email: 'u2@example.jp',
          role: UserRole.customer,
        );
        repo.read = (id, offset) async => page('new-user', 0, total: 1);
        if (withApp) app.syncSession();
        old.complete(page('old-user-secret', 0, total: 1));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('old-user-secret')), findsNothing);
        if (withApp) {
          expect(find.byKey(const ValueKey('new-user')), findsOneWidget);
        }
      },
    );
  }

  testWidgets('ordinary session clone keeps the pending history read', (
    tester,
  ) async {
    final repo = RemoteTimelineFake();
    final app = AppController(repo);
    addTearDown(app.dispose);
    final pending = Completer<WorkbenchTimelinePage>();
    repo.read = (id, offset) => pending.future;
    await tester.pumpWidget(
      host(
        ApiProjectTimeline(
          repository: repo,
          engagementId: 'e',
          app: app,
          initiallyExpanded: true,
        ),
      ),
    );
    await tester.pump();
    final old = repo.user!;
    repo.user = UserSession(
      id: old.id,
      name: old.name,
      email: old.email,
      role: old.role,
      active: old.active,
      authorized: old.authorized,
    );
    app.syncSession();
    pending.complete(page('same-account-record', 0, total: 1));
    await tester.pumpAndSettle();
    expect(repo.calls.length, 1);
    expect(find.byKey(const ValueKey('same-account-record')), findsOneWidget);
    app.syncSession();
    await tester.pumpAndSettle();
    expect(repo.calls.length, 1);
  });

  testWidgets('401 clears history and notifies application session boundary', (
    tester,
  ) async {
    final repo = RemoteTimelineFake();
    final app = AppController(repo);
    addTearDown(app.dispose);
    var notified = 0;
    app.addListener(() => notified++);
    repo.read = (id, offset) async {
      repo.user = null;
      throw const RepositoryException('unauthenticated', 'SECRET_401');
    };
    await tester.pumpWidget(
      host(
        ApiProjectTimeline(
          repository: repo,
          engagementId: 'e',
          app: app,
          initiallyExpanded: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(notified, greaterThan(0));
    expect(find.text('SECRET_401'), findsNothing);
    expect(find.byType(TimelineEventCard), findsNothing);
    expect(repo.calls.length, 1);
  });
}
