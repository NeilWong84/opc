import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opc_app/core/app_controller.dart';
import 'package:opc_app/core/theme.dart';
import 'package:opc_app/data/customer_overview.dart';
import 'package:opc_app/data/models.dart';
import 'package:opc_app/data/repository.dart';
import 'package:opc_app/features/api_customer_workbench.dart';
import 'package:opc_app/features/api_project_timeline.dart';
import 'package:opc_app/features/api_workbench_widgets.dart';
import 'package:opc_app/l10n/app_localizations.dart';

import 'api_ui_test.dart' show LiveUiRepository;
import 'layout_audit_support.dart';

const _longName =
    '非常に長い担当者名・客户服务负责人・'
    'long.responsible.person.without.spaces@example.international.co.jp';
const _longTitle =
    '予約管理システムの顧客データ連携と集計帳票の改善／'
    '客户车辆预约与人力资源集成管理系统的交付及验收范围完整说明／'
    'request-with-an-unbroken-identifier-and-full-original-title-1234567890';
const _largeCount = 123456789012;
final _fullMatrix =
    Platform.environment['OPC_WORKBENCH_LAYOUT_FULL'] == '1' ||
    Platform.environment['OPC_LAYOUT_FULL'] == '1';
final _representativeCases = {
  (320.0, 1.0, 'zh', Brightness.light),
  (320.0, 2.0, 'ja', Brightness.dark),
  (360.0, 1.5, 'zh', Brightness.dark),
  (360.0, 1.5, 'ja', Brightness.light),
  (411.0, 1.0, 'ja', Brightness.dark),
  (411.0, 2.0, 'zh', Brightness.light),
};

WorkbenchTask _task(String role, int index) => WorkbenchTask(
  requestId: 'request-1',
  engagementId: 'engagement-1',
  publicCode: 'REQ-20261111-$role-0000000000000000$index',
  title: '[$role-$index] $_longTitle',
  kind: 'delivery_review',
  responsibleRole: role,
  responsibleName: _longName,
  waitingSince: DateTime.utc(2026, 11, 11, 22, 59),
  stageKey: 'integration',
  version: 2147483647,
  confirmedCount: 3,
  confirmedStageKeys: ['first_test', 'integration', 'launch_test'],
  actionTarget: 'project',
);

WorkbenchTimelineEvent _event(int index) => WorkbenchTimelineEvent(
  eventId: 'event-$index',
  eventType: index.isEven ? 'stage_revision_requested' : 'unknown_future_event',
  occurredAt: DateTime.utc(2026, 11, 11, 22, 59),
  actorRole: 'provider',
  actorName: _longName,
  stageKey: 'integration',
  version: 2147483647,
  summary: index.isEven ? null : 'unknown_future_decision',
);

class _LayoutRepository extends LiveUiRepository
    implements WorkbenchRepository {
  _LayoutRepository({this.queueCount = _largeCount}) {
    user = const UserSession(
      id: 'customer-1',
      name: _longName,
      email: 'customer@example.test',
      role: UserRole.customer,
    );
    item = WorkItem(
      id: 'request-1',
      title: _longTitle,
      description: '客户原文',
      category: 'development',
      duration: '',
      status: WorkStatus.developing,
      ownerId: 'customer-1',
      providerId: 'provider-1',
      publicCode: 'REQ-20261111-000000000000000001',
      engagementId: 'engagement-1',
      createdAt: DateTime.utc(2026, 11, 11),
      messages: [
        ChatMessage(
          author: _longName,
          authorId: 'provider-1',
          text: '予約確認と情報連携のテストが完了しました。客户原文和所有附件将按确认范围保留。',
          sentAt: DateTime.utc(2026, 11, 11, 22, 59),
        ),
      ],
    );
  }

  final queueReads = <(String?, int)>[];
  final int queueCount;
  final timelineReads = <int>[];
  bool failTimeline = false;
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
    queueReads.add((responsibleRole, offset));
    return WorkbenchTaskPage(
      items: [_task(responsibleRole ?? 'customer', offset)],
      total: queueCount,
      limit: limit,
      offset: offset,
      counts: WorkbenchCounts(
        admin: queueCount,
        customer: queueCount,
        provider: queueCount,
      ),
    );
  }

  @override
  Future<WorkbenchTimelinePage> engagementTimeline(
    String engagementId, {
    int limit = 30,
    int offset = 0,
  }) async {
    timelineReads.add(offset);
    if (failTimeline) {
      throw const RepositoryException(
        'network_unavailable',
        'ignored-server-text',
      );
    }
    return WorkbenchTimelinePage(
      items: [_event(offset), _event(offset + 1)],
      total: _largeCount,
      limit: limit,
      offset: offset,
    );
  }
}

