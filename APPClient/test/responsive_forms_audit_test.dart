import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opc_app/core/app_controller.dart';
import 'package:opc_app/core/theme.dart';
import 'package:opc_app/core/widgets.dart';
import 'package:opc_app/data/models.dart';
import 'package:opc_app/data/repository.dart';
import 'package:opc_app/features/api_classifications.dart';
import 'package:opc_app/features/api_forms.dart';
import 'package:opc_app/features/api_negotiation_page.dart';
import 'package:opc_app/features/api_request_dates.dart';
import 'package:opc_app/l10n/app_localizations.dart';

import 'api_ui_test.dart' show LiveUiRepository;
import 'layout_audit_support.dart';

const _longPlatformJa = '日本国内店舗向けの予約と顧客データを管理する業務用Web開発';
const _longPlatformZh = '面向日本国内门店的预约登记和客户数据管理业务Web开发';
const _longTypeJa = '顧客と内部担当者が資料と進捗を確認する汎用情報システム';
const _longTypeZh = '客户与内部承接者共同确认资料和项目进度的通用信息化系统';
const _longFile = '客户確認用_日本国内店舗の予約管理システム_構築手順と検証結果_20261027.zip';
const _longText =
    '客户希望保留真实资料和操作记录，明确本次范围、排除项与验收标准。'
    '日本国内の担当者が確認できるよう、必要な資料と具体的な操作手順を共有します。';

class _AuditRepository extends LiveUiRepository {
  _AuditRepository({bool provider = false}) {
    if (provider) {
      user = const UserSession(
        id: 'provider-1',
        name: '日本国内開発担当者',
        email: 'provider@example.jp',
        role: UserRole.provider,
        authorized: true,
      );
    }
  }

  int confirmations = 0;
  bool hasProposal = false;

  @override
  Future<RequestClassifications> requestClassifications() async =>
      const RequestClassifications(
        platforms: [
          RequestClassification(
            code: 'web-long',
            nameJa: _longPlatformJa,
            nameZh: _longPlatformZh,
          ),
        ],
        developmentTypes: [
          RequestClassification(
            code: 'information-long',
            nameJa: _longTypeJa,
            nameZh: _longTypeZh,
          ),
        ],
      );

  @override
  Future<RemoteFile> uploadFile(String name, Uint8List bytes) async =>
      RemoteFile(
        id: 'uploaded-source',
        name: name,
        sizeBytes: bytes.length,
        scanStatus: 'clean',
      );

  @override
  Future<Negotiation> negotiation(String threadId) async => Negotiation({
    'thread_id': threadId,
    'request_id': 'request-1',
    'provider_id': 'provider-1',
    'provider_name': '日本国内の業務システム開発を担当する内部メンバー',
    'customer_id': 'customer-1',
    'available': true,
    'publication_id': 'publication-1',
    'scope': {
      'title': '日本国内店舗の予約管理と客户数据检索系统',
      'included_scope': _longText,
      'excluded_scope': _longText,
      'deliverables': [_longText],
      'acceptance_criteria': [_longText],
      'revision_terms': _longText,
    },
    'proposal': hasProposal
        ? {
            'id': 'proposal-1',
            'publication_id': 'publication-1',
            'terms': _longText,
            'quoted_amount': 99999999999999,
            'due_at': '2027-02-28T09:00:00Z',
            'confirmed_at': null,
            'row_version': 1,
          }
        : null,
  }, const []);

  @override
  Future<void> confirmClaim(Negotiation negotiation) async {
    confirmations++;
  }
}

const _sizes = [320.0, 360.0, 411.0];
const _scales = [1.0, 1.3, 1.5, 2.0];

Size _screen(double width) => Size(
  width,
  width == 320
      ? 640
      : width == 360
      ? 740
      : 844,
);

