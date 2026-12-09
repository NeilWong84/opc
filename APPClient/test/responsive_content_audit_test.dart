import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opc_app/core/app_controller.dart';
import 'package:opc_app/core/document_renderer.dart';
import 'package:opc_app/core/reference_download.dart';
import 'package:opc_app/core/theme.dart';
import 'package:opc_app/data/models.dart';
import 'package:opc_app/data/repository.dart';
import 'package:opc_app/features/api_file_page.dart';
import 'package:opc_app/features/api_media_player.dart';
import 'package:opc_app/features/api_rich_content.dart';
import 'package:opc_app/features/api_work_page.dart';
import 'package:opc_app/l10n/app_localizations.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'api_ui_test.dart' show LiveUiRepository, record;
import 'layout_audit_support.dart';

const _fileId = '00000000-0000-4000-8000-000000000001';
const _name = '客户验收用_日本国内予約管理システム_操作手順とテスト結果_20261027.txt';
const _body =
    '客户原文和验收标准必须完整保留。'
    '既存データと権限を確認してから、予約検索と変更操作を検証します。';
final _url = 'https://example.jp/${'source_repository/' * 12}${'a' * 64}';
final _delivery = Delivery(
  version: 4,
  sourceName: 'source.zip',
  sourceRef: 'a' * 64,
  repositoryUrl: _url,
  sourceArchiveRef: '固定源码归档证据・ソースコードの固定版を取得する手順。$_body',
  guideName: _body,
  testName: _body,
  note: _body,
  published: true,
);

class _AuditRepository extends LiveUiRepository {
  String kind = 'text';
  String? revisionReason;
  @override
  Future<RemoteFile> fileMetadata(String id) async => RemoteFile(
    id: id,
    name: _name,
    mediaType: kind == 'pdf' ? 'application/pdf' : 'text/plain',
    sizeBytes: 32,
    scanStatus: 'clean',
  );
  @override
  Future<RemotePreview> previewFile(String id) async => RemotePreview(
    state: ReferencePreviewState.ready,
    mediaType: kind == 'pdf' ? 'application/pdf' : 'text/plain',
    bytes: kind == 'pdf' ? Uint8List.fromList([37, 80, 68, 70]) : null,
    text: kind == 'pdf' ? '' : '$_body\n$_url',
    truncated: kind != 'pdf',
  );
  @override
  Future<Uint8List> downloadFile(String id) async =>
      Uint8List.fromList(utf8.encode(_body));
  @override
  Future<void> requestRevision(String id, int version, String reason) async =>
      revisionReason = reason;
}

class _Document extends DocumentRenderer {
  @override
  Future<void> open(Uint8List bytes) async => pages = 123456;
  @override
  Future<Uint8List> render(int page) async => base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAEElEQVR4AQEFAPr/AAAAAAAABQABZHiVOAAAAABJRU5ErkJggg==',
  );
  @override
  Future<void> close() async => pages = 0;
}

class _Files implements ReferenceFileStore {
  int exports = 0;
  @override
  Future<String> begin(
    String fileName,
    String mimeType,
    int totalBytes,
  ) async => 'audit-memory-file';
  @override
  Future<void> append(String handle, Uint8List bytes) async {}
  @override
  Future<void> finish(String handle, int totalBytes) async {}
  @override
  Future<void> remove(String handle) async {}
  @override
  Future<bool> open(String handle, String mimeType) async => true;
  @override
  Future<bool> export(String handle, String fileName, String mimeType) async {
    exports++;
    return true;
  }
}

class _VideoPlatform extends VideoPlayerPlatform {
  @override
  Future<void> init() async {}
  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const ColoredBox(color: Colors.black);
}

Widget _host(
  AppController app,
  Widget child, {
  required Brightness brightness,
  double scale = 2,
}) => MaterialApp(
  locale: app.locale,
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  theme: layoutAuditTheme(opcTheme(brightness)),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: child,
);

void _viewport(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 640);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetViewInsets);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void _fullText(WidgetTester tester, Finder scope) {
  for (final finder
      in find.descendant(of: scope, matching: find.byType(Text)).evaluate()) {
    final paragraph = finder.renderObject;
    if (paragraph is RenderParagraph) {
      expect(paragraph.didExceedMaxLines, isFalse);
    }
  }
}

void _readonlyTextFits(WidgetTester tester) {
  for (final element in find.byType(EditableText).evaluate()) {
    final field = element.widget as EditableText;
    if (!field.readOnly || field.controller.text.isEmpty) continue;
    final render = (element as StatefulElement).state as EditableTextState;
    final editable = render.renderEditable;
    for (final box in editable.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: field.controller.text.length),
    )) {
      expect(box.left, greaterThanOrEqualTo(-1));
      expect(box.right, lessThanOrEqualTo(editable.size.width + 1));
      expect(box.bottom, lessThanOrEqualTo(editable.size.height + 1));
    }
  }
}

