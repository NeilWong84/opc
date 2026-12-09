import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opc_app/core/app_controller.dart';
import 'package:opc_app/core/theme.dart';
import 'package:opc_app/data/models.dart';
import 'package:opc_app/data/project_milestones.dart';
import 'package:opc_app/features/api_milestone_page.dart';
import 'package:opc_app/features/api_work_page.dart';
import 'package:opc_app/data/workbench_models.dart';
import 'package:opc_app/l10n/app_localizations.dart';
import 'package:opc_app/l10n/strings.dart';

import 'api_project_detail_test.dart' show ProjectRepository;
import 'api_ui_test.dart' show tapKey;
import 'layout_audit_support.dart';

Widget _host(AppController app, Widget page, Brightness brightness) =>
    MaterialApp(
      locale: app.locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: layoutAuditTheme(opcTheme(brightness)),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(2)),
        child: child!,
      ),
      home: RepaintBoundary(
        key: const Key('project-audit-capture'),
        child: page,
      ),
    );

const _longText = '客户需要逐项核对预约时段冲突、原始记录和完整测试证据。日本語の長い説明も省略せず、変更点と確認方法をすべて表示します。';
final _body = List.filled(5, _longText).join('\n');
final _artifact = List.filled(5, '予約管理_修正版_版本ABC123').join('_');

void _allTextFits(WidgetTester tester) {
  for (final element in find.byType(RichText).evaluate()) {
    final p = element.renderObject! as RenderParagraph;
    if (!p.hasSize || p.size.isEmpty) continue;
    expect(p.didExceedMaxLines, false, reason: p.text.toPlainText());
    final painter =
        TextPainter(
          text: p.text,
          textDirection: p.textDirection,
          textScaler: p.textScaler,
          locale: p.locale,
          strutStyle: p.strutStyle,
          textWidthBasis: p.textWidthBasis,
          textHeightBehavior: p.textHeightBehavior,
        )..layout(
          minWidth: p.constraints.minWidth,
          maxWidth: p.constraints.maxWidth,
        );
    expect(
      painter.height,
      lessThanOrEqualTo(p.size.height + .1),
      reason: p.text.toPlainText(),
    );
    painter.dispose();
  }
  for (final element in find.byType(EditableText).evaluate()) {
    final widget = element.widget as EditableText;
    if (!widget.readOnly ||
        widget.maxLines != null ||
        widget.controller.text.isEmpty) {
      continue;
    }
    final state = (element as StatefulElement).state as EditableTextState;
    final render = state.renderEditable;
    final end = render.getLocalRectForCaret(
      TextPosition(offset: widget.controller.text.length),
    );
    expect(
      end.bottom,
      lessThanOrEqualTo(render.size.height + 1),
      reason: widget.controller.text,
    );
  }
  expect(tester.takeException(), isNull);
}

Future<void> _capture(WidgetTester tester, String name) async {
  if (!hasAuditFont) return;
  await tester.pump();
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const Key('project-audit-capture')),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1.5);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final file = File('test_artifacts/layout-recheck-20261111/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
  });
}

Future<AppController> _pumpPage(
  WidgetTester tester,
  ProjectRepository repo,
  String language,
  Brightness brightness,
  Widget Function(AppController) page,
) async {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final app = AppController(repo);
  addTearDown(app.dispose);
  await app.setLocale(Locale(language));
  await tester.pumpWidget(_host(app, page(app), brightness));
  await tester.pumpAndSettle();
  return app;
}

void _longBoard(ProjectRepository repo) {
  final stage = (repo.data['stages'] as List).first as Map<String, dynamic>;
  final sub = (stage['submissions'] as List).first as Map<String, dynamic>;
  sub['artifact_version'] = _artifact;
  sub['summary'] = _body;
  sub['instructions'] = _longText;
  sub['submitted_name'] = _longText;
  sub['repository_url'] =
      'https://example.jp/repository/${'abcdef0123456789' * 12}';
  sub['source_commit'] = 'a' * 64;
}

void _fullParagraph(WidgetTester tester, String text) {
  final target = find.text(text).last;
  expect(target, findsOneWidget);
  final p = tester.renderObject<RenderParagraph>(
    find.descendant(of: target, matching: find.byType(RichText)).last,
  );
  expect(p.didExceedMaxLines, false, reason: 'Clipped label: $text');
  final painter = TextPainter(
    text: p.text,
    textDirection: p.textDirection,
    textScaler: p.textScaler,
    locale: p.locale,
    strutStyle: p.strutStyle,
    textHeightBehavior: p.textHeightBehavior,
    textWidthBasis: p.textWidthBasis,
  )..layout(minWidth: p.constraints.minWidth, maxWidth: p.constraints.maxWidth);
  expect(
    painter.height,
    lessThanOrEqualTo(p.size.height + .1),
    reason: 'Clipped height: $text',
  );
  painter.dispose();
}