void _viewport(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

Widget _host(Widget home, String language, double scale) => MaterialApp(
  locale: Locale(language),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  theme: layoutAuditTheme(
    opcTheme(scale == 1.3 || scale == 2 ? Brightness.dark : Brightness.light),
  ),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: home,
);

Widget _surface(Widget child) => Scaffold(
  body: SingleChildScrollView(
    padding: const EdgeInsets.all(20),
    child: OpcCard(child: child),
  ),
);

Future<void> _reach(WidgetTester tester, Finder target) async {
  expect(target, findsOneWidget);
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await _reach(tester, target);
  await tester.tap(target);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

RenderParagraph _renderParagraph(WidgetTester tester, Finder target) {
  final render = tester.renderObject(target);
  return render is RenderParagraph
      ? render
      : tester.renderObject<RenderParagraph>(
          find.descendant(of: target, matching: find.byType(RichText)).first,
        );
}

void _paragraph(WidgetTester tester, Finder target, {double? scale}) {
  expect(target, findsOneWidget);
  final paragraph = _renderParagraph(tester, target);
  expect(paragraph.didExceedMaxLines, isFalse);
  // InputDecorator keeps ellipsis as a fallback even when all text fits.
  // Compare the complete natural layout below, rather than that unused policy.
  if (scale != null) {
    expect(paragraph.textScaler.scale(10), closeTo(scale * 10, .01));
  }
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
    lessThanOrEqualTo(paragraph.size.height + .1),
    reason: paragraph.text.toPlainText(),
  );
  painter.dispose();
}

void _dateDisplay(WidgetTester tester, String key, double width, double scale) {
  final field = find.byKey(Key(key));
  final editable = find.descendant(
    of: field,
    matching: find.byType(EditableText),
  );
  final state = tester.state<EditableTextState>(editable);
  final render = state.renderEditable;
  final material = MaterialLocalizations.of(tester.element(field));
  final date = DateTime(2027, 2, 28);
  final localized = material.formatShortDate(date);
  final compact = material.formatCompactDate(date);
  double textWidth(String value) {
    final painter = TextPainter(
      text: TextSpan(text: value, style: (render.text as TextSpan).style),
      textDirection: render.textDirection,
      textScaler: render.textScaler,
      locale: render.locale,
    )..layout();
    final result = painter.width;
    painter.dispose();
    return result;
  }

  final shown = tester.widget<TextFormField>(field).controller!.text;
  final localizedWidth = textWidth(localized);
  final compactWidth = textWidth(compact);
  // 完整本地化日期或紧凑日期均合法；验证实际显示完整，不复刻布局选择算法。
  expect(shown, anyOf(localized, compact));
  final layout = TextPainter(
    text: render.text,
    textDirection: render.textDirection,
    textScaler: render.textScaler,
    locale: render.locale,
    strutStyle: render.strutStyle,
  )..layout(maxWidth: render.size.width);
  if (textWidth(shown) <= render.size.width) {
    expect(layout.computeLineMetrics(), hasLength(1));
  }
  expect(layout.height, lessThanOrEqualTo(render.size.height + .1));
  layout.dispose();
  expect(render.textScaler.scale(10), closeTo(scale * 10, .01));
  if (shown != localized) {
    final fullValue = find.ancestor(
      of: field,
      matching: find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.value == localized,
      ),
    );
    expect(fullValue, findsOneWidget);
    final semantics = tester.ensureSemantics();
    try {
      expect(
        tester.getSemantics(fullValue).getSemanticsData().value,
        contains(localized),
      );
    } finally {
      semantics.dispose();
    }
  }
  if (hasAuditFont && width == 320 && scale == 2) {
    debugPrint(
      'DATE_AUDIT localized=$localized natural=$localizedWidth available=${render.size.width} compact=$compactWidth shown=$shown',
    );
  }
}

void _separateCounter(
  WidgetTester tester,
  String key,
  String error,
  Finder counter,
  double scale,
) {
  final field = find.byKey(Key(key));
  final message = find.descendant(of: field, matching: find.text(error));
  expect(message, findsOneWidget);
  final errorRect = tester.getRect(message);
  final counterRect = tester.getRect(counter);
  expect(counterRect.top, greaterThanOrEqualTo(errorRect.bottom - .1));
  expect(errorRect.overlaps(counterRect), isFalse);
  final paragraph = tester.renderObject<RenderParagraph>(message);
  expect(
    paragraph.constraints.maxWidth,
    greaterThanOrEqualTo(tester.getRect(field).width - 32),
  );
  _paragraph(tester, counter, scale: scale);
  final style = _renderParagraph(tester, counter).text.style!;
  expect(
    style.fontSize,
    Theme.of(tester.element(field)).textTheme.bodySmall!.fontSize,
  );
}

