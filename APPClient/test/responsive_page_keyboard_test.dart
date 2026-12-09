import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opc_app/core/theme.dart';
import 'package:opc_app/core/widgets.dart';
import 'package:opc_app/l10n/app_localizations.dart';

void main() {
  for (final refreshable in [false, true]) {
    testWidgets(
      'OpcPage retains implicit input focus across keyboard and rotation, refresh=$refreshable',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 760);
        tester.view.viewInsets = const FakeViewPadding();
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetViewInsets);
        final controller = TextEditingController();
        addTearDown(controller.dispose);
        var saved = 0;
        var refreshed = 0;
        const inputKey = Key('keyboard-retained-input');
        const actionKey = Key('keyboard-retained-action');
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('zh'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: opcTheme(Brightness.light),
            home: OpcPage(
              title: '客户消息',
              back: false,
              onRefresh: refreshable
                  ? () async {
                      refreshed++;
                    }
                  : null,
              bottom: PrimaryButton(
                key: actionKey,
                label: '保存并继续',
                onPressed: () => saved++,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Intentionally omit a Form GlobalKey and explicit FocusNode:
                  // a changed page parent must not recreate the input's state.
                  TextFormField(
                    key: inputKey,
                    controller: controller,
                    decoration: const InputDecoration(labelText: '消息'),
                  ),
                  const Gap(20),
                  for (var i = 0; i < 30; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text('第${i + 1}段详情：画面旋转和键盘开合后仍可继续编辑。'),
                    ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final input = find.byKey(inputKey);
        final editable = find.descendant(
          of: input,
          matching: find.byType(EditableText),
        );
        await tester.tap(input);
        await tester.enterText(input, '客户確認用メッセージ12345');
        controller.selection = const TextSelection(
          baseOffset: 2,
          extentOffset: 7,
        );
        await tester.pumpAndSettle();
        final originalState = tester.state<EditableTextState>(editable);
        final originalFocusNode = originalState.widget.focusNode;
        final originalValue = controller.value;

        void expectRetained(String transition) {
          final current = tester.state<EditableTextState>(editable);
          expect(current, same(originalState), reason: transition);
          expect(
            current.widget.focusNode,
            same(originalFocusNode),
            reason: transition,
          );
          expect(current.widget.focusNode.hasFocus, isTrue, reason: transition);
          expect(controller.value, originalValue, reason: transition);
          expect(find.byKey(actionKey), findsOneWidget, reason: transition);
          expect(tester.takeException(), isNull, reason: transition);
        }

        expectRetained('initial input');
        tester.view.viewInsets = const FakeViewPadding(bottom: 360);
        await tester.pumpAndSettle();
        expectRetained('keyboard opens');
        tester.view.viewInsets = const FakeViewPadding();
        await tester.pumpAndSettle();
        expectRetained('keyboard closes');
        tester.view.physicalSize = const Size(760, 320);
        await tester.pumpAndSettle();
        expectRetained('short landscape');
        tester.view.physicalSize = const Size(320, 760);
        await tester.pumpAndSettle();
        expectRetained('portrait restored');
        tester.view.physicalSize = const Size(760, 320);
        await tester.pumpAndSettle();
        expectRetained('landscape restored');

        // Dragging intentionally dismisses the keyboard on OpcPage; check
        // editing preservation above, then verify its inline action is reachable.
        originalFocusNode.unfocus();
        await tester.pumpAndSettle();
        final pageScroll = find.byType(SingleChildScrollView).first;
        final scrollable = find
            .descendant(of: pageScroll, matching: find.byType(Scrollable))
            .first;
        final position = tester.state<ScrollableState>(scrollable).position;
        expect(position.maxScrollExtent, greaterThan(0));
        await Scrollable.ensureVisible(
          tester.element(find.byKey(actionKey)),
          alignment: 1,
        );
        await tester.pumpAndSettle();
        final actionBounds = tester.getRect(find.byKey(actionKey));
        expect(actionBounds.top, greaterThanOrEqualTo(0));
        expect(actionBounds.bottom, lessThanOrEqualTo(320));
        await tester.tap(find.byKey(actionKey));
        await tester.pumpAndSettle();
        expect(saved, 1);
        expect(refreshed, 0);
        expect(
          find.byType(RefreshIndicator),
          refreshable ? findsOneWidget : findsNothing,
        );
        expect(tester.state<EditableTextState>(editable), same(originalState));
        expect(controller.text, originalValue.text);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
