import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opc_app/core/app_controller.dart';
import 'package:opc_app/data/models.dart';
import 'package:opc_app/data/repository.dart';
import 'package:opc_app/features/api_classifications.dart';
import 'package:opc_app/features/api_file_page.dart';
import 'package:opc_app/features/api_forms.dart';
import 'package:opc_app/features/api_media_player.dart';
import 'package:opc_app/features/api_rich_content.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'api_ui_test.dart' show LiveUiRepository, host;

const _longFileName =
    'お客様向け予約管理システムの導入手順と検証結果_日本国内営業部門確認用_'
    '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef.txt';
const _platformJa = '長い日本語の業務用Webアプリケーション開発分類';
const _platformZh = '面向企业客户的网页应用及内部业务管理系统开发分类';
const _fileId = '00000000-0000-4000-8000-000000000001';
const _screens = [Size(320, 640), Size(360, 740), Size(740, 320)];

class _ResponsiveRepository extends LiveUiRepository {
  @override
  Future<RequestClassifications> requestClassifications() async =>
      const RequestClassifications(
        platforms: [
          RequestClassification(
            code: 'long-platform',
            nameJa: _platformJa,
            nameZh: _platformZh,
          ),
        ],
      );

  @override
  Future<RemoteFile> uploadFile(String name, Uint8List bytes) async =>
      RemoteFile(
        id: _fileId,
        name: name,
        sizeBytes: bytes.length,
        scanStatus: 'clean',
      );

  @override
  Future<RemoteFile> fileMetadata(String id) async {
    await super.fileMetadata(id);
    return RemoteFile(
      id: id,
      name: _longFileName,
      mediaType: 'text/plain',
      sizeBytes: 20,
      scanStatus: 'clean',
    );
  }

  @override
  Future<RemotePreview> previewFile(String id) async => RemotePreview(
    state: ReferencePreviewState.ready,
    mediaType: 'text/plain',
    text: 'https://example.jp/${'source_repository/' * 12}${'a' * 64}',
  );
}

class _VideoPlatform extends VideoPlayerPlatform {
  @override
  Future<void> init() async {}

  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const ColoredBox(color: Colors.black);
}

void _largeTextViewport(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await tester.ensureVisible(finder);
  final visible = tester
      .getRect(finder)
      .intersect(Offset.zero & tester.view.physicalSize);
  expect(visible.isEmpty, isFalse);
  await tester.tapAt(visible.center);
  await tester.pumpAndSettle();
}