void _buttons(WidgetTester tester, {Finder? within}) {
  final buttons = find.byWidgetPredicate((w) => w is ButtonStyleButton);
  final targets = within == null
      ? buttons
      : find.descendant(of: within, matching: buttons);
  for (final element in targets.evaluate()) {
    final button = find.byElementPredicate((e) => e == element);
    final bounds = tester.getRect(button);
    expect(bounds.height, greaterThanOrEqualTo(47.99));
    expect(bounds.width, greaterThanOrEqualTo(47.99));
    for (final label
        in find
            .descendant(of: button, matching: find.byType(Text))
            .evaluate()) {
      final text = find.byElementPredicate((e) => e == label);
      _paragraph(tester, text);
      final rect = tester.getRect(text);
      expect(rect.top, greaterThanOrEqualTo(bounds.top - .1));
      expect(rect.bottom, lessThanOrEqualTo(bounds.bottom + .1));
      expect(rect.left, greaterThanOrEqualTo(bounds.left - .1));
      expect(rect.right, lessThanOrEqualTo(bounds.right + .1));
    }
  }
}

Future<void> _disposePage(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadLayoutAuditFonts);
  final fontLabel = hasAuditFont ? 'external device font' : 'default test font';
  for (final language in ['zh', 'ja']) {
    testWidgets(
      'filled required dates do not reserve hidden hint space / $language / $fontLabel',
      (tester) async {
        _viewport(tester);
        tester.view.physicalSize = const Size(320, 640);
        final strings = lookupAppLocalizations(Locale(language));
        for (final scale in [2.0, 1.0]) {
          for (final value in ['2027-02-28', '']) {
            await tester.pumpWidget(
              _host(
                _surface(
                  ApiRequestDateField(
                    fieldKey: 'audit-filled-required',
                    label: strings.apiTiming,
                    value: value,
                    onChanged: (_) {},
                  ),
                ),
                language,
                scale,
              ),
            );
            await tester.pumpAndSettle();
            final field = find.byKey(const Key('audit-filled-required'));
            final bounds = tester.getRect(field);
            final editable = find.descendant(
              of: field,
              matching: find.byType(EditableText),
            );
            final render = tester
                .state<EditableTextState>(editable)
                .renderEditable;
            if (value.isNotEmpty) {
              expect(
                bounds.height,
                lessThanOrEqualTo(render.size.height + 32),
                reason:
                    'A hidden multiline hint must not set the filled input height',
              );
              final painter = TextPainter(
                text: render.text,
                textDirection: render.textDirection,
                textScaler: render.textScaler,
                locale: render.locale,
                strutStyle: render.strutStyle,
              )..layout(maxWidth: render.size.width);
              if (painter.computeLineMetrics().length == 1) {
                expect(bounds.height, lessThanOrEqualTo(scale == 1 ? 72 : 88));
              }
              painter.dispose();
              _dateDisplay(tester, 'audit-filled-required', 320, scale);
              if (hasAuditFont) {
                debugPrint(
                  'FILLED_DATE_AUDIT $language scale=$scale inputHeight=${bounds.height} textHeight=${render.size.height}',
                );
              }
            } else {
              final hint = find.descendant(
                of: field,
                matching: find.text(strings.apiPickCompletionDate),
              );
              _paragraph(tester, hint);
              final hintHeight = _renderParagraph(tester, hint).size.height;
              expect(bounds.height, greaterThanOrEqualTo(hintHeight + 20));
            }
            final picker = find.byKey(const Key('audit-filled-required-pick'));
            expect(tester.getRect(picker).height, greaterThanOrEqualTo(47.99));
            expect(tester.takeException(), isNull);
            await _disposePage(tester);
          }
        }
      },
    );
    testWidgets(
      'date fields, validation and calendar / $language / $fontLabel',
      (tester) async {
        _viewport(tester);
        final strings = lookupAppLocalizations(Locale(language));
        for (final width in _sizes) {
          tester.view.physicalSize = _screen(width);
          for (final scale in _scales) {
            final form = GlobalKey<FormState>();
            var value = '2027-02-28';
            await tester.pumpWidget(
              _host(
                _surface(
                  StatefulBuilder(
                    builder: (context, setState) => Form(
                      key: form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ApiRequestDateField(
                            fieldKey: 'audit-required-date',
                            label: strings.apiTiming,
                            value: '',
                            onChanged: (_) {},
                          ),
                          const Gap(16),
                          ApiRequestDateField(
                            fieldKey: 'audit-prototype',
                            label: strings.requestPrototypeDate,
                            value: value,
                            optional: true,
                            firstDate: DateTime(2027, 2, 1),
                            lastDate: DateTime(2027, 3, 1),
                            onChanged: (next) => setState(() => value = next),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                language,
                scale,
              ),
            );
            await tester.pumpAndSettle();
            form.currentState!.validate();
            await tester.pumpAndSettle();
            _paragraph(tester, find.text(strings.apiTiming), scale: scale);
            _paragraph(
              tester,
              find.text(strings.requestPrototypeDate),
              scale: scale,
            );
            _dateDisplay(tester, 'audit-prototype', width, scale);
            _paragraph(tester, find.text(strings.apiPickCompletionDate).last);
            for (final key in [
              'audit-prototype-clear',
              'audit-prototype-pick',
            ]) {
              final action = find.byKey(Key(key));
              final rect = tester.getRect(action);
              expect(rect.width, greaterThanOrEqualTo(48));
              expect(rect.height, greaterThanOrEqualTo(48));
            }
            await _tap(tester, find.byKey(const Key('audit-prototype-pick')));
            final dialog = find.byType(DatePickerDialog);
            expect(dialog, findsOneWidget);
            _buttons(tester, within: dialog);
            expect(tester.takeException(), isNull);
            Navigator.of(tester.element(dialog)).pop();
            await tester.pumpAndSettle();
            expect(value, '2027-02-28');
            await _tap(tester, find.byKey(const Key('audit-prototype-clear')));
            expect(value, '');
            await _disposePage(tester);
          }
        }
      },
    );

    testWidgets('classification menu and selection / $language / $fontLabel', (
      tester,
    ) async {
      _viewport(tester);
      final repository = _AuditRepository();
      final app = AppController(repository);
      addTearDown(app.dispose);
      await app.setLocale(Locale(language));
      for (final width in _sizes) {
        tester.view.physicalSize = _screen(width);
        for (final scale in _scales) {
          String? platform;
          String? type;
          await tester.pumpWidget(
            _host(
              _surface(
                StatefulBuilder(
                  builder: (_, setState) => ApiClassificationFields(
                    app: app,
                    platformCode: platform,
                    developmentTypeCode: type,
                    onPlatformChanged: (next) =>
                        setState(() => platform = next),
                    onTypeChanged: (next) => setState(() => type = next),
                  ),
                ),
              ),
              language,
              scale,
            ),
          );
          await tester.pumpAndSettle();
          for (final choice in [
            (
              'classification-platform',
              language == 'ja' ? _longPlatformJa : _longPlatformZh,
            ),
            (
              'classification-type',
              language == 'ja' ? _longTypeJa : _longTypeZh,
            ),
          ]) {
            Finder field() => find.byWidgetPredicate(
              (w) =>
                  w is DropdownButtonFormField<String> &&
                  w.key.toString().contains(choice.$1),
            );
            await _tap(tester, field());
            final item = find.text(choice.$2).last;
            await _reach(tester, item);
            _paragraph(tester, item, scale: scale);
            final menuItem = find.ancestor(
              of: item,
              matching: find.byType(DropdownMenuItem<String>),
            );
            expect(tester.getRect(menuItem).height, greaterThanOrEqualTo(48));
            await _tap(tester, item);
            final selected = find.text(choice.$2);
            _paragraph(tester, selected, scale: scale);
            final bounds = tester.getRect(field());
            final textBounds = tester.getRect(selected);
            expect(textBounds.top, greaterThanOrEqualTo(bounds.top - .1));
            expect(textBounds.bottom, lessThanOrEqualTo(bounds.bottom + .1));
          }
          expect(platform, 'web-long');
          expect(type, 'information-long');
          await _disposePage(tester);
        }
      }
    });

    testWidgets('request and delivery validation / $language / $fontLabel', (
      tester,
    ) async {
      _viewport(tester);
      final repository = _AuditRepository()
        ..saved = RequestDraft(description: '', timing: '', budget: '');
      final app = AppController(repository);
      addTearDown(app.dispose);
      await app.setLocale(Locale(language));
      final strings = lookupAppLocalizations(app.locale);
      for (final width in _sizes) {
        tester.view.physicalSize = _screen(width);
        for (final scale in _scales) {
          await tester.pumpWidget(
            _host(ApiRequestPage(app: app), language, scale),
          );
          await tester.pumpAndSettle();
          await _tap(tester, find.byKey(const Key('api-submit-request')));
          for (final error in [
            strings.errorDescription,
            strings.apiPickCompletionDate,
            strings.apiRequired,
          ]) {
            _paragraph(tester, find.text(error).last);
          }
          _separateCounter(
            tester,
            'api-request-description',
            strings.errorDescription,
            find.text('0/4000'),
            scale,
          );
          _buttons(tester);
          expect(repository.submitted, isNull);
          await _disposePage(tester);
          await tester.pumpWidget(
            _host(ApiDeliveryPage(app: app, id: 'request-1'), language, scale),
          );
          await tester.pumpAndSettle();
          await _tap(tester, find.byKey(const Key('api-submit-delivery')));
          _paragraph(tester, find.text(strings.errorSource).first);
          for (final entry in ['guide', 'tests', 'note'].asMap().entries) {
            _separateCounter(
              tester,
              'api-delivery-${entry.value}',
              strings.apiRequired,
              find.text('0/12000').at(entry.key),
              scale,
            );
          }
          for (final label in [
            strings.apiSourceCommit,
            strings.apiSourceArchiveRef,
          ]) {
            _paragraph(tester, find.text(label), scale: scale);
          }
          _buttons(tester);
          expect(repository.delivery, isNull);
          await _disposePage(tester);
        }
      }
    });

    testWidgets('source file menu with long data / $language / $fontLabel', (
      tester,
    ) async {
      _viewport(tester);
      const channel = MethodChannel('miguelruivo.flutter.plugins.filepicker');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (_) async => [
              {
                'name': _longFile,
                'size': 3,
                'bytes': Uint8List.fromList([1, 2, 3]),
              },
            ],
          );
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
      final app = AppController(_AuditRepository(provider: true));
      addTearDown(app.dispose);
      await app.setLocale(Locale(language));
      for (final width in _sizes) {
        tester.view.physicalSize = _screen(width);
        for (final scale in _scales) {
          await tester.pumpWidget(
            _host(ApiDeliveryPage(app: app, id: 'request-1'), language, scale),
          );
          await tester.pumpAndSettle();
          final url =
              'https://example.jp/${'source_repository/' * 10}${'a' * 64}';
          await tester.enterText(
            find.byKey(const Key('api-source-repository')),
            url,
          );
          await tester.enterText(
            find.byKey(const Key('api-source-commit')),
            'a' * 64,
          );
          await _tap(tester, find.byKey(const Key('api-file-pick')));
          final menu = find.byType(DropdownButtonFormField<String>);
          await _tap(tester, menu);
          final menuText = find.text(_longFile).last;
          await _reach(tester, menuText);
          _paragraph(tester, menuText, scale: scale);
          await _tap(tester, menuText);
          final selected = find.descendant(
            of: menu,
            matching: find.text(_longFile),
          );
          _paragraph(tester, selected, scale: scale);
          final fieldRect = tester.getRect(menu);
          expect(
            tester.getRect(selected).bottom,
            lessThanOrEqualTo(fieldRect.bottom + .1),
          );
          expect(
            tester
                .widget<TextFormField>(
                  find.byKey(const Key('api-source-repository')),
                )
                .controller!
                .text,
            url,
          );
          expect(find.byKey(const Key('api-source-archive-ref')), findsNothing);
          _buttons(tester);
          await _disposePage(tester);
        }
      }
    });

    testWidgets('provider proposal and due calendar / $language / $fontLabel', (
      tester,
    ) async {
      _viewport(tester);
      final repository = _AuditRepository(provider: true);
      final app = AppController(repository);
      addTearDown(app.dispose);
      await app.setLocale(Locale(language));
      for (final width in _sizes) {
        tester.view.physicalSize = _screen(width);
        for (final scale in _scales) {
          await tester.pumpWidget(
            _host(
              ApiNegotiationPage(app: app, threadId: 'thread-1'),
              language,
              scale,
            ),
          );
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(const Key('negotiation-terms')),
            _longText,
          );
          await tester.enterText(
            find.byKey(const Key('negotiation-amount')),
            '99999999999999',
          );
          await _tap(tester, find.byKey(const Key('negotiation-due')));
          final dialog = find.byType(DatePickerDialog);
          _buttons(tester, within: dialog);
          final material = MaterialLocalizations.of(tester.element(dialog));
          await _tap(
            tester,
            find.descendant(
              of: dialog,
              matching: find.text(material.okButtonLabel),
            ),
          );
          _buttons(tester);
          await _reach(tester, find.byKey(const Key('negotiation-propose')));
          expect(tester.takeException(), isNull);
          await _disposePage(tester);
        }
      }
    });

    testWidgets('customer proposal confirmation / $language / $fontLabel', (
      tester,
    ) async {
      _viewport(tester);
      final repository = _AuditRepository()..hasProposal = true;
      final app = AppController(repository);
      addTearDown(app.dispose);
      await app.setLocale(Locale(language));
      final strings = lookupAppLocalizations(app.locale);
      for (final width in _sizes) {
        tester.view.physicalSize = _screen(width);
        for (final scale in _scales) {
          await tester.pumpWidget(
            _host(
              ApiNegotiationPage(app: app, threadId: 'thread-1'),
              language,
              scale,
            ),
          );
          await tester.pumpAndSettle();
          await _tap(tester, find.byKey(const Key('negotiation-approve')));
          final dialog = find.byType(AlertDialog);
          expect(dialog, findsOneWidget);
          _paragraph(
            tester,
            find
                .descendant(
                  of: dialog,
                  matching: find.text(strings.negotiationApprove),
                )
                .first,
          );
          _buttons(tester, within: dialog);
          final before = repository.confirmations;
          await _tap(
            tester,
            find.byKey(const Key('negotiation-confirm-dialog')),
          );
          expect(repository.confirmations, before + 1);
          await _disposePage(tester);
        }
      }
    });

    testWidgets(
      'counter graphemes, semantics and retained input / $language / $fontLabel',
      (tester) async {
        _viewport(tester);
        tester.view.physicalSize = const Size(320, 640);
        final controller = TextEditingController();
        addTearDown(controller.dispose);
        var enabled = true;
        late StateSetter rebuild;
        await tester.pumpWidget(
          _host(
            _surface(
              StatefulBuilder(
                builder: (context, setState) {
                  rebuild = setState;
                  return ApiLengthCounter(
                    controller: controller,
                    maxLength: 3,
                    enabled: enabled,
                    builder: (overLimit) => TextFormField(
                      key: const Key('audit-counted-field'),
                      controller: controller,
                      maxLength: 3,
                      buildCounter: ApiLengthCounter.inputCounter,
                      enabled: enabled,
                      decoration: InputDecoration(
                        errorText: overLimit ? '' : null,
                      ),
                    ),
                  );
                },
              ),
            ),
            language,
            2,
          ),
        );
        await tester.pumpAndSettle();
        final field = find.byKey(const Key('audit-counted-field'));
        final editable = find.descendant(
          of: field,
          matching: find.byType(EditableText),
        );
        final originalState = tester.state<EditableTextState>(editable);
        await tester.enterText(field, 'A😀e\u0301');
        await tester.pumpAndSettle();
        expect(controller.text.characters.length, 3);
        expect(find.text('3/3'), findsOneWidget);
        expect(tester.state<EditableTextState>(editable), same(originalState));
        await tester.enterText(field, 'A😀e\u0301Z');
        await tester.pumpAndSettle();
        expect(controller.text, 'A😀e\u0301');
        rebuild(() => enabled = false);
        controller.text = 'A';
        await tester.pumpAndSettle();
        final disabledContext = tester.element(field);
        expect(
          tester.widget<Text>(find.text('1/3')).style!.color,
          Theme.of(
            disabledContext,
          ).colorScheme.onSurface.withValues(alpha: .38),
        );
        controller.text = 'ABCDE';
        await tester.pumpAndSettle();
        expect(find.text('5/3'), findsOneWidget);
        final count = tester.widget<Text>(find.text('5/3'));
        final context = tester.element(field);
        expect(count.style!.color, Theme.of(context).colorScheme.error);
        expect(
          count.style!.fontSize,
          Theme.of(context).textTheme.bodySmall!.fontSize,
        );
        expect(
          count.semanticsLabel,
          MaterialLocalizations.of(context).remainingTextFieldCharacterCount(0),
        );
        expect(tester.widget<TextFormField>(field).enabled, isFalse);
        expect(
          tester
              .widget<TextField>(
                find.descendant(of: field, matching: find.byType(TextField)),
              )
              .decoration!
              .errorText,
          '',
        );
        expect(tester.state<EditableTextState>(editable), same(originalState));
        expect(tester.takeException(), isNull);
        await _disposePage(tester);
      },
    );
  }
}
