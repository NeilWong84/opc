import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opc_app/core/app_controller.dart';
import 'package:opc_app/data/models.dart';
import 'package:opc_app/features/api_workspace.dart';
import 'api_ui_test.dart' show LiveUiRepository, host;

void main() {
  for (final language in ['ja', 'zh']) {
    testWidgets(
      'five navigation labels remain intact at large text: $language',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        for (final role in UserRole.values) {
          final repository = LiveUiRepository()
            ..user = UserSession(
              id: role == UserRole.customer ? 'customer-1' : 'provider-1',
              name: '表示確認',
              email: 'layout@example.jp',
              role: role,
              authorized: true,
            );
          final app = AppController(repository);
          addTearDown(app.dispose);
          await app.setLocale(Locale(language));
          for (final width in [320.0, 360.0, 411.0]) {
            tester.view.physicalSize = Size(width, 844);
            await tester.pumpWidget(
              host(app, ApiWorkspace(key: ValueKey('$role-$width'), app: app)),
            );
            await tester.pumpAndSettle();
            final bar = find.byType(NavigationBar);
            expect(
              find.descendant(
                of: bar,
                matching: find.byType(NavigationDestination),
              ),
              findsNWidgets(5),
            );
            for (final element
                in find
                    .descendant(of: bar, matching: find.byType(Text))
                    .evaluate()) {
              final paragraph = element.renderObject! as RenderParagraph;
              final painter = TextPainter(
                text: paragraph.text,
                textDirection: paragraph.textDirection,
                textScaler: paragraph.textScaler,
                locale: paragraph.locale,
              )..layout(maxWidth: paragraph.size.width);
              expect(
                painter.computeLineMetrics(),
                hasLength(1),
                reason: paragraph.text.toPlainText(),
              );
              expect(
                painter.height,
                lessThanOrEqualTo(paragraph.size.height + .1),
              );
              painter.dispose();
            }
            expect(tester.takeException(), isNull);
          }
        }
      },
    );
  }
}
