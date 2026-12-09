import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opc_app/core/app_controller.dart';
import 'package:opc_app/core/theme.dart';
import 'package:opc_app/core/widgets.dart';
import 'package:opc_app/data/models.dart';
import 'package:opc_app/features/api_file_card.dart';
import 'package:opc_app/features/api_workspace.dart';
import 'package:opc_app/l10n/app_localizations.dart';

import 'api_ui_test.dart' show LiveUiRepository;
import 'layout_audit_support.dart';

final _full = Platform.environment['OPC_LAYOUT_FULL'] == '1';
final _widths = _full ? [320.0, 360.0, 411.0] : [320.0];
final _scales = _full ? [1.0, 1.3, 1.5, 2.0] : [1.0, 2.0];
final _boldModes = _full ? [false, true] : [true];
final _canvas = GlobalKey();
const _extensions = [
  'docx',
  'xlsx',
  'pptx',
  'pdf',
  'png',
  'mp4',
  'mp3',
  'txt',
  'zip',
  'bin',
];

Widget _host(
  Widget child, {
  String language = 'zh',
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool bold = false,
}) => MaterialApp(
  locale: Locale(language),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  theme: layoutAuditTheme(opcTheme(brightness)),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(scale), boldText: bold),
    child: child!,
  ),
  home: RepaintBoundary(key: _canvas, child: child),
);

Future<void> _capture(WidgetTester tester, String name) async {
  if (Platform.environment['OPC_SHARED_CAPTURE'] != '1') return;
  await tester.runAsync(() async {
    final boundary =
        _canvas.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final snapshot = await boundary.toImage();
    final bytes = await snapshot.toByteData(format: ui.ImageByteFormat.png);
    final directory = Directory('test_artifacts/shared-layout-2026-11-11')
      ..createSync(recursive: true);
    final stage = Platform.environment['OPC_SHARED_CAPTURE_STAGE'] ?? 'current';
    File(
      '${directory.path}/$stage-$name.png',
    ).writeAsBytesSync(bytes!.buffer.asUint8List());
    snapshot.dispose();
  });
}

