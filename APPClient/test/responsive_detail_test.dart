import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opc_app/core/app_controller.dart';
import 'package:opc_app/data/models.dart';
import 'package:opc_app/features/api_file_card.dart';
import 'package:opc_app/features/api_forms.dart';
import 'package:opc_app/features/api_work_page.dart';

import 'api_ui_test.dart' show LiveUiRepository, host, record, tapKey;

Widget largeText(Widget child) => Builder(
  builder: (context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(2)),
    child: child,
  ),
);

void main() {
  for (final locale in ['ja', 'zh']) {
    for (final size in [const Size(320, 640), const Size(800, 320)]) {
      testWidgets('full file names and removal remain usable, $locale $size', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final repo = LiveUiRepository();
        final app = AppController(repo);
        addTearDown(app.dispose);
        await app.setLocale(Locale(locale));
        const name =
            '顧客確認用_原型設計と初回テスト納品_超長的中文附件名稱_20261027_abcdef0123456789.docx';
        RemoteFile? removed;
        await tester.pumpWidget(
          host(
            app,
            largeText(
              Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: ApiFileList(
                    app: app,
                    files: const [
                      RemoteFile(
                        id: 'long-file',
                        name: name,
                        sizeBytes: 2400000,
                        scanStatus: 'pending',
                      ),
                    ],
                    onRemove: (file) => removed = file,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final paragraph = tester.renderObject<RenderParagraph>(find.text(name));
        expect(paragraph.didExceedMaxLines, isFalse);
        final bounds = tester.getRect(find.text(name));
        expect(bounds.left, greaterThanOrEqualTo(20));
        expect(bounds.right, lessThanOrEqualTo(size.width - 20));
        expect(find.byType(FileTypeCover), findsOneWidget);
        expect(repo.metadataReads, 0);
        await tester.ensureVisible(find.byIcon(Icons.close));
        await tester.tap(find.byIcon(Icons.close));
        await tester.pumpAndSettle();
        expect(removed?.id, 'long-file');
        expect(repo.metadataReads, 0);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets(
      'acceptance actions stay separate and functional at 320dp, $locale',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final repo = LiveUiRepository()
          ..item = record(
            state: 'awaiting_acceptance',
            deliveries: const [
              Delivery(
                version: 4,
                sourceName: 'source.zip',
                sourceRef: '',
                guideName: '操作手順と客户验收说明',
                testName: '测试证据と実施結果',
                note: '本次提交完整交付物，请客户确认。',
                published: true,
              ),
            ],
          );
        final app = AppController(repo);
        addTearDown(app.dispose);
        await app.setLocale(Locale(locale));
        await tester.pumpWidget(
          host(app, largeText(ApiWorkPage(app: app, id: 'request-1'))),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final revision = tester.getRect(find.byKey(const Key('api-revision')));
        final acceptance = tester.getRect(
          find.byKey(const Key('api-accept-delivery')),
        );
        expect(revision.bottom, lessThanOrEqualTo(acceptance.top));
        expect(revision.height, greaterThanOrEqualTo(48));
        expect(acceptance.height, greaterThanOrEqualTo(48));
        await tapKey(tester, 'api-accept-delivery');
        expect(repo.accepted, 0);
        await tapKey(tester, 'api-confirm-dialog');
        expect(repo.accepted, 4);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