void main() {
  for (final language in ['ja', 'zh']) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'forms and full dropdown choices fit 2x $language $brightness',
        (tester) async {
          _largeTextViewport(tester);
          const picker = MethodChannel(
            'miguelruivo.flutter.plugins.filepicker',
          );
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(
                picker,
                (_) async => [
                  {
                    'name': _longFileName,
                    'size': 3,
                    'bytes': Uint8List.fromList([1, 2, 3]),
                  },
                ],
              );
          addTearDown(
            () => TestDefaultBinaryMessengerBinding
                .instance
                .defaultBinaryMessenger
                .setMockMethodCallHandler(picker, null),
          );
          final app = AppController(_ResponsiveRepository());
          addTearDown(app.dispose);
          await app.setLocale(Locale(language));
          final platformName = language == 'ja' ? _platformJa : _platformZh;
          final longUrl = 'https://example.jp/${'repository/' * 12}${'a' * 64}';
          for (final size in _screens) {
            tester.view.physicalSize = size;
            await tester.pumpWidget(const SizedBox());
            await tester.pumpWidget(
              host(app, ApiRequestPage(app: app), brightness: brightness),
            );
            await tester.pumpAndSettle();
            expect(find.byType(ApiClassificationFields), findsOneWidget);
            final platform = find.byWidgetPredicate(
              (widget) =>
                  widget is DropdownButtonFormField<String> &&
                  widget.key.toString().contains('classification-platform'),
            );
            await _tap(tester, platform);
            await _tap(tester, find.text(platformName).last);
            expect(find.text(platformName), findsOneWidget);
            await _tap(tester, find.byKey(const Key('api-request-budget')));
            expect(tester.takeException(), isNull, reason: '$size request');

            await tester.pumpWidget(const SizedBox());
            await tester.pumpWidget(
              host(
                app,
                ApiDeliveryPage(app: app, id: 'request-1'),
                brightness: brightness,
              ),
            );
            await tester.pumpAndSettle();
            final repository = find.byKey(const Key('api-source-repository'));
            await tester.ensureVisible(repository);
            await tester.enterText(repository, longUrl);
            await tester.enterText(
              find.byKey(const Key('api-source-commit')),
              'a' * 64,
            );
            FocusManager.instance.primaryFocus?.unfocus();
            await _tap(tester, find.byKey(const Key('api-file-pick')));
            final source = find.byType(DropdownButtonFormField<String>);
            await _tap(tester, source);
            await _tap(tester, find.text(_longFileName).last);
            expect(
              tester.widget<TextFormField>(repository).controller!.text,
              longUrl,
            );
            expect(
              find.byKey(const Key('api-source-archive-ref')),
              findsNothing,
            );
            await _tap(tester, find.byKey(const Key('api-submit-delivery')));
            expect(tester.takeException(), isNull, reason: '$size delivery');
          }
          await tester.pumpWidget(const SizedBox());
        },
      );

      testWidgets(
        'full filenames, source text and inline files fit 2x $language $brightness',
        (tester) async {
          _largeTextViewport(tester);
          final app = AppController(_ResponsiveRepository());
          addTearDown(app.dispose);
          await app.setLocale(Locale(language));
          for (final size in _screens) {
            tester.view.physicalSize = size;
            await tester.pumpWidget(const SizedBox());
            await tester.pumpWidget(
              host(
                app,
                ApiFilePage(app: app, fileId: _fileId),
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
              _longFileName,
            );
            await tester.ensureVisible(
              find.byKey(const Key('api-file-download')),
            );
            expect(tester.takeException(), isNull, reason: '$size file');
            await tester.pumpWidget(const SizedBox());
            await tester.pumpWidget(
              host(
                app,
                Scaffold(
                  body: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: ApiRichContent(
                      app: app,
                      text:
                          '${'https://example.jp/long-source/' * 6}\n'
                          '[導入手順と検証結果](opc-file:$_fileId)',
                    ),
                  ),
                ),
                brightness: brightness,
              ),
            );
            await tester.pumpAndSettle();
            expect(find.text(_longFileName), findsOneWidget);
            expect(tester.takeException(), isNull, reason: '$size rich text');
          }
          await tester.pumpWidget(const SizedBox());
        },
      );

      testWidgets(
        'media controls and fullscreen remain reachable at 2x $language $brightness',
        (tester) async {
          _largeTextViewport(tester);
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
          final app = AppController(_ResponsiveRepository());
          await app.setLocale(Locale(language));
          final access = ValueNotifier(MediaAccess.allowed);
          final video = VideoPlayerController.asset('responsive-test.mp4')
            ..value = const VideoPlayerValue(
              duration: Duration(hours: 123456),
              size: Size(1280, 720),
              isInitialized: true,
              playbackSpeed: 1.25,
            );
          for (final size in _screens) {
            tester.view.physicalSize = size;
            await tester.pumpWidget(const SizedBox());
            await tester.pumpWidget(
              host(
                app,
                Scaffold(
                  body: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: ApiMediaPlayer(
                      controller: video,
                      name: _longFileName,
                      access: access,
                      onCommand: (command) async => true,
                    ),
                  ),
                ),
                brightness: brightness,
              ),
            );
            await tester.pumpAndSettle();
            expect(find.text('1.25×'), findsOneWidget);
            await _tap(tester, find.byKey(const Key('media-fullscreen')));
            await tester.ensureVisible(find.byKey(const Key('media-speed')));
            expect(tester.takeException(), isNull, reason: '$size fullscreen');
            expect(find.text(_longFileName), findsOneWidget);
            await _tap(tester, find.byKey(const Key('media-fullscreen-back')));
            expect(
              find.byKey(const Key('media-fullscreen-page')),
              findsNothing,
            );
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