void main() {
  setUpAll(loadLayoutAuditFonts);
  for (final language in ['ja', 'zh']) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'terms dialog fits short keyboard viewport $language $brightness',
        (tester) async {
          _viewport(tester);
          final repo = LiveUiRepository()..item = record(pending: true);
          final app = AppController(repo);
          addTearDown(app.dispose);
          await app.setLocale(Locale(language));
          await tester.pumpWidget(
            _host(
              app,
              ApiWorkPage(app: app, id: 'request-1'),
              brightness: brightness,
            ),
          );
          await tester.pumpAndSettle();
          tester.view.viewInsets = const FakeViewPadding(bottom: 340);
          await tester.pumpAndSettle();
          await _tap(tester, find.byKey(const Key('api-confirm-agreement')));
          expect(tester.takeException(), isNull);
          final dialog = find.byType(AlertDialog);
          _fullText(tester, dialog);
          await _tap(tester, find.byKey(const Key('api-confirm-dialog')));
          expect(repo.confirmed, isTrue);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
      );

      testWidgets(
        'acceptance and revision dialogs keep complete actions $language $brightness',
        (tester) async {
          _viewport(tester);
          final repo = _AuditRepository()
            ..item = record(
              state: 'awaiting_acceptance',
              deliveries: [_delivery],
            );
          final app = AppController(repo);
          addTearDown(app.dispose);
          await app.setLocale(Locale(language));
          await tester.pumpWidget(
            _host(
              app,
              ApiWorkPage(app: app, id: 'request-1'),
              brightness: brightness,
            ),
          );
          await tester.pumpAndSettle();
          tester.view.viewInsets = const FakeViewPadding(bottom: 300);
          await tester.pumpAndSettle();
          await _tap(tester, find.byKey(const Key('api-revision')));
          await tester.enterText(
            find.byKey(const Key('api-revision-reason')),
            _body,
          );
          tester.view.physicalSize = const Size(360, 640);
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<TextFormField>(
                  find.byKey(const Key('api-revision-reason')),
                )
                .controller!
                .text,
            _body,
          );
          await _tap(tester, find.byKey(const Key('api-revision-confirm')));
          await tester.pump(const Duration(seconds: 1));
          expect(repo.revisionReason, _body);
          // Let the transient success snackbar leave the action area.
          await tester.pump(const Duration(seconds: 5));
          await tester.pumpAndSettle();
          await _tap(tester, find.byKey(const Key('api-accept-delivery')));
          _fullText(tester, find.byType(AlertDialog));
          await _tap(tester, find.byKey(const Key('api-confirm-dialog')));
          expect(repo.accepted, 4);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
      );

      testWidgets(
        'source URLs and scope text fit actual glyphs and chat survives resizing $language $brightness',
        (tester) async {
          _viewport(tester);
          final repo = _AuditRepository();
          final app = AppController(repo);
          addTearDown(app.dispose);
          await app.setLocale(Locale(language));
          for (final width in [320.0, 360.0, 411.0]) {
            tester.view.physicalSize = Size(width, 740);
            for (final scale in [1.0, 1.3, 1.5, 2.0]) {
              await tester.pumpWidget(
                _host(
                  app,
                  Scaffold(
                    body: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ApiDeliveryCard(app: app, delivery: _delivery),
                          ApiScopeDetails(
                            app: app,
                            scope: const {
                              'included_scope': _body,
                              'deliverables': [_body],
                            },
                          ),
                          ApiRichContent(
                            app: app,
                            text: '$_url\n[说明与資料](opc-file:$_fileId)',
                          ),
                        ],
                      ),
                    ),
                  ),
                  brightness: brightness,
                  scale: scale,
                ),
              );
              await tester.pumpAndSettle();
              _fullText(tester, find.byType(Scaffold));
              _readonlyTextFits(tester);
              expect(
                tester.takeException(),
                isNull,
                reason: '$width scale$scale',
              );
            }
          }
          repo.item = record().copyWith(
            question: _body,
            messages: [
              ChatMessage(
                author: '日本国内の協業担当者・客户项目负责人',
                text: _body,
                sentAt: DateTime.utc(2026, 10, 27),
              ),
            ],
          );
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(
            _host(
              app,
              ApiWorkPage(app: app, id: 'request-1', showMessages: true),
              brightness: brightness,
            ),
          );
          await tester.pumpAndSettle();
          final input = find.byKey(const Key('api-message-input'));
          await tester.ensureVisible(input);
          await tester.enterText(input, _body);
          final controller = tester.widget<TextField>(input).controller!;
          controller.selection = const TextSelection(
            baseOffset: 2,
            extentOffset: 7,
          );
          tester.view.physicalSize = const Size(320, 640);
          tester.view.viewInsets = const FakeViewPadding(bottom: 300);
          await tester.pumpAndSettle();
          expect(tester.widget<TextField>(input).controller, same(controller));
          expect(controller.text, _body);
          expect(
            controller.selection,
            const TextSelection(baseOffset: 2, extentOffset: 7),
          );
          await _tap(tester, find.byKey(const Key('api-message-send')));
          expect(repo.answers, [_body]);
          expect(controller.text, isEmpty);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
      );

      testWidgets(
        'file names, PDF paint and toolbar actions fit without stretching $language $brightness',
        (tester) async {
          _viewport(tester);
          final repo = _AuditRepository();
          final app = AppController(repo);
          addTearDown(app.dispose);
          await app.setLocale(Locale(language));
          for (final kind in ['text', 'pdf']) {
            repo.kind = kind;
            final files = _Files();
            await tester.pumpWidget(const SizedBox());
            await tester.pumpWidget(
              _host(
                app,
                ApiFilePage(
                  app: app,
                  fileId: _fileId,
                  documentRenderer: _Document(),
                  fileStore: files,
                ),
                brightness: brightness,
              ),
            );
            await tester.pumpAndSettle();
            expect(
              tester
                  .widget<SelectableText>(
                    find.byKey(const Key('api-file-full-name')),
                  )
                  .data,
              _name,
            );
            _readonlyTextFits(tester);
            if (kind == 'pdf') {
              final previewImage = find.byType(Image);
              await tester.ensureVisible(previewImage);
              await tester.runAsync(
                () => precacheImage(
                  tester.widget<Image>(previewImage).image,
                  tester.element(previewImage),
                ),
              );
              await tester.pump();
              final image = tester.renderObject<RenderImage>(
                find.byType(RawImage),
              );
              final source = Size(
                image.image!.width.toDouble(),
                image.image!.height.toDouble(),
              );
              final paint = applyBoxFit(
                image.fit ?? BoxFit.scaleDown,
                source,
                image.size,
              );
              expect(
                paint.destination.aspectRatio,
                closeTo(source.aspectRatio, .001),
              );
              await _tap(tester, find.byKey(const Key('pdf-next')));
              expect(find.text('2 / 123456'), findsOneWidget);
            }
            await _tap(tester, find.byKey(const Key('api-file-download')));
            expect(files.exports, 1);
            await tester.ensureVisible(
              find.byKey(const Key('api-file-export')),
            );
            _fullText(tester, find.byType(Scaffold));
            expect(tester.takeException(), isNull);
          }
          await tester.pumpWidget(const SizedBox());
        },
      );

      testWidgets(
        'media pixels keep aspect ratio and speed text remains complete $language $brightness',
        (tester) async {
          _viewport(tester);
          final previous = VideoPlayerPlatform.instance;
          VideoPlayerPlatform.instance = _VideoPlatform();
          addTearDown(() => VideoPlayerPlatform.instance = previous);
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(
                SystemChannels.platform,
                (_) async => null,
              );
          addTearDown(
            () => TestDefaultBinaryMessengerBinding
                .instance
                .defaultBinaryMessenger
                .setMockMethodCallHandler(SystemChannels.platform, null),
          );
          final app = AppController(_AuditRepository());
          await app.setLocale(Locale(language));
          final access = ValueNotifier(MediaAccess.allowed);
          final video = VideoPlayerController.asset('audit-video.mp4')
            ..value = const VideoPlayerValue(
              duration: Duration(hours: 123456),
              size: Size(720, 1280),
              isInitialized: true,
              playbackSpeed: 1.25,
            );
          for (final width in [320.0, 360.0, 411.0]) {
            tester.view.physicalSize = Size(width, 740);
            for (final scale in [1.0, 1.3, 1.5, 2.0]) {
              await tester.pumpWidget(
                _host(
                  app,
                  Scaffold(
                    body: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: ApiMediaPlayer(
                        controller: video,
                        name: _name,
                        access: access,
                        onCommand: (_) async => true,
                      ),
                    ),
                  ),
                  brightness: brightness,
                  scale: scale,
                ),
              );
              await tester.pumpAndSettle();
              final inline = tester.getSize(find.byType(VideoPlayer));
              expect(inline.aspectRatio, closeTo(720 / 1280, .001));
              _fullText(tester, find.byType(Scaffold));
              await _tap(tester, find.byKey(const Key('media-fullscreen')));
              final fullscreen = tester.getSize(find.byType(VideoPlayer));
              expect(fullscreen.aspectRatio, closeTo(720 / 1280, .001));
              await tester.ensureVisible(find.byKey(const Key('media-speed')));
              _fullText(tester, find.byKey(const Key('media-fullscreen-page')));
              await _tap(
                tester,
                find.byKey(const Key('media-fullscreen-back')),
              );
              expect(
                tester.takeException(),
                isNull,
                reason: '$width scale$scale',
              );
            }
          }
          await tester.pumpWidget(const SizedBox());
          await video.dispose();
          access.dispose();
          app.dispose();
        },
      );
    }
  }
}
