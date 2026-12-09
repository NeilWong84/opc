import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opc_app/core/app_controller.dart';
import 'package:opc_app/core/theme.dart';
import 'package:opc_app/core/widgets.dart';
import 'package:opc_app/features/auth_page.dart';
import 'package:opc_app/l10n/app_localizations.dart';
import 'package:opc_app/main.dart';

import 'api_ui_test.dart' show LiveUiRepository;
import 'layout_audit_support.dart';

void main() {
  setUpAll(loadLayoutAuditFonts);
  for (final language in ['zh', 'ja']) {
    testWidgets(
      'configuration help scrolls in a short large-text view $language',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(640, 280);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final app = AppController(LiveUiRepository());
        addTearDown(app.dispose);
        await app.setLocale(Locale(language));
        await tester.pumpWidget(
          OpcApp(controller: app, configurationRequired: true),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final menu = find.byKey(const Key('language-menu'));
        await tester.ensureVisible(menu);
        await tester.pumpAndSettle();
        expect(menu.hitTestable(), findsOneWidget);
        final state = tester.state<ScrollableState>(
          find.byType(Scrollable).first,
        );
        expect(state.position.maxScrollExtent, greaterThan(0));
        for (final element in find.byType(Text).evaluate()) {
          final paragraph = element.renderObject! as RenderParagraph;
          expect(paragraph.didExceedMaxLines, isFalse);
        }
        await tester.tap(menu);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('language-ja')), findsOneWidget);
        expect(find.byKey(const Key('language-zh')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
    for (final legal in [false, true]) {
      testWidgets(
        'auth ${legal ? 'legal' : 'recovery'} sheet remains usable $language',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetPhysicalSize);
          for (final size in [const Size(320, 640), const Size(640, 280)]) {
            tester.view.physicalSize = size;
            final app = AppController(LiveUiRepository()..user = null);
            await app.setLocale(Locale(language));
            final s = lookupAppLocalizations(app.locale);
            await tester.pumpWidget(
              MaterialApp(
                locale: app.locale,
                supportedLocales: AppLocalizations.supportedLocales,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                theme: layoutAuditTheme(opcTheme(Brightness.dark)),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(2)),
                  child: child!,
                ),
                home: AuthPage(app: app),
              ),
            );
            await tester.pumpAndSettle();
            final trigger = find.text(legal ? s.authLegalTitle : s.authForgot);
            await tester.ensureVisible(trigger);
            await tester.pumpAndSettle();
            await tester.tap(trigger);
            await tester.pumpAndSettle();
            final sheet = find.byType(BottomSheet);
            expect(sheet, findsOneWidget);
            for (final element
                in find
                    .descendant(of: sheet, matching: find.byType(Text))
                    .evaluate()) {
              final paragraph = element.renderObject! as RenderParagraph;
              expect(paragraph.didExceedMaxLines, isFalse);
            }
            final close = find.descendant(
              of: sheet,
              matching: find.byType(PrimaryButton),
            );
            await tester.ensureVisible(close);
            await tester.pumpAndSettle();
            expect(close.hitTestable(), findsOneWidget);
            expect(tester.getSize(close).height, greaterThanOrEqualTo(48));
            await tester.tap(close);
            await tester.pumpAndSettle();
            expect(sheet, findsNothing);
            expect(tester.takeException(), isNull);
            await tester.pumpWidget(const SizedBox.shrink());
            app.dispose();
          }
        },
      );
    }
  }
}