Widget _host(
  AppController app,
  Widget child,
  Brightness brightness,
  double scale,
) => MaterialApp(
  locale: app.locale,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  theme: layoutAuditTheme(opcTheme(brightness)),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: RepaintBoundary(
    key: const Key('audit-capture'),
    child: Scaffold(
      body: SingleChildScrollView(
        key: const Key('audit-scroll'),
        padding: const EdgeInsets.all(20),
        child: child,
      ),
    ),
  ),
);

void _assertTextGeometry(WidgetTester tester, double width, double scale) {
  for (final element in find.byType(RichText).evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    final text = paragraph.text.toPlainText();
    expect(paragraph.didExceedMaxLines, isFalse, reason: text);
    final painter =
        TextPainter(
          text: paragraph.text,
          textDirection: paragraph.textDirection,
          textScaler: paragraph.textScaler,
          locale: paragraph.locale,
          strutStyle: paragraph.strutStyle,
          textWidthBasis: paragraph.textWidthBasis,
          textHeightBehavior: paragraph.textHeightBehavior,
        )..layout(
          minWidth: paragraph.constraints.minWidth,
          maxWidth: paragraph.constraints.maxWidth,
        );
    expect(
      painter.height,
      lessThanOrEqualTo(paragraph.size.height + .1),
      reason: text,
    );
    final rect = paragraph.localToGlobal(Offset.zero) & paragraph.size;
    expect(rect.left, greaterThanOrEqualTo(-.1), reason: text);
    expect(rect.right, lessThanOrEqualTo(width + .1), reason: text);
    final isIcon = element.findAncestorWidgetOfExactType<Icon>() != null;
    if (!isIcon) {
      expect(
        paragraph.textScaler.scale(14),
        closeTo(14 * scale, .01),
        reason: text,
      );
    }
    for (var offset = 0; offset < text.length;) {
      final line = painter.getLineBoundary(TextPosition(offset: offset));
      if (line.end <= offset) break;
      // A line's selection includes trailing spaces, which may extend beyond
      // its painted glyphs. Trim those spaces before checking visible bounds.
      final end =
          line.start + text.substring(line.start, line.end).trimRight().length;
      for (final box in paragraph.getBoxesForSelection(
        TextSelection(baseOffset: line.start, extentOffset: end),
      )) {
        expect(box.left + rect.left, greaterThanOrEqualTo(-.1), reason: text);
        expect(
          box.right + rect.left,
          lessThanOrEqualTo(width + .1),
          reason: text,
        );
      }
      offset = line.end;
    }
    painter.dispose();
  }
  expect(tester.takeException(), isNull);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  final rect = tester.getRect(finder);
  expect(rect.width, greaterThanOrEqualTo(47.99));
  expect(rect.height, greaterThanOrEqualTo(47.99));
  expect(finder.hitTestable(), findsOneWidget);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _bottom(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  final scroll = tester.state<ScrollableState>(
    find
        .descendant(
          of: find.byKey(const Key('audit-scroll')),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  scroll.position.jumpTo(scroll.position.maxScrollExtent);
  await tester.pumpAndSettle();
  expect(scroll.position.pixels, closeTo(scroll.position.maxScrollExtent, .1));
  expect(tester.takeException(), isNull);
}

Future<void> _capture(WidgetTester tester, String name) async {
  final output = Platform.environment['OPC_WORKBENCH_LAYOUT_SHOTS'];
  if (output == null || output.isEmpty) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const Key('audit-capture')),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final directory = Directory(output)..createSync(recursive: true);
    File(
      '${directory.path}/$name.png',
    ).writeAsBytesSync(data!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  setUpAll(loadLayoutAuditFonts);
  testWidgets(
    'ordinary Japanese role counts stay complete and selected at 320dp 2x',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 740);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final semantics = tester.ensureSemantics();
      try {
        for (final count in [1, 123]) {
          final repo = _LayoutRepository(queueCount: count);
          final app = AppController(repo);
          await tester.pumpWidget(
            _host(
              app,
              ApiCustomerWorkbench(
                app: app,
                overview: CustomerOverview(repo.myRequests(), 'customer-1'),
                onTask: (_) async {},
                onOpen: (_, __) async {},
                onNewRequest: () {},
                onFilter: (_) {},
                onMessages: () {},
                onNotifications: () {},
                unreadNotifications: 0,
              ),
              Brightness.dark,
              2,
            ),
          );
          await tester.pumpAndSettle();
          _assertTextGeometry(tester, 320, 2);
          final provider = find.byKey(const Key('workbench-wait-provider'));
          final admin = find.byKey(const Key('workbench-wait-admin'));
          await tester.ensureVisible(provider);
          await tester.pumpAndSettle();
          expect(
            tester
                .getSemantics(provider)
                .getSemanticsData()
                .flagsCollection
                .isSelected,
            isTrue,
          );
          await _tap(tester, admin);
          _assertTextGeometry(tester, 320, 2);
          expect(
            tester
                .getSemantics(admin)
                .getSemanticsData()
                .flagsCollection
                .isSelected,
            isTrue,
          );
          expect(
            tester
                .getSemantics(provider)
                .getSemanticsData()
                .flagsCollection
                .isSelected,
            isFalse,
          );
          await tester.pumpWidget(const SizedBox.shrink());
          app.dispose();
        }
      } finally {
        semantics.dispose();
      }
    },
  );
  for (final width in [320.0, 360.0, 411.0]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      for (final language in ['zh', 'ja']) {
        for (final brightness in Brightness.values) {
          if (!_fullMatrix &&
              !_representativeCases.contains((
                width,
                scale,
                language,
                brightness,
              ))) {
            continue;
          }
          testWidgets(
            'workbench text geometry $width/$scale/$language/$brightness',
            (tester) async {
              tester.view.devicePixelRatio = 1;
              tester.view.physicalSize = Size(width, 740);
              addTearDown(tester.view.resetDevicePixelRatio);
              addTearDown(tester.view.resetPhysicalSize);
              final repo = _LayoutRepository();
              final app = AppController(repo);
              addTearDown(app.dispose);
              await app.setLocale(Locale(language));
              final shotCase =
                  (width == 320 &&
                      scale == 2 &&
                      language == 'ja' &&
                      brightness == Brightness.dark) ||
                  (width == 360 &&
                      scale == 1 &&
                      language == 'zh' &&
                      brightness == Brightness.light);
              final shotPrefix =
                  '${width.toInt()}-$scale-$language-${brightness.name}';
              var taps = 0;
              await tester.pumpWidget(
                _host(
                  app,
                  WorkbenchTaskCard(
                    task: _task('provider', 1),
                    onTap: () => taps++,
                  ),
                  brightness,
                  scale,
                ),
              );
              await tester.pumpAndSettle();
              if (shotCase) await _capture(tester, '$shotPrefix-task');
              _assertTextGeometry(tester, width, scale);
              expect(find.textContaining(_longName), findsOneWidget);
              await tester.tap(find.textContaining('[provider-1]'));
              expect(taps, 1);
              await _bottom(tester);

              await tester.pumpWidget(
                _host(
                  app,
                  ApiCustomerWorkbench(
                    app: app,
                    overview: CustomerOverview(repo.myRequests(), 'customer-1'),
                    onTask: (_) async {},
                    onOpen: (_, __) async {},
                    onNewRequest: () {},
                    onFilter: (_) {},
                    onMessages: () {},
                    onNotifications: () {},
                    unreadNotifications: _largeCount,
                  ),
                  brightness,
                  scale,
                ),
              );
              await tester.pumpAndSettle();
              if (shotCase) {
                await tester.ensureVisible(
                  find.byKey(const Key('workbench-wait-provider')),
                );
                await tester.pumpAndSettle();
                await _capture(tester, '$shotPrefix-home-wait');
              }
              _assertTextGeometry(tester, width, scale);
              expect(repo.timelineReads, isEmpty);
              await _tap(tester, find.byKey(const Key('workbench-mine-next')));
              _assertTextGeometry(tester, width, scale);
              await _tap(tester, find.byKey(const Key('workbench-mine-prev')));
              await _tap(tester, find.byKey(const Key('workbench-wait-admin')));
              _assertTextGeometry(tester, width, scale);
              await _tap(tester, find.byKey(const Key('workbench-wait-next')));
              _assertTextGeometry(tester, width, scale);
              await _bottom(tester);

              await tester.pumpWidget(
                _host(
                  app,
                  ApiProjectTimeline(
                    repository: repo,
                    app: app,
                    engagementId: 'engagement-1',
                    pageSize: 2,
                  ),
                  brightness,
                  scale,
                ),
              );
              await tester.pumpAndSettle();
              expect(repo.timelineReads, isEmpty);
              final title = find
                  .descendant(
                    of: find.byType(ExpansionTile),
                    matching: find.byType(Text),
                  )
                  .first;
              await tester.ensureVisible(title);
              await tester.tap(title);
              await tester.pumpAndSettle();
              _assertTextGeometry(tester, width, scale);
              expect(repo.timelineReads, [0]);
              if (shotCase) {
                await tester.ensureVisible(
                  find.byType(TimelineEventCard).first,
                );
                await tester.pumpAndSettle();
                await _capture(tester, '$shotPrefix-timeline');
              }
              expect(find.text('unknown_future_decision'), findsNothing);
              repo.failTimeline = true;
              await _tap(tester, find.byKey(const Key('timeline-more')));
              _assertTextGeometry(tester, width, scale);
              repo.failTimeline = false;
              await _tap(tester, find.byKey(const Key('timeline-retry')));
              _assertTextGeometry(tester, width, scale);
              await _tap(tester, find.byKey(const Key('timeline-previous')));
              _assertTextGeometry(tester, width, scale);
              await _bottom(tester);
              await tester.pumpWidget(const SizedBox.shrink());
            },
          );
        }
      }
    }
  }
}