void main() {
  setUpAll(loadLayoutAuditFonts);
  for (final language in ['zh', 'ja']) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'stage submission labels remain complete at 320dp 2x $language $brightness',
        (tester) async {
          tester.view.physicalSize = const Size(320, 640);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final repo = ProjectRepository()
            ..user = const UserSession(
              id: 'provider-1',
              name: '担当者',
              email: 'provider@example.jp',
              role: UserRole.provider,
              authorized: true,
            );
          final app = AppController(repo);
          addTearDown(app.dispose);
          await app.setLocale(Locale(language));
          final board = ProjectMilestoneBoard.fromJson(repo.data);
          await tester.pumpWidget(
            _host(
              app,
              ApiStageSubmissionPage(
                app: app,
                board: board,
                stage: board.stages.first,
              ),
              brightness,
            ),
          );
          await tester.pumpAndSettle();
          final s = l10n(tester.element(find.byType(ApiStageSubmissionPage)));
          for (final label in [
            s.phaseArtifactVersion,
            s.phaseSummary,
            s.phaseInstructions,
            s.phaseRepository,
            s.phaseCommit,
          ]) {
            _fullParagraph(tester, label);
          }
          _allTextFits(tester);
          if (language == 'ja') {
            await _capture(tester, 'stage-form-ja-${brightness.name}-top');
          }
          await tester.enterText(
            find.byKey(const Key('phase-artifact-version')),
            'A👩‍💻e\u0301',
          );
          await tester.pumpAndSettle();
          expect(find.text('3/200'), findsOneWidget);
          _fullParagraph(tester, '3/200');
          await tester.ensureVisible(find.text(s.phaseRepository));
          await tester.pumpAndSettle();
          if (language == 'ja') {
            await _capture(
              tester,
              'stage-form-ja-${brightness.name}-repository',
            );
          }
          expect(tester.takeException(), isNull);
        },
      );
      testWidgets(
        'long stage artifact, version history and return action fit 320dp 2x $language $brightness',
        (tester) async {
          final repo = ProjectRepository();
          _longBoard(repo);
          await _pumpPage(
            tester,
            repo,
            language,
            brightness,
            (app) => ApiMilestonePage(
              app: app,
              engagementId: 'engagement-1',
              stageKey: 'prototype',
            ),
          );
          _allTextFits(tester);
          expect(find.text(_body), findsOneWidget);
          final history = find.byType(ExpansionTile).first;
          await tester.ensureVisible(history);
          await tester.tap(
            find.descendant(of: history, matching: find.byType(ListTile)).first,
          );
          await tester.pumpAndSettle();
          _allTextFits(tester);
          final versionTile = find
              .descendant(
                of: find.byKey(const Key('phase-history-sub-1')),
                matching: find.byType(ListTile),
              )
              .first;
          await tester.ensureVisible(versionTile);
          final versionRect = tester.getRect(versionTile);
          // A complete long version label can exceed one viewport. Its first
          // visible line remains a real expansion target; its center may not.
          await tester.tapAt(
            Offset(versionRect.left + 12, versionRect.top + 12),
          );
          await tester.pumpAndSettle();
          expect(find.text(_body), findsNWidgets(2));
          _allTextFits(tester);
          await tapKey(tester, 'phase-return-prototype');
          tester.view.viewInsets = const FakeViewPadding(bottom: 260);
          addTearDown(tester.view.resetViewInsets);
          await tester.pumpAndSettle();
          final s = l10n(tester.element(find.byType(AlertDialog)));
          _fullParagraph(tester, s.phaseReason);
          _allTextFits(tester);
          await tester.enterText(
            find.byKey(const Key('phase-feedback')),
            _longText,
          );
          _allTextFits(tester);
          await tapKey(tester, 'phase-confirm-dialog');
          expect(repo.actions.single, startsWith('revision_requested:sub-1:'));
        },
      );
      testWidgets(
        'long change proposal and reject dialog preserve labels/actions at 320dp 2x $language $brightness',
        (tester) async {
          final repo = ProjectRepository();
          repo.data['changes'] = [
            {
              'id': 'change-long',
              'status': 'pending',
              'can_approve': true,
              'can_reject': true,
              'reason': _body,
              'proposed_name': _longText,
              'proposed_at': '2039-12-31T23:59:00Z',
              'affected_stage_keys': [
                'prototype',
                'first_test',
                'integration',
                'launch_test',
              ],
              'decision': null,
            },
          ];
          await _pumpPage(
            tester,
            repo,
            language,
            brightness,
            (app) => ApiMilestonePage(
              app: app,
              engagementId: 'engagement-1',
              changeId: 'change-long',
            ),
          );
          _allTextFits(tester);
          await tapKey(tester, 'phase-reject-change');
          tester.view.viewInsets = const FakeViewPadding(bottom: 260);
          addTearDown(tester.view.resetViewInsets);
          await tester.pumpAndSettle();
          final s = l10n(tester.element(find.byType(AlertDialog)));
          _fullParagraph(tester, s.phaseReason);
          _allTextFits(tester);
          await tester.enterText(
            find.byKey(const Key('phase-change-reason')),
            _longText,
          );
          await tapKey(tester, 'phase-change-confirm');
          expect(
            repo.actions.single,
            startsWith('change:rejected:change-long:'),
          );
        },
      );
      testWidgets(
        'project overview long names, dates, terms and chat remain complete at 320dp 2x $language $brightness',
        (tester) async {
          final repo = ProjectRepository();
          _longBoard(repo);
          repo.tasks = [
            WorkbenchTask(
              requestId: 'request-1',
              engagementId: 'engagement-1',
              publicCode: 'REQ-9001',
              title: _longText,
              kind: 'stage_confirm',
              responsibleRole: 'customer',
              responsibleName: _longText,
              actionTarget: 'milestone',
              stageKey: 'prototype',
              submissionId: 'sub-1',
              version: 12345,
              waitingSince: DateTime.utc(2039, 12, 31, 23, 59),
            ),
          ];
          repo.item = WorkItem(
            id: 'request-1',
            title: _longText,
            description: _body,
            category: 'development',
            duration: '2039-12-31',
            status: WorkStatus.developing,
            ownerId: 'customer-1',
            providerId: 'provider-1',
            engagementId: 'engagement-1',
            createdAt: DateTime.utc(2026, 11, 11),
            agreementVersion: 12345,
            agreementTerms: _body,
            dueAt: DateTime.utc(2039, 12, 31, 23, 59),
            customerSchedule: RequestSchedule(
              completionDate: DateTime(2039, 12, 31),
            ),
            scope: {
              'included_scope': _body,
              'acceptance_criteria': [_longText],
            },
            messages: [
              ChatMessage(
                author: _longText,
                text: _body,
                sentAt: DateTime.utc(2039, 12, 31, 23, 59),
              ),
            ],
          );
          final app = await _pumpPage(
            tester,
            repo,
            language,
            brightness,
            (app) => ApiWorkPage(app: app, id: 'request-1'),
          );
          _allTextFits(tester);
          final s = l10n(tester.element(find.byType(ApiWorkPage)));
          await tester.ensureVisible(find.text(s.projectScopeTerms));
          await tester.tap(find.text(s.projectScopeTerms));
          await tester.pumpAndSettle();
          _allTextFits(tester);
          await tester.ensureVisible(
            find.byKey(const Key('api-message-input')),
          );
          await tester.enterText(
            find.byKey(const Key('api-message-input')),
            'A👩‍💻e\u0301',
          );
          await tester.pumpAndSettle();
          _fullParagraph(tester, '3/2000');
          _allTextFits(tester);
          expect(app.repository, same(repo));
        },
      );
      testWidgets(
        'provider change checkboxes and withdrawal remain usable at 320dp 2x $language $brightness',
        (tester) async {
          final repo = ProjectRepository()
            ..user = const UserSession(
              id: 'provider-1',
              name: '担当者',
              email: 'provider@example.jp',
              role: UserRole.provider,
              authorized: true,
            );
          final first =
              (repo.data['stages'] as List).first as Map<String, dynamic>;
          first['recorded_state'] = 'completed';
          first['state'] = 'completed';
          first['confirmation_valid'] = true;
          for (final raw in (repo.data['stages'] as List).skip(1)) {
            final stage = raw as Map<String, dynamic>;
            stage['recorded_state'] = 'in_progress';
            stage['state'] = 'in_progress';
          }
          await _pumpPage(
            tester,
            repo,
            language,
            brightness,
            (app) => ApiMilestonePage(app: app, engagementId: 'engagement-1'),
          );
          _allTextFits(tester);
          await tapKey(tester, 'phase-propose-change');
          _allTextFits(tester);
          await tapKey(tester, 'phase-affect-prototype');
          await tester.enterText(
            find.byKey(const Key('phase-change-reason')),
            _longText,
          );
          await tapKey(tester, 'phase-change-confirm');
          expect(repo.actions.single, startsWith('propose:'));
          first['recorded_state'] = 'pending_confirmation';
          first['state'] = 'pending_confirmation';
          first['confirmation_valid'] = false;
          await tester.tap(find.byIcon(Icons.refresh).first);
          await tester.pumpAndSettle();
          await tapKey(tester, 'phase-withdraw-prototype');
          _allTextFits(tester);
          await tester.enterText(
            find.byKey(const Key('phase-feedback')),
            _longText,
          );
          await tapKey(tester, 'phase-confirm-dialog');
          expect(repo.actions.last, startsWith('withdraw:sub-1:'));
        },
      );
    }
  }
}
