import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opc_app/core/app_controller.dart';
import 'package:opc_app/data/models.dart';
import 'package:opc_app/features/api_request_dates.dart';
import 'package:opc_app/features/api_workspace.dart';

import 'api_ui_test.dart' show LiveUiRepository, host, tapKey;

WorkItem editableItem({String mode = 'schedule_files'}) => WorkItem(
  id: 'request-1',
  title: '运营整理标题',
  description: '运营整理后的范围说明。',
  originalDescription: '客户原文：开发预约与客户信息管理系统。',
  originalTiming: '2027-12-31',
  originalBudget: 'JPY 200000',
  category: 'development',
  duration: '两周',
  status: WorkStatus.developing,
  ownerId: 'customer-1',
  providerId: 'provider-1',
  createdAt: DateTime.utc(2026),
  engagementId: mode == 'full' ? null : 'engagement-1',
  customerEditMode: mode,
  customerSchedule: RequestSchedule(
    completionDate: DateTime(2027, 12, 31),
    prototypeDate: DateTime(2027, 10, 1),
  ),
  files: const [
    RemoteFile(
      id: 'file-1',
      name: '客户原始附件.txt',
      sizeBytes: 20,
      scanStatus: 'clean',
    ),
  ],
);

Future<DateTime> pickMilestone(WidgetTester tester, String key) async {
  await tapKey(tester, key);
  final picker = find.byType(DatePickerDialog);
  final date = tester.widget<DatePickerDialog>(picker).initialDate!;
  await tester.tap(
    find.widgetWithText(
      TextButton,
      MaterialLocalizations.of(tester.element(picker)).okButtonLabel,
    ),
  );
  await tester.pumpAndSettle();
  return date;
}

