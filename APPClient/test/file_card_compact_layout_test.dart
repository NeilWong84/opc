import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opc_app/core/app_controller.dart';
import 'package:opc_app/core/theme.dart';
import 'package:opc_app/data/models.dart';
import 'package:opc_app/data/repository.dart';
import 'package:opc_app/features/api_file_card.dart';
import 'package:opc_app/features/api_forms.dart';
import 'package:opc_app/features/api_file_page.dart';
import 'package:opc_app/l10n/app_localizations.dart';

import 'api_ui_test.dart' show LiveUiRepository;

const _types = [
  ('png', 'image/png'),
  (
    'docx',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  ),
  ('pdf', 'application/pdf'),
  ('xlsx', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'),
  (
    'pptx',
    'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  ),
];
const _widths = [320.0, 360.0, 411.0];
const _scales = [1.0, 1.5, 2.0];
const _longName = '客户确认用_原型设计与首测交付_店舗予約と顧客管理システム_超長い添付資料名_20261027_最終確認版.docx';

class _ReadTrackingRepository extends LiveUiRepository {
  int previewReads = 0;
  int byteReads = 0;

  @override
  Future<RemotePreview> previewFile(String id) async {
    previewReads++;
    return super.previewFile(id);
  }

  @override
  Future<Uint8List> downloadFile(String id) async {
    byteReads++;
    return super.downloadFile(id);
  }
}

void _viewport(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

Widget _host({
  required Widget child,
  required String language,
  required Brightness brightness,
  required double scale,
}) => MaterialApp(
  locale: Locale(language),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  theme: opcTheme(brightness),
  builder: (context, content) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: content!,
  ),
  home: Scaffold(
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: child,
    ),
  ),
);

Finder _inside(Finder card, Finder matching) =>
    find.descendant(of: card, matching: matching);

void _completeText(
  WidgetTester tester,
  Finder text,
  String expected,
  double scale, {
  bool wrapped = false,
}) {
  expect(text, findsOneWidget);
  final paragraph = tester.renderObject<RenderParagraph>(text);
  expect(paragraph.text.toPlainText(), expected);
  expect(paragraph.textScaler.scale(10), closeTo(scale * 10, 0.001));
  expect(paragraph.overflow, isNot(TextOverflow.ellipsis));
  expect(paragraph.didExceedMaxLines, isFalse);
  expect(
    find.ancestor(of: text, matching: find.byType(FittedBox)),
    findsNothing,
  );
  final painter = TextPainter(
    text: paragraph.text,
    textDirection: paragraph.textDirection,
    textScaler: paragraph.textScaler,
    locale: paragraph.locale,
    strutStyle: paragraph.strutStyle,
    textHeightBehavior: paragraph.textHeightBehavior,
  )..layout(maxWidth: paragraph.size.width);
  expect(
    painter.height,
    lessThanOrEqualTo(paragraph.size.height + 0.1),
    reason:
        'The full filename/status must fit without a line limit or clipping',
  );
  if (wrapped) {
    expect(painter.computeLineMetrics().length, greaterThan(1));
  }
  painter.dispose();
  expect(tester.getRect(text).width, closeTo(paragraph.size.width, 0.1));
}

Rect _fixedCover(WidgetTester tester, Finder card) {
  final cover = _inside(card, find.byType(FileTypeCover));
  expect(cover, findsOneWidget);
  final rect = tester.getRect(cover);
  final cardRect = tester.getRect(card);
  expect(rect.width, closeTo(62, 0.01));
  expect(rect.height, closeTo(76, 0.01));
  expect(rect.width, lessThan(cardRect.width / 2));
  expect(
    _inside(cover, find.byType(ExcludeSemantics)),
    findsWidgets,
    reason: 'The local type graphic is decorative, not duplicate file content',
  );
  for (final element in _inside(cover, find.byType(RichText)).evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    expect(
      paragraph.textScaler.scale(10),
      closeTo(10, 0.001),
      reason: 'W/X/P and the extension belong to the fixed-size graphic',
    );
  }
  for (final mark in ['W', 'X', 'P']) {
    final letter = _inside(cover, find.text(mark));
    if (letter.evaluate().isEmpty) continue;
    final badge = find.ancestor(
      of: letter,
      matching: find.byWidgetPredicate((widget) {
        if (widget is! DecoratedBox || widget.decoration is! BoxDecoration) {
          return false;
        }
        return (widget.decoration as BoxDecoration).color != null;
      }),
    );
    expect(badge, findsOneWidget);
    expect(tester.getSize(badge), const Size(30, 32));
  }
  return rect;
}

void _rowGeometry(
  WidgetTester tester,
  Finder card,
  String name, {
  List<double>? positions,
}) {
  final cardRect = tester.getRect(card);
  final cover = _fixedCover(tester, card);
  final nameRect = tester.getRect(_inside(card, find.text(name)));
  final arrow = tester.getRect(
    _inside(card, find.byIcon(Icons.chevron_right_rounded)),
  );
  expect(cover.right, lessThanOrEqualTo(nameRect.left + 0.1));
  expect(nameRect.right, lessThanOrEqualTo(arrow.left + 0.1));
  expect(arrow.right, lessThanOrEqualTo(cardRect.right));
  expect(arrow.center.dy, greaterThanOrEqualTo(cover.top));
  expect(
    arrow.center.dy,
    lessThanOrEqualTo(cover.bottom),
    reason: 'The arrow must stay beside the cover, not in a second row',
  );
  if (positions != null) {
    final actual = [
      cover.left - cardRect.left,
      nameRect.left - cardRect.left,
      cardRect.right - arrow.center.dx,
    ];
    for (var index = 0; index < positions.length; index++) {
      expect(actual[index], closeTo(positions[index], 0.1));
    }
  }
}

Future<void> _reach(WidgetTester tester, Finder target) async {
  await Scrollable.ensureVisible(
    tester.element(target),
    alignment: 0.5,
    duration: Duration.zero,
  );
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
}

void main() {
  for (final language in ['zh', 'ja']) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'five types keep compact fixed covers and one row, $language ${brightness.name}',
        (tester) async {
          _viewport(tester);
          final strings = lookupAppLocalizations(Locale(language));
          var taps = 0;
          for (final width in _widths) {
            tester.view.physicalSize = Size(width, 900);
            for (final scale in _scales) {
              await tester.pumpWidget(
                _host(
                  language: language,
                  brightness: brightness,
                  scale: scale,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final type in _types)
                        ApiFileCard(
                          key: Key('compact-${type.$1}'),
                          name: 'a.${type.$1}',
                          mediaType: type.$2,
                          sizeBytes: 1024,
                          status: strings.apiFileReady,
                          onTap: () => taps++,
                        ),
                    ],
                  ),
                ),
              );
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
              List<double>? positions;
              for (final type in _types) {
                final card = find.byKey(Key('compact-${type.$1}'));
                final cardRect = tester.getRect(card);
                _rowGeometry(
                  tester,
                  card,
                  'a.${type.$1}',
                  positions: positions,
                );
                final cover = tester.getRect(
                  _inside(card, find.byType(FileTypeCover)),
                );
                final name = _inside(card, find.text('a.${type.$1}'));
                final nameRect = tester.getRect(name);
                final arrow = tester.getRect(
                  _inside(card, find.byIcon(Icons.chevron_right_rounded)),
                );
                positions ??= [
                  cover.left - cardRect.left,
                  nameRect.left - cardRect.left,
                  cardRect.right - arrow.center.dx,
                ];
                if (scale == 1) {
                  expect(
                    cardRect.height,
                    lessThanOrEqualTo(120),
                    reason:
                        'A normal short-name card must not become a tall tile',
                  );
                }
                _completeText(tester, name, 'a.${type.$1}', scale);
                _completeText(
                  tester,
                  _inside(card, find.text('1.0 KB')),
                  '1.0 KB',
                  scale,
                );
                _completeText(
                  tester,
                  _inside(card, find.text(strings.apiFileReady)),
                  strings.apiFileReady,
                  scale,
                );
              }
              final first = find.byKey(const Key('compact-png'));
              await _reach(tester, first);
              final before = taps;
              await tester.tap(first);
              await tester.pumpAndSettle();
              expect(taps, before + 1);
              expect(tester.takeException(), isNull);
            }
          }
        },
      );

      testWidgets(
        'long filename and safety text keep their full scale, $language ${brightness.name}',
        (tester) async {
          _viewport(tester);
          final status = language == 'zh'
              ? '附件安全检查处理中，请保留完整客户资料名称并等待检查结果。'
              : '資料の安全確認を行っています。長いファイル名と確認状態を省略せず表示します。';
          for (final width in _widths) {
            tester.view.physicalSize = Size(width, 900);
            for (final scale in _scales) {
              await tester.pumpWidget(
                _host(
                  language: language,
                  brightness: brightness,
                  scale: scale,
                  child: ApiFileCard(
                    key: const Key('long-card'),
                    name: _longName,
                    mediaType: _types[1].$2,
                    sizeBytes: 1024,
                    status: status,
                    warning: true,
                    onTap: () {},
                  ),
                ),
              );
              await tester.pumpAndSettle();
              final card = find.byKey(const Key('long-card'));
              _rowGeometry(tester, card, _longName);
              _completeText(
                tester,
                find.text(_longName),
                _longName,
                scale,
                wrapped: true,
              );
              _completeText(
                tester,
                find.text(status),
                status,
                scale,
                wrapped: true,
              );
              _completeText(tester, find.text('1.0 KB'), '1.0 KB', scale);
              expect(tester.takeException(), isNull);
            }
          }
        },
      );

      testWidgets(
        'removal stays 48px and only file taps trigger reads, $language ${brightness.name}',
        (tester) async {
          _viewport(tester);
          tester.view.physicalSize = const Size(320, 900);
          final repository = _ReadTrackingRepository();
          final app = AppController(repository);
          addTearDown(app.dispose);
          await app.setLocale(Locale(language));
          RemoteFile? removed;
          await tester.pumpWidget(
            _host(
              language: language,
              brightness: brightness,
              scale: 2,
              child: ApiFileList(
                app: app,
                files: const [
                  RemoteFile(
                    id: 'remove-file',
                    name: 'a.docx',
                    sizeBytes: 1024,
                  ),
                  RemoteFile(
                    id: 'open-file',
                    name: 'a.pdf',
                    sizeBytes: 1024,
                    scanStatus: 'clean',
                  ),
                ],
                onRemove: (file) => removed = file,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(repository.metadataReads, 0);
          expect(repository.previewReads, 0);
          expect(repository.byteReads, 0);
          final first = find.byKey(const Key('api-file-remove-file'));
          _fixedCover(tester, first);
          final remove = _inside(first, find.byType(IconButton));
          final removeRect = tester.getRect(remove);
          expect(removeRect.width, greaterThanOrEqualTo(48));
          expect(removeRect.height, greaterThanOrEqualTo(48));
          final cover = tester.getRect(
            _inside(first, find.byType(FileTypeCover)),
          );
          expect(removeRect.left, greaterThanOrEqualTo(cover.right));
          expect(
            removeRect.center.dy,
            inInclusiveRange(cover.top, cover.bottom),
          );
          await _reach(tester, remove);
          await tester.tap(remove);
          await tester.pumpAndSettle();
          expect(removed?.id, 'remove-file');
          expect(find.byType(ApiFilePage), findsNothing);
          expect(repository.metadataReads, 0);
          expect(repository.previewReads, 0);
          expect(repository.byteReads, 0);
          await _reach(tester, find.text('a.pdf'));
          await tester.tap(find.text('a.pdf'));
          await tester.pumpAndSettle();
          expect(find.byType(ApiFilePage), findsOneWidget);
          expect(repository.metadataReads, greaterThan(0));
          expect(repository.previewReads, greaterThan(0));
          expect(repository.byteReads, 0);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        },
      );
    }
  }
}