void _viewport(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

/// Reflow against the original constraints, including real font metrics, and
/// inspect painted line bounds as well as RenderFlex exceptions.
void _complete(WidgetTester tester, Finder scope, {Rect? bounds}) {
  for (final element
      in find
          .descendant(of: scope, matching: find.byType(RichText))
          .evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    if (paragraph.text.style?.fontFamily == 'MaterialIcons') continue;
    final text = paragraph.text.toPlainText();
    final painter =
        TextPainter(
          text: paragraph.text,
          textDirection: paragraph.textDirection,
          textScaler: paragraph.textScaler,
          locale: paragraph.locale,
          textWidthBasis: paragraph.textWidthBasis,
          textHeightBehavior: paragraph.textHeightBehavior,
          strutStyle: paragraph.strutStyle,
        )..layout(
          minWidth: paragraph.constraints.minWidth,
          maxWidth: paragraph.constraints.maxWidth,
        );
    expect(paragraph.didExceedMaxLines, isFalse, reason: text);
    expect(
      painter.height,
      lessThanOrEqualTo(paragraph.size.height + .1),
      reason: text,
    );
    for (final line in painter.computeLineMetrics()) {
      expect(
        line.width,
        lessThanOrEqualTo(paragraph.size.width + .1),
        reason: text,
      );
    }
    if (bounds != null) {
      final rect = paragraph.localToGlobal(Offset.zero) & paragraph.size;
      expect(rect.left, greaterThanOrEqualTo(bounds.left - .1), reason: text);
      expect(rect.right, lessThanOrEqualTo(bounds.right + .1), reason: text);
      expect(rect.top, greaterThanOrEqualTo(bounds.top - .1), reason: text);
      expect(rect.bottom, lessThanOrEqualTo(bounds.bottom + .1), reason: text);
    }
    painter.dispose();
  }
  expect(tester.takeException(), isNull);
}

void main() {
  setUpAll(loadLayoutAuditFonts);
  for (final language in ['zh', 'ja']) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'theme options keep full labels and touch targets: $language $brightness',
        (tester) async {
          _viewport(tester);
          var changed = 0;
          for (final width in _widths) {
            tester.view.physicalSize = Size(width, 900);
            for (final scale in _scales) {
              for (final bold in _boldModes) {
                await tester.pumpWidget(
                  _host(
                    Scaffold(
                      body: Padding(
                        padding: const EdgeInsets.all(36),
                        child: ThemeModeSelector(
                          value: ThemeMode.system,
                          onChanged: (_) => changed++,
                        ),
                      ),
                    ),
                    language: language,
                    brightness: brightness,
                    scale: scale,
                    bold: bold,
                  ),
                );
                await tester.pumpAndSettle();
                final selector = find.byType(ThemeModeSelector);
                final group = tester.getRect(selector);
                final rects = <Rect>[];
                for (final mode in ThemeMode.values) {
                  final option = find.byKey(
                    ValueKey('theme-mode-${mode.name}'),
                  );
                  final rect = tester.getRect(option);
                  rects.add(rect);
                  expect(rect.height, greaterThanOrEqualTo(48));
                  expect(rect.width, greaterThanOrEqualTo(48));
                  _complete(tester, option, bounds: rect);
                  final label = find.descendant(
                    of: option,
                    matching: find.byType(Text),
                  );
                  final paragraph = tester.renderObject<RenderParagraph>(label);
                  expect(
                    paragraph.getMaxIntrinsicWidth(double.infinity),
                    lessThanOrEqualTo(paragraph.size.width + .1),
                  );
                  expect(
                    paragraph.textScaler.scale(14),
                    closeTo(scale * 14, .01),
                  );
                }
                final horizontal = (rects[0].top - rects[1].top).abs() < .1;
                for (var i = 0; i < rects.length - 1; i++) {
                  expect(
                    horizontal ? rects[i].right : rects[i].bottom,
                    lessThanOrEqualTo(
                      horizontal
                          ? rects[i + 1].left + .1
                          : rects[i + 1].top + .1,
                    ),
                  );
                }
                _complete(tester, selector, bounds: group);
                await tester.tap(find.byKey(const ValueKey('theme-mode-dark')));
                await tester.pumpAndSettle();
              }
            }
          }
          expect(changed, _widths.length * _scales.length * _boldModes.length);
        },
      );

      testWidgets(
        'ten file types preserve compact covers and full content: $language $brightness',
        (tester) async {
          _viewport(tester);
          final strings = lookupAppLocalizations(Locale(language));
          for (final width in _widths) {
            tester.view.physicalSize = Size(width, 900);
            for (final scale in _scales) {
              await tester.pumpWidget(
                _host(
                  Scaffold(
                    body: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          for (final ext in _extensions)
                            ApiFileCard(
                              key: ValueKey(ext),
                              name: 'a.$ext',
                              sizeBytes: 1024,
                              status: strings.apiFileReady,
                              onTap: () {},
                            ),
                        ],
                      ),
                    ),
                  ),
                  language: language,
                  brightness: brightness,
                  scale: scale,
                ),
              );
              await tester.pumpAndSettle();
              for (final ext in _extensions) {
                final card = find.byKey(ValueKey(ext));
                final cover = find.descendant(
                  of: card,
                  matching: find.byType(FileTypeCover),
                );
                final coverRect = tester.getRect(cover);
                expect(coverRect.size, const Size(62, 76));
                final label = tester.getRect(
                  find.descendant(of: card, matching: find.text('a.$ext')),
                );
                expect(coverRect.right, lessThanOrEqualTo(label.left));
                final arrow = tester.getRect(
                  find.descendant(
                    of: card,
                    matching: find.byIcon(Icons.chevron_right_rounded),
                  ),
                );
                expect(
                  arrow.center.dy,
                  inInclusiveRange(coverRect.top, coverRect.bottom),
                );
                expect(
                  arrow.right,
                  lessThanOrEqualTo(tester.getRect(card).right),
                );
                if (scale == 1) {
                  expect(tester.getRect(card).height, lessThanOrEqualTo(120));
                }
                for (final mark in ['W', 'X', 'P']) {
                  final letter = find.descendant(
                    of: cover,
                    matching: find.text(mark),
                  );
                  if (letter.evaluate().isEmpty) continue;
                  final badge = find.ancestor(
                    of: letter,
                    matching: find.byWidgetPredicate(
                      (widget) =>
                          widget is Container &&
                          widget.constraints?.maxWidth == 30 &&
                          widget.constraints?.maxHeight == 32,
                    ),
                  );
                  expect(tester.getSize(badge), const Size(30, 32));
                }
                _complete(tester, card, bounds: tester.getRect(card));
              }
            }
          }
        },
      );
    }

    testWidgets(
      'file long words and unknown extension stay inside fixed artwork: $language',
      (tester) async {
        _viewport(tester);
        tester.view.physicalSize = const Size(320, 900);
        final status = language == 'zh'
            ? '安全检查处理中，请完整保留附件原文与说明。'
            : '安全確認中です。資料名と確認状態を省略せずに表示します。';
        final name = '${'Long_customer_original_客户原文と日本語の資料名_' * 3}.WWWWWWW';
        await tester.pumpWidget(
          _host(
            Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: ApiFileCard(
                  key: const Key('long-file'),
                  name: name,
                  sizeBytes: 999999,
                  status: status,
                  warning: true,
                  onTap: () {},
                  trailing: IconButton(
                    tooltip: '削除／删除',
                    onPressed: () {},
                    icon: const Icon(Icons.close),
                  ),
                ),
              ),
            ),
            language: language,
            scale: 2,
            bold: true,
          ),
        );
        await tester.pumpAndSettle();
        await _capture(tester, 'wide-extension-$language');
        final card = find.byKey(const Key('long-file'));
        expect(tester.getSize(find.byType(FileTypeCover)), const Size(62, 76));
        final button = find.byType(IconButton);
        expect(tester.getSize(button).width, greaterThanOrEqualTo(48));
        expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
        _complete(tester, card, bounds: tester.getRect(card));
      },
    );

    testWidgets(
      'extension artwork uses actual width and keeps ordinary types: $language',
      (tester) async {
        _viewport(tester);
        tester.view.physicalSize = const Size(320, 800);
        for (final bold in [false, true]) {
          await tester.pumpWidget(
            _host(
              Scaffold(
                body: Column(
                  children: [
                    for (final ext in ['JPG', 'CSV', 'ABCDEFG', 'WWWWWWW'])
                      FileTypeCover(
                        key: ValueKey('cover-$ext'),
                        name: '原文.$ext',
                      ),
                  ],
                ),
              ),
              language: language,
              scale: 2,
              bold: bold,
            ),
          );
          await tester.pumpAndSettle();
          for (final ext in ['JPG', 'CSV', 'ABCDEFG', 'WWWWWWW']) {
            final cover = find.byKey(ValueKey('cover-$ext'));
            expect(tester.getSize(cover), const Size(62, 76));
            _complete(tester, cover, bounds: tester.getRect(cover));
            if (ext == 'JPG' || ext == 'CSV') {
              expect(
                find.descendant(of: cover, matching: find.text(ext)),
                findsOneWidget,
              );
            }
            if (ext == 'WWWWWWW') {
              expect(
                find.descendant(of: cover, matching: find.text('FILE')),
                findsOneWidget,
              );
            }
            for (final element
                in find
                    .descendant(of: cover, matching: find.byType(RichText))
                    .evaluate()) {
              final paragraph = element.renderObject! as RenderParagraph;
              if (paragraph.text.style?.fontFamily == 'MaterialIcons') continue;
              expect(
                paragraph.getMaxIntrinsicWidth(double.infinity),
                lessThanOrEqualTo(44),
              );
              expect(paragraph.textScaler.scale(10), 10);
            }
          }
        }
      },
    );

    testWidgets(
      'bold page header and bottom action stay reachable on short screens: $language',
      (tester) async {
        _viewport(tester);
        final strings = lookupAppLocalizations(Locale(language));
        var tapped = 0;
        for (final size in [
          const Size(320, 320),
          const Size(760, 320),
          const Size(320, 760),
        ]) {
          tester.view.physicalSize = size;
          await tester.pumpWidget(
            _host(
              OpcPage(
                title: strings.apiDetails,
                subtitle: '客户原文と日本語の説明を省略せずに表示します。' * 3,
                actions: [
                  IconButton(
                    key: const Key('header-refresh'),
                    tooltip: strings.apiRefresh,
                    onPressed: () => tapped++,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
                bottom: PrimaryButton(
                  key: const Key('short-screen-save'),
                  label: strings.apiConfirmTerms,
                  onPressed: () => tapped++,
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < 10; i++)
                      const Text('正文と説明を自然な高さで表示し、操作できる状態を維持します。'),
                  ],
                ),
              ),
              language: language,
              scale: 2,
              bold: true,
            ),
          );
          await tester.pumpAndSettle();
          final title = find.byKey(const ValueKey('opc-page-title'));
          final paragraph = tester.renderObject<RenderParagraph>(title);
          expect(paragraph.didExceedMaxLines, isFalse);
          expect(paragraph.textScaler.scale(14), 28);
          final titleLines = paragraph.getBoxesForSelection(
            TextSelection(
              baseOffset: 0,
              extentOffset: paragraph.text.toPlainText().length,
            ),
          );
          expect(titleLines.map((box) => box.top).toSet(), hasLength(1));
          final refresh = find.byKey(const Key('header-refresh'));
          await tester.ensureVisible(refresh);
          await tester.pumpAndSettle();
          expect(tester.getSize(refresh).width, greaterThanOrEqualTo(48));
          await tester.tap(refresh);
          final button = find.byKey(const Key('short-screen-save'));
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          expect(button.hitTestable(), findsOneWidget);
          _complete(tester, button, bounds: tester.getRect(button));
          await tester.tap(button);
          await tester.pumpAndSettle();
          _complete(tester, find.byType(OpcPage));
          expect(tester.takeException(), isNull);
        }
        expect(tapped, 6);
      },
    );
  }

  testWidgets('real-font navigation labels fit for both roles and languages', (
    tester,
  ) async {
    _viewport(tester);
    for (final language in ['zh', 'ja']) {
      for (final role in UserRole.values) {
        final repo = LiveUiRepository()
          ..user = UserSession(
            id: role.name,
            name: '確認用',
            email: 'layout@example.jp',
            role: role,
            authorized: true,
          );
        final app = AppController(repo);
        addTearDown(app.dispose);
        await app.setLocale(Locale(language));
        for (final width in _widths) {
          tester.view.physicalSize = Size(width, 900);
          for (final scale in _scales) {
            await tester.pumpWidget(
              _host(
                ApiWorkspace(
                  key: ValueKey('$language-$role-$width-$scale'),
                  app: app,
                ),
                language: language,
                scale: scale,
                bold: true,
              ),
            );
            await tester.pumpAndSettle();
            final bar = find.byType(NavigationBar);
            final rect = tester.getRect(bar);
            _complete(tester, bar, bounds: rect);
            for (final element
                in find
                    .descendant(of: bar, matching: find.byType(RichText))
                    .evaluate()) {
              final paragraph = element.renderObject! as RenderParagraph;
              if (paragraph.text.style?.fontFamily == 'MaterialIcons') continue;
              final boxes = paragraph.getBoxesForSelection(
                TextSelection(
                  baseOffset: 0,
                  extentOffset: paragraph.text.toPlainText().length,
                ),
              );
              expect(
                boxes.map((box) => box.top).toSet().length,
                lessThanOrEqualTo(1),
              );
            }
          }
        }
      }
    }
  });
}