void main() {
  testWidgets(
    'four optional milestones use calendar cap and survive draft save',
    (tester) async {
      final repo = LiveUiRepository()
        ..saved = RequestDraft(
          description: '客户希望开发内部业务系统并提交源码。',
          timing: '2027-12-31',
          budget: 'JPY 相談',
        );
      final app = AppController(repo);
      addTearDown(app.dispose);
      await app.setLocale(const Locale('zh'));
      await tester.pumpWidget(host(app, ApiRequestPage(app: app)));
      await tester.pumpAndSettle();
      for (final key in [
        'prototype',
        'first-test',
        'integration',
        'launch-test',
      ]) {
        await tapKey(tester, 'api-request-$key');
        final picker = find.byType(DatePickerDialog);
        expect(
          tester.widget<DatePickerDialog>(picker).lastDate,
          DateTime(2027, 12, 31),
        );
        await tester.tap(
          find.widgetWithText(
            TextButton,
            MaterialLocalizations.of(tester.element(picker)).okButtonLabel,
          ),
        );
        await tester.pumpAndSettle();
      }
      await tapKey(tester, 'api-save-draft');
      final draft = repo.saved!;
      expect(draft.prototypeDate, isNotNull);
      expect(draft.firstTestDate, draft.prototypeDate);
      expect(draft.integrationDate, draft.prototypeDate);
      expect(draft.launchTestDate, draft.prototypeDate);
      expect(draft.prototypeDate!.isAfter(draft.completionDate!), isFalse);
      await tapKey(tester, 'api-request-prototype-clear');
      await tapKey(tester, 'api-save-draft');
      expect(repo.saved!.prototypeDate, isNull);
      expect(repo.saved!.firstTestDate, isNotNull);
    },
  );

  testWidgets(
    'milestone beyond completion blocks submission until explicitly corrected',
    (tester) async {
      final repo = LiveUiRepository()
        ..saved = RequestDraft(
          description: '客户希望开发内部预约系统并交付源码。',
          timing: '2027-01-15',
          budget: 'JPY 相談',
          prototypeDate: DateTime(2027, 2, 15),
        );
      final app = AppController(repo);
      addTearDown(app.dispose);
      await app.setLocale(const Locale('zh'));
      await tester.pumpWidget(host(app, ApiRequestPage(app: app)));
      await tester.pumpAndSettle();
      await tapKey(tester, 'api-submit-request');
      expect(repo.submitted, isNull);
      expect(find.text('日期须满足：原型 ≤ 首测 ≤ 集成 ≤ 上线测试 ≤ 期望完成'), findsWidgets);
      await pickMilestone(tester, 'api-request-prototype');
      await tapKey(tester, 'api-submit-request');
      expect(repo.submitted!.prototypeDate, DateTime(2027, 1, 15));
      expect(repo.submitted!.completionDate, DateTime(2027, 1, 15));
    },
  );

  testWidgets(
    'calendar bounds span optional gaps and cancellation keeps dates',
    (tester) async {
      final repo = LiveUiRepository()
        ..saved = RequestDraft(
          description: '客户希望开发内部预约系统并交付源码。',
          timing: '2027-12-31',
          budget: 'JPY 相談',
          prototypeDate: DateTime(2027, 10, 1),
          integrationDate: DateTime(2027, 11, 1),
        );
      final app = AppController(repo);
      addTearDown(app.dispose);
      await app.setLocale(const Locale('zh'));
      await tester.pumpWidget(host(app, ApiRequestPage(app: app)));
      await tester.pumpAndSettle();
      await tapKey(tester, 'api-request-first-test');
      final picker = find.byType(DatePickerDialog);
      final dialog = tester.widget<DatePickerDialog>(picker);
      expect(dialog.firstDate, DateTime(2027, 10, 1));
      expect(dialog.lastDate, DateTime(2027, 11, 1));
      await tester.tap(
        find.widgetWithText(
          TextButton,
          MaterialLocalizations.of(tester.element(picker)).cancelButtonLabel,
        ),
      );
      await tester.pumpAndSettle();
      await tapKey(tester, 'api-save-draft');
      expect(repo.saved!.firstTestDate, isNull);
      expect(repo.saved!.prototypeDate, DateTime(2027, 10, 1));
      expect(repo.saved!.integrationDate, DateTime(2027, 11, 1));
      await tapKey(tester, 'api-request-launch-test');
      final last = tester.widget<DatePickerDialog>(
        find.byType(DatePickerDialog),
      );
      expect(last.firstDate, DateTime(2027, 11, 1));
      expect(last.lastDate, DateTime(2027, 12, 31));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'legacy reversed dates block saves and conflicting calendar can be recovered by clear',
    (tester) async {
      final original = RequestDraft(
        description: '客户希望开发内部预约系统并交付源码。',
        timing: '2027-12-31',
        budget: 'JPY 相談',
        prototypeDate: DateTime(2027, 11, 1),
        integrationDate: DateTime(2027, 10, 1),
      );
      final repo = LiveUiRepository()..saved = original;
      final app = AppController(repo);
      addTearDown(app.dispose);
      await app.setLocale(const Locale('zh'));
      await tester.pumpWidget(host(app, ApiRequestPage(app: app)));
      await tester.pumpAndSettle();
      await tapKey(tester, 'api-submit-request');
      expect(repo.submitted, isNull);
      await tapKey(tester, 'api-save-draft');
      expect(identical(repo.saved, original), isTrue);
      await tapKey(tester, 'api-request-first-test');
      expect(find.byType(DatePickerDialog), findsNothing);
      expect(tester.takeException(), isNull);
      await tapKey(tester, 'api-request-prototype-clear');
      await tapKey(tester, 'api-request-first-test');
      expect(find.byType(DatePickerDialog), findsOneWidget);
      final picker = find.byType(DatePickerDialog);
      await tester.tap(
        find.widgetWithText(
          TextButton,
          MaterialLocalizations.of(tester.element(picker)).cancelButtonLabel,
        ),
      );
      await tester.pumpAndSettle();
      await tapKey(tester, 'api-submit-request');
      expect(repo.submitted!.prototypeDate, isNull);
      expect(repo.submitted!.integrationDate, DateTime(2027, 10, 1));
    },
  );

  testWidgets(
    'completion can be shortened without silently changing milestones',
    (tester) async {
      final repo = LiveUiRepository()
        ..saved = RequestDraft(
          description: '客户希望开发内部预约系统并交付源码。',
          timing: '2027-01-31',
          budget: 'JPY 相談',
          prototypeDate: DateTime(2027, 1, 20),
        );
      final app = AppController(repo);
      addTearDown(app.dispose);
      await app.setLocale(const Locale('zh'));
      await tester.pumpWidget(host(app, ApiRequestPage(app: app)));
      await tester.pumpAndSettle();
      await tapKey(tester, 'api-request-timing');
      await tester.tap(find.text('15').last);
      final picker = find.byType(DatePickerDialog);
      await tester.tap(
        find.widgetWithText(
          TextButton,
          MaterialLocalizations.of(tester.element(picker)).okButtonLabel,
        ),
      );
      await tester.pumpAndSettle();
      await tapKey(tester, 'api-submit-request');
      expect(repo.submitted, isNull);
      expect(
        tester
            .widget<ApiRequestDateField>(
              find.byWidgetPredicate(
                (widget) =>
                    widget is ApiRequestDateField &&
                    widget.fieldKey == 'api-request-prototype',
              ),
            )
            .value,
        '2027-01-20',
      );
      await tapKey(tester, 'api-request-prototype-clear');
      await tapKey(tester, 'api-submit-request');
      expect(repo.submitted!.completionDate, DateTime(2027, 1, 15));
      expect(repo.submitted!.prototypeDate, isNull);
    },
  );

  testWidgets(
    'timeline keeps semantic stage order and flags legacy reverse dates',
    (tester) async {
      final app = AppController(LiveUiRepository());
      addTearDown(app.dispose);
      await app.setLocale(const Locale('zh'));
      await tester.pumpWidget(
        host(
          app,
          SingleChildScrollView(
            child: ApiRequestTimeline(
              schedule: RequestSchedule(
                completionDate: DateTime(2027, 12, 31),
                prototypeDate: DateTime(2027, 11, 1),
                firstTestDate: DateTime(2027, 10, 1),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('日期须满足：原型 ≤ 首测 ≤ 集成 ≤ 上线测试 ≤ 期望完成'), findsOneWidget);
      final prototype = tester.getTopLeft(
        find.byKey(const Key('request-timeline-prototype')),
      );
      final firstTest = tester.getTopLeft(
        find.byKey(const Key('request-timeline-first-test')),
      );
      expect(prototype.dy, lessThan(firstTest.dy));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ongoing edit locks customer body budget and classification but permits dates and attachment removal',
    (tester) async {
      final repo = LiveUiRepository()..item = editableItem();
      final app = AppController(repo);
      addTearDown(app.dispose);
      await app.setLocale(const Locale('zh'));
      await tester.pumpWidget(
        host(app, ApiRequestPage(app: app, item: repo.item)),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const Key('api-request-description')),
            )
            .enabled,
        isFalse,
      );
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('api-request-budget')))
            .enabled,
        isFalse,
      );
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const Key('api-request-description')),
            )
            .controller!
            .text,
        repo.item.originalDescription,
      );
      expect(find.byKey(const Key('api-save-draft')), findsNothing);
      expect(find.byType(DropdownButtonFormField<String>), findsNWidgets(2));
      for (final field in tester.widgetList<DropdownButtonFormField<String>>(
        find.byType(DropdownButtonFormField<String>),
      )) {
        expect(field.onChanged, isNull);
      }
      await pickMilestone(tester, 'api-request-first-test');
      final remove = find.byTooltip('移除附件');
      await tester.ensureVisible(remove);
      await tester.tap(remove);
      await tester.pumpAndSettle();
      await tapKey(tester, 'api-save-request-changes');
      expect(repo.updatedId, 'request-1');
      expect(repo.updated!.files, isEmpty);
      expect(repo.updated!.firstTestDate, isNotNull);
      expect(repo.updated!.description, repo.item.originalDescription);
      expect(repo.updated!.budget, 'JPY 200000');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'waiting claim edit uses original raw text and exposes all fields',
    (tester) async {
      final repo = LiveUiRepository()..item = editableItem(mode: 'full');
      final app = AppController(repo);
      addTearDown(app.dispose);
      await app.setLocale(const Locale('zh'));
      await tester.pumpWidget(
        host(app, ApiRequestPage(app: app, item: repo.item)),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const Key('api-request-description')),
            )
            .enabled,
        isTrue,
      );
      await tester.enterText(
        find.byKey(const Key('api-request-description')),
        '客户新增要求：支持预约变更及统计查询功能。',
      );
      await tester.enterText(
        find.byKey(const Key('api-request-budget')),
        'JPY 300000',
      );
      expect(find.textContaining('重新提交后台审核'), findsOneWidget);
      await tapKey(tester, 'api-save-request-changes');
      expect(repo.updated!.description, contains('客户新增要求'));
      expect(repo.updated!.budget, 'JPY 300000');
    },
  );

  testWidgets(
    'details expose server-authorized edit and customer planned timeline only',
    (tester) async {
      final repo = LiveUiRepository()..item = editableItem();
      final app = AppController(repo);
      addTearDown(app.dispose);
      await app.setLocale(const Locale('zh'));
      await tester.pumpWidget(
        host(app, ApiWorkPage(app: app, id: repo.item.id)),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('api-edit-request')), findsOneWidget);
      expect(
        find.byKey(const Key('request-milestone-timeline')),
        findsOneWidget,
      );
      expect(find.byType(ApiRequestTimeline), findsOneWidget);
      expect(find.text('期望完成时间: 两周'), findsNothing);
      expect(find.byIcon(Icons.check_circle), findsNothing);
      await tapKey(tester, 'api-edit-request');
      expect(find.byType(ApiRequestPage), findsOneWidget);
      expect(find.text('修改时间与附件'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final language in ['ja', 'zh']) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'milestone form and timeline $language $brightness fit 320px at large text',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(320, 740);
          tester.platformDispatcher.textScaleFactorTestValue = 1.4;
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final repo = LiveUiRepository()..item = editableItem();
          final app = AppController(repo);
          addTearDown(app.dispose);
          await app.setLocale(Locale(language));
          await tester.pumpWidget(
            host(
              app,
              ApiRequestPage(app: app, item: repo.item),
              brightness: brightness,
            ),
          );
          await tester.pumpAndSettle();
          await pickMilestone(tester, 'api-request-launch-test');
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(
            host(
              app,
              ApiWorkPage(app: app, id: repo.item.id),
              brightness: brightness,
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('request-milestone-timeline')),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
