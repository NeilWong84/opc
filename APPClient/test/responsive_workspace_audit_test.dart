import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opc_app/core/app_controller.dart';
import 'package:opc_app/core/theme.dart';
import 'package:opc_app/core/widgets.dart';
import 'package:opc_app/data/models.dart';
import 'package:opc_app/features/api_workspace.dart';
import 'package:opc_app/features/auth_page.dart';
import 'package:opc_app/l10n/app_localizations.dart';

import 'api_ui_test.dart' show LiveUiRepository;
import 'layout_audit_support.dart';

const _email =
    'customer.long.department.information@example-international-company.jp';
const _name = '客户ご担当者・内部システム開発の利用確認用のお名前';
const _description =
    '客户原文需要完整保留。予約と顧客情報の管理、利用者権限、監査記録、'
    '初回テストと上线前の確認が必要です。長い日本語と中文説明を省略せず表示し、'
    '読み終わってから詳細画面とやり取りに進めるようにしてください。';

class _AuditRepository extends LiveUiRepository {
  bool empty = false;
  bool forbidden = false;

  _AuditRepository(UserRole role) {
    user = UserSession(
      id: role == UserRole.customer ? 'customer-1' : 'provider-1',
      name: _name,
      email: _email,
      role: role,
    );
    item = WorkItem(
      id: 'request-1',
      title: '顾客预约システムと権限管理の開発・長い原文のまま表示する案件',
      description: _description,
      category: 'development',
      duration: '',
      status: WorkStatus.developing,
      ownerId: 'customer-1',
      providerId: 'provider-1',
      engagementId: 'engagement-1',
      publicCode: 'REQ-20261027-000000001',
      createdAt: DateTime.utc(2026, 10, 27),
      messages: [
        ChatMessage(
          author: _email,
          authorId: 'provider-1',
          text: _description,
          sentAt: DateTime.utc(2026, 10, 27),
        ),
      ],
    );
  }

  @override
  List<WorkItem> myRequests() {
    if (forbidden) throw const RepositoryException('forbidden', 'No access');
    return empty ? [] : super.myRequests();
  }
}

Widget _host(AppController app, Widget child, double scale) => MaterialApp(
  locale: app.locale,
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  theme: layoutAuditTheme(opcTheme(Brightness.light)),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: child,
);

void _viewport(WidgetTester tester, double width) {
  tester.view.physicalSize = Size(width, 860);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void _completeParagraphs(WidgetTester tester, double width) {
  for (final element in find.byType(RichText).evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    if (!paragraph.hasSize || paragraph.size.isEmpty) continue;
    final text = paragraph.text.toPlainText();
    if (text.isEmpty || paragraph.text.style?.fontFamily == 'MaterialIcons') {
      continue;
    }
    expect(paragraph.didExceedMaxLines, isFalse, reason: text);
    // Reuse the incoming constraints. Intrinsic real-font widths can round down
    // by <0.01dp and spuriously add a line when used as a new layout constraint.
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
      lessThanOrEqualTo(paragraph.size.height + .5),
      reason: '$text must retain every line',
    );
    for (final line in painter.computeLineMetrics()) {
      expect(
        line.width,
        lessThanOrEqualTo(paragraph.size.width + .5),
        reason: '$text must stay inside its paragraph',
      );
    }
    painter.dispose();
    final bounds = paragraph.localToGlobal(Offset.zero) & paragraph.size;
    expect(bounds.left, greaterThanOrEqualTo(-.5), reason: text);
    expect(bounds.right, lessThanOrEqualTo(width + .5), reason: text);
  }
  expect(tester.takeException(), isNull);
}

void _completeAppearanceLabels(WidgetTester tester) {
  final selector = find.byType(ThemeModeSelector);
  expect(selector, findsOneWidget);
  final region = tester.getRect(selector);
  for (final mode in ThemeMode.values) {
    final option = find.byKey(Key('theme-mode-${mode.name}'));
    final buttonBounds = tester.getRect(option);
    expect(buttonBounds.height, greaterThanOrEqualTo(48));
    expect(buttonBounds.left, greaterThanOrEqualTo(region.left - .5));
    expect(buttonBounds.right, lessThanOrEqualTo(region.right + .5));
    final label = find.descendant(of: option, matching: find.byType(Text));
    expect(label, findsOneWidget);
    final paragraph = tester.renderObject<RenderParagraph>(label);
    expect(
      paragraph.getMaxIntrinsicWidth(double.infinity),
      lessThanOrEqualTo(paragraph.size.width + .5),
      reason: 'Appearance labels remain complete single lines',
    );
  }
}

void main() {
  setUpAll(loadLayoutAuditFonts);

  for (final language in ['zh', 'ja']) {
    for (final width in [320.0, 360.0, 411.0]) {
      for (final scale in [1.0, 1.3, 1.5, 2.0]) {
        testWidgets(
          'workspace geometry $language ${width.toInt()}dp scale$scale',
          (tester) async {
            _viewport(tester, width);
            for (final role in [UserRole.customer, UserRole.provider]) {
              final app = AppController(_AuditRepository(role));
              await app.setLocale(Locale(language));
              await tester.pumpWidget(
                _host(app, ApiWorkspace(app: app), scale),
              );
              await tester.pumpAndSettle();
              _completeParagraphs(tester, width);
              final navigation = tester.getRect(find.byType(NavigationBar));
              expect(navigation.height, lessThan(160));
              final profileIndex = role == UserRole.customer ? 3 : 4;
              await tester.tap(find.byKey(Key('tab-$profileIndex')));
              await tester.pumpAndSettle();
              expect(find.text(_email), findsNWidgets(2));
              _completeAppearanceLabels(tester);
              _completeParagraphs(tester, width);
              await tester.pumpWidget(const SizedBox.shrink());
              app.dispose();
            }
          },
        );
      }
    }

    testWidgets(
      'workspace list summarizes without making giant cards $language',
      (tester) async {
        _viewport(tester, 320);
        final app = AppController(_AuditRepository(UserRole.customer));
        addTearDown(app.dispose);
        await app.setLocale(Locale(language));
        await tester.pumpWidget(_host(app, ApiWorkspace(app: app), 2));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('tab-2')));
        await tester.pumpAndSettle();
        expect(find.text(_description), findsOneWidget);
        final summary = tester.widget<Text>(find.text(_description));
        expect(summary.maxLines, 3);
        expect(summary.overflow, TextOverflow.ellipsis);
        final summaryParagraph = tester.renderObject<RenderParagraph>(
          find.text(_description),
        );
        final painter = TextPainter(
          text: summaryParagraph.text,
          textDirection: summaryParagraph.textDirection,
          textScaler: summaryParagraph.textScaler,
          locale: summaryParagraph.locale,
          maxLines: summaryParagraph.maxLines,
          ellipsis: '\u2026',
        )..layout(maxWidth: summaryParagraph.size.width);
        expect(painter.computeLineMetrics().length, lessThanOrEqualTo(3));
        painter.dispose();
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.byKey(const Key('api-item-request-1')));
        await tester.tap(find.byKey(const Key('api-item-request-1')));
        await tester.pumpAndSettle();
        final original = find.byWidgetPredicate(
          (widget) => widget is SelectableText && widget.data == _description,
        );
        expect(original, findsWidgets);
        for (final element in original.evaluate()) {
          expect((element.widget as SelectableText).maxLines, isNull);
        }
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('short list content stays compact $language', (tester) async {
      _viewport(tester, 320);
      final repository = _AuditRepository(UserRole.customer);
      repository.item = WorkItem(
        id: 'request-1',
        title: '预约开发',
        description: '确认需求后开始。',
        category: 'development',
        duration: '',
        status: WorkStatus.reviewing,
        ownerId: 'customer-1',
        createdAt: DateTime.utc(2026, 10, 27),
      );
      final app = AppController(repository);
      addTearDown(app.dispose);
      await app.setLocale(Locale(language));
      await tester.pumpWidget(_host(app, ApiWorkspace(app: app), 1));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tab-2')));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(const Key('api-item-request-1'))).height,
        lessThan(210),
      );
      expect(tester.takeException(), isNull);
    });

    for (final state in ['empty', 'offline', 'forbidden']) {
      testWidgets('workspace $state remains readable $language', (
        tester,
      ) async {
        _viewport(tester, 320);
        final repository = _AuditRepository(UserRole.customer)
          ..empty = state == 'empty'
          ..offline = state == 'offline'
          ..forbidden = state == 'forbidden';
        final app = AppController(repository);
        addTearDown(app.dispose);
        await app.setLocale(Locale(language));
        await tester.pumpWidget(_host(app, ApiWorkspace(app: app), 2));
        await tester.pumpAndSettle();
        _completeParagraphs(tester, 320);
        final strings = lookupAppLocalizations(Locale(language));
        if (state == 'empty') {
          expect(find.text(strings.homeStart), findsOneWidget);
        } else {
          expect(
            find.text(
              state == 'offline'
                  ? strings.apiNetworkError
                  : strings.apiForbidden,
            ),
            findsOneWidget,
          );
          expect(find.text(repository.item.title), findsNothing);
          expect(find.text(strings.apiRetry), findsOneWidget);
        }
      });
    }

    for (final title in ['details', 'profile']) {
      for (final scale in [1.0, 2.0]) {
        testWidgets(
          'page header uses the full title width $language $title $scale',
          (tester) async {
            _viewport(tester, 320);
            final app = AppController(_AuditRepository(UserRole.customer));
            addTearDown(app.dispose);
            await app.setLocale(Locale(language));
            final strings = lookupAppLocalizations(Locale(language));
            var refreshed = 0;
            const refreshKey = Key('header-audit-refresh');
            await tester.pumpWidget(
              _host(
                app,
                OpcPage(
                  title: title == 'details'
                      ? strings.apiDetails
                      : strings.apiProfile,
                  actions: [
                    IconButton(
                      key: refreshKey,
                      onPressed: () => refreshed++,
                      tooltip: strings.apiRefresh,
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                  child: const Text('需求と協業の正文'),
                ),
                scale,
              ),
            );
            await tester.pumpAndSettle();
            final titleFinder = find.byKey(const Key('opc-page-title'));
            final paragraph = tester.renderObject<RenderParagraph>(titleFinder);
            expect(
              paragraph.getMaxIntrinsicWidth(double.infinity),
              lessThanOrEqualTo(paragraph.size.width + .5),
              reason:
                  'The title fits one complete line at its original font size',
            );
            final titleRect = tester.getRect(titleFinder);
            final actionRect = tester.getRect(find.byKey(refreshKey));
            expect(actionRect.width, greaterThanOrEqualTo(48));
            expect(actionRect.height, greaterThanOrEqualTo(48));
            if (paragraph.getMaxIntrinsicWidth(double.infinity) > 204) {
              expect(
                titleRect.top,
                greaterThanOrEqualTo(actionRect.bottom + 7.5),
              );
              expect(titleRect.left, closeTo(20, .5));
            } else {
              expect(titleRect.top, lessThan(actionRect.bottom));
            }
            _completeParagraphs(tester, 320);
            await tester.tap(find.byKey(refreshKey));
            await tester.pumpAndSettle();
            expect(refreshed, 1);
          },
        );
      }
    }

    for (final width in [320.0, 360.0]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets(
          'login and registration labels remain complete $language $width $scale',
          (tester) async {
            _viewport(tester, width);
            final app = AppController(
              _AuditRepository(UserRole.customer)..user = null,
            );
            addTearDown(app.dispose);
            await app.setLocale(Locale(language));
            await tester.pumpWidget(_host(app, AuthPage(app: app), scale));
            await tester.pumpAndSettle();
            await tester.enterText(
              find.byKey(const Key('login-email')),
              _email,
            );
            await tester.pumpAndSettle();
            _completeParagraphs(tester, width);
            final strings = lookupAppLocalizations(Locale(language));
            await tester.ensureVisible(find.text(strings.authRegister));
            await tester.tap(find.text(strings.authRegister));
            await tester.pumpAndSettle();
            _completeParagraphs(tester, width);
          },
        );
      }
    }
  }
}
