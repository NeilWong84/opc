import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opc_app/core/app_controller.dart';
import 'package:opc_app/core/document_renderer.dart';
import 'package:opc_app/core/theme.dart';
import 'package:opc_app/core/widgets.dart';
import 'package:opc_app/data/models.dart';
import 'package:opc_app/data/repository.dart';
import 'package:opc_app/features/api_file_card.dart';
import 'package:opc_app/features/api_negotiation_page.dart';
import 'package:opc_app/features/api_workspace.dart';
import 'package:opc_app/features/auth_page.dart';
import 'package:opc_app/l10n/app_localizations.dart';

import 'api_ui_test.dart' show LiveUiRepository;
import 'layout_audit_support.dart';

// All page cases: 320x844 at 2x (zh/light, ja/dark), and 844x390 at 2x
// (zh/dark, ja/light). Representative forms/profile/messages additionally use
// 360x844 and 411x844 at 1x/1.4x, with both languages and brightnesses.
// Real API widgets use only this in-memory repository. Native PDF rendering is
// injected; media types are exercised as file cards, without platform decoders.
const _longEmail =
    'customer.with.a.long.account.identifier.for.layout@department.example.jp';
const _longName = '日本国内の開発担当者・客户需求与系统集成项目负责人';
const _longTitle = '客户预约与车辆管理系统改造・日本国内店舗の予約受付と顧客管理を連携する開発案件';
const _longBody =
    '客户希望保留既有数据和操作记录，支持按日期与负责人检索、确认及修改预约。'
    '日本国内の店舗スタッフが迷わず利用できるよう、入力内容の確認と資料の共有を行います。'
    '验收时需要核对权限、附件、异常输入及移动端显示，所有内容按双方确认的范围处理。';
const _longFileStem = '客户需求资料与确认记录_日本国内店舗予約システム_設計と結合テスト結果_20261027_最終確認版';

final _dates = RequestSchedule(
  prototypeDate: DateTime(2027, 2, 1),
  firstTestDate: DateTime(2027, 2, 8),
  integrationDate: DateTime(2027, 2, 16),
  launchTestDate: DateTime(2027, 2, 24),
  completionDate: DateTime(2027, 2, 28),
  version: 3,
  sourceRequestVersion: 2,
);

final _files = [
  for (final value in const [
    ('pdf', 'application/pdf', 'clean'),
    (
      'docx',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'pending',
    ),
    (
      'xlsx',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'clean',
    ),
    (
      'pptx',
      'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      'blocked',
    ),
    ('png', 'image/png', 'clean'),
    ('mp4', 'video/mp4', 'pending'),
    ('mp3', 'audio/mpeg', 'clean'),
    ('txt', 'text/plain', 'clean'),
    ('zip', 'application/zip', 'blocked'),
  ])
    RemoteFile(
      id: 'layout-${value.$1}',
      name: '$_longFileStem.${value.$1}',
      sizeBytes: 2345678,
      mediaType: value.$2,
      scanStatus: value.$3,
    ),
];

final _scope = <String, dynamic>{
  'title': _longTitle,
  'goal': _longBody,
  'included_scope': _longBody,
  'excluded_scope': '既存契約外の決済処理・支付与外部系统的大规模数据清洗不在本期范围。',
  'deliverables': ['源码与构建说明・ソースコードと構築手順', _longBody],
  'acceptance_criteria': ['确认检索、权限和资料下载・検索と権限及び資料の取得を確認する', _longBody],
  'revision_terms': '双方确认范围内的修正与复测・合意した範囲内の修正と再確認を行います。',
};

final _messages = [
  ChatMessage(
    author: _longName,
    authorId: 'provider-1',
    text: _longBody,
    sentAt: DateTime.utc(2026, 10, 27, 7, 30),
  ),
  ChatMessage(
    author: _longEmail,
    authorId: 'customer-1',
    text: '请确认附件版本和计划时间。資料の版と予定日についてご確認をお願いします。',
    sentAt: DateTime.utc(2026, 10, 27, 7, 35),
  ),
];

WorkItem _project({
  String mode = 'schedule_files',
  String state = 'executing',
  bool pending = false,
  bool clarification = false,
  bool hall = false,
}) => WorkItem(
  id: hall ? 'hall-1' : 'request-1',
  publicCode: hall ? 'REQ-00010987' : 'REQ-00010986',
  title: _longTitle,
  description: _longBody,
  originalDescription: _longBody,
  originalTiming: '2027-02-28',
  originalBudget: '预算意向：JPY 9,999,999，具体范围与交期需要进一步确认。',
  category: 'development',
  platformCode: 'web',
  developmentTypeCode: 'information',
  duration: '2027-02-28',
  status: hall
      ? WorkStatus.published
      : state == 'awaiting_acceptance'
      ? WorkStatus.awaitingAcceptance
      : WorkStatus.developing,
  ownerId: 'customer-1',
  providerId: hall ? null : 'provider-1',
  engagementId: hall ? null : 'engagement-1',
  createdAt: DateTime.utc(2026, 10, 27),
  complianceApproved: true,
  technicalApproved: true,
  publishedVersion: 1,
  customerEditMode: mode,
  customerSchedule: _dates,
  intakeState: state,
  pendingConfirmation: pending,
  agreementVersion: 3,
  agreementTerms: _longBody,
  quotedAmount: 99999999999999,
  dueAt: DateTime.utc(2027, 2, 28, 9),
  question: clarification ? _longBody : null,
  latestNote: _longBody,
  files: _files.take(3).toList(),
  references: [
    TaskReference(
      id: 'layout-reference',
      fileName: '$_longFileStem.pdf',
      kind: ReferenceKind.pdf,
      sizeBytes: 2345678,
      assetPath: '',
      publishedVersion: 1,
      remote: true,
    ),
  ],
  deliveries: hall
      ? const []
      : [
          Delivery(
            id: 'delivery-1',
            version: 2,
            sourceName: '$_longFileStem.zip',
            sourceRef: List.filled(40, 'a').join(),
            repositoryUrl: 'https://example.jp/customer-request-system/source',
            sourceArchiveRef:
                'https://example.jp/customer-request-system/archive',
            guideName: _longBody,
            testName: _longBody,
            note: _longBody,
            published: true,
            files: [_files.first],
          ),
        ],
  messages: _messages,
  scope: _scope,
);

class _LayoutRepository extends LiveUiRepository {
  _LayoutRepository(UserRole role) {
    user = UserSession(
      id: role == UserRole.customer ? 'customer-1' : 'provider-1',
      name: _longName,
      email: _longEmail,
      role: role,
      authorized: role == UserRole.provider,
    );
    item = _project();
    saved = item.requestDraft;
  }

  String proposalState = 'pending';
  String previewState = 'text';
  bool fileDenied = false;

  @override
  WorkItem detail(String id) => id == 'hall-1' ? _project(hall: true) : item;

  @override
  Future<WorkItem> refreshItem(String id) async => detail(id);

  @override
  List<WorkItem> hall({String query = '', String category = 'すべて'}) => [
    _project(hall: true),
  ];

  @override
  Future<RequestClassifications> requestClassifications() async =>
      const RequestClassifications(
        platforms: [
          RequestClassification(
            code: 'web',
            nameZh: 'Web开发・客户与内部承接者使用的信息系统',
            nameJa: 'Web開発・顧客と担当者が利用する情報システム',
          ),
        ],
        developmentTypes: [
          RequestClassification(
            code: 'information',
            nameZh: '通用信息化系统・业务流程与资料管理',
            nameJa: '汎用情報システム・業務フローと資料管理',
          ),
        ],
      );

  @override
  List<NegotiationThread> negotiations(String id) => const [
    NegotiationThread('negotiation-1', _longName),
  ];

  @override
  Future<Negotiation> negotiation(String threadId) async => Negotiation({
    'thread_id': threadId,
    'request_id': 'request-1',
    'provider_id': 'provider-1',
    'provider_name': _longName,
    'customer_id': 'customer-1',
    'available': true,
    'publication_id': 'publication-2',
    'scope': _scope,
    'proposal': proposalState == 'none'
        ? null
        : {
            'id': 'proposal-1',
            'publication_id': proposalState == 'outdated'
                ? 'publication-1'
                : 'publication-2',
            'terms': _longBody,
            'quoted_amount': 99999999999999,
            'due_at': '2027-02-28T09:00:00Z',
            'confirmed_at': proposalState == 'confirmed'
                ? '2026-10-27T07:30:00Z'
                : null,
            'row_version': 1,
          },
  }, _messages);

  @override
  List<AppNotification> notifications() => [
    for (final key in [
      'clarification.requested',
      'agreement.updated',
      'delivery.published',
      'request.revised',
    ])
      AppNotification(
        id: 'notice-$key',
        templateKey: key,
        createdAt: DateTime.utc(2026, 10, 27, 7, 30),
        parameters: const {'reason': _longBody},
      ),
  ];

  @override
  Future<RemoteFile> fileMetadata(String id) async {
    if (fileDenied) {
      throw const RepositoryException('forbidden', 'No access');
    }
    final extension = switch (previewState) {
      'pdf' => 'pdf',
      'preparing' || 'failed' => 'docx',
      'unsupported' => 'zip',
      _ => 'txt',
    };
    return RemoteFile(
      id: id,
      name: '$_longFileStem.$extension',
      sizeBytes: 2345678,
      mediaType: extension == 'pdf' ? 'application/pdf' : 'text/plain',
      scanStatus: previewState == 'pending' ? 'pending' : 'clean',
    );
  }

  @override
  Future<RemotePreview> previewFile(String id) async => RemotePreview(
    state: switch (previewState) {
      'preparing' => ReferencePreviewState.preparing,
      'failed' => ReferencePreviewState.failed,
      'unsupported' => ReferencePreviewState.unsupported,
      _ => ReferencePreviewState.ready,
    },
    mediaType: previewState == 'pdf' ? 'application/pdf' : 'text/plain',
    bytes: previewState == 'pdf' ? Uint8List.fromList([37, 80, 68, 70]) : null,
    text: previewState == 'text' ? _longBody : '',
    truncated: previewState == 'text',
  );
}

class _MemoryDocumentRenderer extends DocumentRenderer {
  @override
  Future<void> open(Uint8List bytes) async {
    pages = 2;
  }

  @override
  Future<Uint8List> render(int page) async => base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAEElEQVR4AQEFAPr/AAAAAAAABQABZHiVOAAAAABJRU5ErkJggg==',
  );

  @override
  Future<void> close() async {
    pages = 0;
  }
}

class _Matrix {
  const _Matrix(this.size, this.scale, this.language, this.brightness);
  final Size size;
  final double scale;
  final String language;
  final Brightness brightness;
  String get name =>
      '${size.width.toInt()}x${size.height.toInt()} scale$scale $language ${brightness.name}';
}

const _coreMatrix = [
  _Matrix(Size(320, 844), 2, 'zh', Brightness.light),
  _Matrix(Size(320, 844), 2, 'ja', Brightness.dark),
  _Matrix(Size(844, 390), 2, 'zh', Brightness.dark),
  _Matrix(Size(844, 390), 2, 'ja', Brightness.light),
];
const _representativeMatrix = [
  _Matrix(Size(360, 844), 1, 'zh', Brightness.dark),
  _Matrix(Size(360, 844), 1.4, 'ja', Brightness.light),
  _Matrix(Size(411, 844), 1, 'ja', Brightness.dark),
  _Matrix(Size(411, 844), 1.4, 'zh', Brightness.light),
];

// Explicit full audit: every current page/state, both languages and themes,
// three phone widths and four system text scales, plus a short landscape view.
// Keep the normal regression suite fast; use OPC_LAYOUT_FULL=1 for this pass.
final _fullMatrix = [
  for (final width in [320.0, 360.0, 411.0])
    for (final scale in [1.0, 1.3, 1.5, 2.0])
      for (final language in ['zh', 'ja'])
        for (final brightness in Brightness.values)
          _Matrix(Size(width, 844), scale, language, brightness),
  for (final language in ['zh', 'ja'])
    for (final brightness in Brightness.values)
      _Matrix(const Size(844, 390), 2, language, brightness),
];

bool _captureMatrix(_Matrix matrix) =>
    Platform.environment['OPC_LAYOUT_CAPTURE'] == '1' &&
    ((matrix.size.width == 360 && matrix.scale == 1) ||
        (matrix.size.width == 320 && matrix.scale == 2)) &&
    ((matrix.language == 'zh' && matrix.brightness == Brightness.light) ||
        (matrix.language == 'ja' && matrix.brightness == Brightness.dark));

Future<void> _capture(
  WidgetTester tester,
  GlobalKey boundaryKey,
  _PageCase page,
  _Matrix matrix,
  String position,
) async {
  if (!_captureMatrix(matrix)) return;
  if (position == 'top') {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final scroll = find
        .descendant(
          of: find.byType(SingleChildScrollView).first,
          matching: find.byType(Scrollable),
        )
        .first;
    tester.state<ScrollableState>(scroll).position.jumpTo(0);
    await tester.pumpAndSettle();
  }
  await tester.runAsync(() async {
    final boundary =
        boundaryKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    final snapshot = await boundary.toImage();
    final bytes = await snapshot.toByteData(format: ui.ImageByteFormat.png);
    final directory = Directory(
      '${Platform.environment['OPC_LAYOUT_OUTPUT'] ?? 'test_artifacts/layout-audit'}/screens',
    )..createSync(recursive: true);
    final name = '${page.name}-${matrix.name}-$position'.replaceAll(
      RegExp(r'[^a-zA-Z0-9._-]'),
      '_',
    );
    File(
      '${directory.path}/$name.png',
    ).writeAsBytesSync(bytes!.buffer.asUint8List());
    snapshot.dispose();
  });
}

typedef _Exercise =
    Future<void> Function(
      WidgetTester tester,
      AppController app,
      _LayoutRepository repository,
      AppLocalizations strings,
    );

class _PageCase {
  const _PageCase(
    this.name,
    this.build, {
    this.role = UserRole.customer,
    this.setup,
    this.exercise,
    this.reachKeys = const [],
    this.reachLabel,
    this.representative = false,
  });
  final String name;
  final Widget Function(AppController, _LayoutRepository) build;
  final UserRole role;
  final void Function(_LayoutRepository)? setup;
  final _Exercise? exercise;
  final List<String> reachKeys;
  final String Function(AppLocalizations)? reachLabel;
  final bool representative;
}

Future<void> _reach(WidgetTester tester, Finder target) async {
  expect(target, findsOneWidget);
  FocusManager.instance.primaryFocus?.unfocus();
  await Scrollable.ensureVisible(
    tester.element(target),
    alignment: 0.5,
    duration: Duration.zero,
  );
  await tester.pumpAndSettle();
  expect(
    target.hitTestable(),
    findsOneWidget,
    reason: 'Action must be reachable',
  );
  expect(tester.takeException(), isNull);
}

Future<void> _bottom(WidgetTester tester) async {
  // Finish any pending caret-reveal scroll before checking the page's bottom.
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  final body = find.byType(SingleChildScrollView).first;
  expect(body, findsOneWidget);
  final scroll = find
      .descendant(of: body, matching: find.byType(Scrollable))
      .first;
  final state = tester.state<ScrollableState>(scroll);
  expect(state.position.hasContentDimensions, isTrue);
  state.position.jumpTo(state.position.maxScrollExtent);
  await tester.pumpAndSettle();
  expect(state.position.pixels, closeTo(state.position.maxScrollExtent, 0.1));
  expect(tester.takeException(), isNull);
}

void _checkActionLabels(WidgetTester tester) {
  for (final button
      in find
          .byWidgetPredicate((widget) => widget is ButtonStyleButton)
          .evaluate()) {
    _checkButtonTexts(tester, find.byElementPredicate((e) => e == button));
  }
}

void _checkButtonTexts(WidgetTester tester, Finder button) {
  final buttonRect = tester.getRect(button);
  for (final element
      in find.descendant(of: button, matching: find.byType(Text)).evaluate()) {
    final text = find.byElementPredicate((e) => e == element);
    final paragraph = tester.renderObject<RenderParagraph>(text);
    final painter =
        TextPainter(
          text: paragraph.text,
          textDirection: paragraph.textDirection,
          textScaler: paragraph.textScaler,
          locale: paragraph.locale,
          strutStyle: paragraph.strutStyle,
          textHeightBehavior: paragraph.textHeightBehavior,
          textWidthBasis: paragraph.textWidthBasis,
          maxLines: paragraph.maxLines,
          ellipsis: paragraph.overflow == TextOverflow.ellipsis
              ? '\u2026'
              : null,
        )..layout(
          minWidth: paragraph.constraints.minWidth,
          maxWidth: paragraph.constraints.maxWidth,
        );
    final label = paragraph.text.toPlainText();
    expect(
      painter.didExceedMaxLines,
      isFalse,
      reason: 'Truncated action: $label',
    );
    expect(
      painter.height,
      lessThanOrEqualTo(paragraph.size.height + 0.1),
      reason: 'Action text height: $label, width ${paragraph.size.width}',
    );
    final rect = tester.getRect(text);
    expect(rect.top, greaterThanOrEqualTo(buttonRect.top - 0.1), reason: label);
    expect(
      rect.bottom,
      lessThanOrEqualTo(buttonRect.bottom + 0.1),
      reason: label,
    );
    expect(
      rect.left,
      greaterThanOrEqualTo(buttonRect.left - 0.1),
      reason: label,
    );
    expect(
      rect.right,
      lessThanOrEqualTo(buttonRect.right + 0.1),
      reason: label,
    );
    painter.dispose();
  }
}

final _pages = <_PageCase>[
  for (final role in UserRole.values)
    for (var tab = 0; tab < (role == UserRole.customer ? 4 : 5); tab++)
      _PageCase(
        '${role.name} workspace tab$tab',
        (app, repository) => ApiWorkspace(app: app),
        role: role,
        representative: tab == (role == UserRole.customer ? 3 : 4),
        exercise: (tester, app, repository, strings) async {
          if (tab != 0) {
            await tester.tap(find.byKey(Key('tab-$tab')));
            await tester.pumpAndSettle();
          }
          expect(find.byType(NavigationBar), findsOneWidget);
          if (tab == (role == UserRole.customer ? 3 : 4)) {
            expect(find.text(_longEmail), findsWidgets);
          }
        },
        reachKeys: tab == (role == UserRole.customer ? 3 : 4)
            ? ['api-logout']
            : tab == 0
            ? [
                role == UserRole.customer
                    ? 'home-new-request'
                    : 'provider-open-hall',
              ]
            : [
                'api-item-${role == UserRole.provider && tab == 1 ? 'hall-1' : 'request-1'}',
              ],
      ),
  _PageCase(
    'customer workspace submit tab',
    (app, repository) => ApiWorkspace(app: app),
    exercise: (tester, app, repository, strings) async {
      await tester.tap(find.byKey(const Key('api-new-request')));
      await tester.pumpAndSettle();
      expect(find.byType(ApiRequestPage), findsOneWidget);
    },
    reachKeys: ['api-submit-request', 'api-file-pick'],
  ),
  _PageCase(
    'login with long email',
    (app, repository) => AuthPage(app: app),
    setup: (repository) => repository.user = null,
    exercise: (tester, app, repository, strings) async {
      await tester.enterText(find.byKey(const Key('login-email')), _longEmail);
    },
    reachKeys: ['auth-submit'],
    reachLabel: (strings) => strings.authLegalTitle,
  ),
  _PageCase(
    'registration validation',
    (app, repository) => AuthPage(app: app),
    setup: (repository) => repository.user = null,
    exercise: (tester, app, repository, strings) async {
      await _reach(tester, find.text(strings.authRegister));
      await tester.tap(find.text(strings.authRegister));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('login-email')), _longEmail);
      await _reach(tester, find.byKey(const Key('auth-submit')));
      await tester.tap(find.byKey(const Key('auth-submit')));
      await tester.pumpAndSettle();
      expect(repository.session, isNull);
    },
    reachKeys: ['auth-submit'],
    reachLabel: (strings) => strings.authLegalTitle,
  ),
  for (final mode in ['create', 'full', 'schedule_files'])
    _PageCase(
      'request $mode',
      (app, repository) => ApiRequestPage(
        app: app,
        item: mode == 'create' ? null : repository.item,
      ),
      setup: (repository) =>
          repository.item = _project(mode: mode == 'create' ? 'full' : mode),
      reachKeys: [
        mode == 'create' ? 'api-submit-request' : 'api-save-request-changes',
        'api-file-pick',
      ],
      representative: mode == 'full',
    ),
  _PageCase(
    'request completion calendar',
    (app, repository) => ApiRequestPage(app: app),
    exercise: (tester, app, repository, strings) async {
      await _reach(tester, find.byKey(const Key('api-pick-completion-date')));
      await tester.tap(find.byKey(const Key('api-pick-completion-date')));
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);
      _checkActionLabels(tester);
      expect(tester.takeException(), isNull);
      Navigator.of(tester.element(find.byType(DatePickerDialog))).pop();
      await tester.pumpAndSettle();
    },
    reachKeys: ['api-save-draft'],
  ),
  _PageCase(
    'customer project and milestone timeline',
    (app, repository) => ApiWorkPage(app: app, id: 'request-1'),
    reachKeys: ['api-edit-request', 'api-message-send'],
  ),
  _PageCase(
    'customer pending agreement',
    (app, repository) => ApiWorkPage(app: app, id: 'request-1'),
    setup: (repository) => repository.item = _project(pending: true),
    reachKeys: ['api-confirm-agreement'],
  ),
  _PageCase(
    'customer awaiting acceptance and revision',
    (app, repository) => ApiWorkPage(app: app, id: 'request-1'),
    setup: (repository) =>
        repository.item = _project(state: 'awaiting_acceptance', mode: 'none'),
    reachKeys: ['api-revision', 'api-accept-delivery'],
  ),
  _PageCase(
    'customer messages and clarification',
    (app, repository) =>
        ApiWorkPage(app: app, id: 'request-1', showMessages: true),
    setup: (repository) => repository.item = _project(clarification: true),
    reachKeys: ['api-message-input', 'api-message-send'],
    representative: true,
  ),
  _PageCase(
    'provider project',
    (app, repository) => ApiWorkPage(app: app, id: 'request-1'),
    role: UserRole.provider,
    reachKeys: ['api-open-delivery', 'api-message-send'],
  ),
  _PageCase(
    'provider published hall detail',
    (app, repository) => ApiWorkPage(app: app, id: 'hall-1'),
    role: UserRole.provider,
    reachKeys: ['api-start-negotiation'],
  ),
  _PageCase(
    'provider delivery form with validation',
    (app, repository) => ApiDeliveryPage(app: app, id: 'request-1'),
    role: UserRole.provider,
    exercise: (tester, app, repository, strings) async {
      await _reach(tester, find.byKey(const Key('api-submit-delivery')));
      await tester.tap(find.byKey(const Key('api-submit-delivery')));
      await tester.pumpAndSettle();
      expect(repository.delivery, isNull);
    },
    reachKeys: ['api-submit-delivery', 'api-file-pick'],
    representative: true,
  ),
  _PageCase(
    'notifications with long reasons',
    (app, repository) => ApiNotificationsPage(app: app),
    reachLabel: (strings) => strings.apiMarkRead,
  ),
  for (final state in ['pending', 'none', 'confirmed', 'outdated'])
    _PageCase(
      'negotiation $state',
      (app, repository) =>
          ApiNegotiationPage(app: app, threadId: 'negotiation-1'),
      role: state == 'pending' ? UserRole.customer : UserRole.provider,
      setup: (repository) => repository.proposalState = state,
      reachKeys: [
        'negotiation-send',
        if (state == 'pending') 'negotiation-approve',
        if (state == 'none') 'negotiation-propose',
        if (state == 'confirmed') 'negotiation-claim',
      ],
      representative: state == 'none',
    ),
  _PageCase(
    'all file card types and safety states',
    (app, repository) => OpcPage(
      title: lookupAppLocalizations(app.locale).apiFiles,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ApiFileList(app: app, files: _files, onRemove: (_) {}),
          for (final file in _files)
            ApiFileCard(
              name: file.name,
              mediaType: file.mediaType,
              sizeBytes: file.sizeBytes,
              status: _longBody,
              warning: !file.isReady,
              onTap: () {},
            ),
          PrimaryButton(
            key: const Key('file-gallery-bottom'),
            label: lookupAppLocalizations(app.locale).fileSaveToPhone,
            onPressed: () {},
          ),
        ],
      ),
    ),
    reachKeys: ['file-gallery-bottom'],
  ),
  for (final state in [
    'text',
    'pdf',
    'preparing',
    'failed',
    'unsupported',
    'pending',
    'denied',
  ])
    _PageCase(
      'file preview $state',
      (app, repository) => ApiFilePage(
        app: app,
        fileId: 'preview-file',
        documentRenderer: _MemoryDocumentRenderer(),
      ),
      setup: (repository) {
        repository.previewState = state;
        repository.fileDenied = state == 'denied';
      },
      reachKeys: ['pending', 'denied'].contains(state)
          ? const []
          : ['api-file-download', if (state == 'pdf') 'pdf-next'],
      reachLabel: ['pending', 'denied'].contains(state)
          ? (strings) => strings.apiRetry
          : null,
    ),
];

void main() {
  setUpAll(loadLayoutAuditFonts);
  final fullAudit = Platform.environment['OPC_LAYOUT_FULL'] == '1';
  final captureOnly = Platform.environment['OPC_LAYOUT_CAPTURE_ONLY'] == '1';
  for (final matrix
      in fullAudit ? _fullMatrix : [..._coreMatrix, ..._representativeMatrix]) {
    if (captureOnly && !_captureMatrix(matrix)) continue;
    for (final page in _pages) {
      if (!fullAudit &&
          _representativeMatrix.contains(matrix) &&
          !page.representative) {
        continue;
      }
      testWidgets('${page.name} / ${matrix.name}', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = matrix.size;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final repository = _LayoutRepository(page.role);
        page.setup?.call(repository);
        final app = AppController(repository);
        addTearDown(app.dispose);
        await app.setLocale(Locale(matrix.language));
        final strings = lookupAppLocalizations(app.locale);
        final boundaryKey = GlobalKey();
        await tester.pumpWidget(
          AnimatedBuilder(
            animation: app,
            builder: (context, _) => RepaintBoundary(
              key: boundaryKey,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                locale: app.locale,
                supportedLocales: AppLocalizations.supportedLocales,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                theme: layoutAuditTheme(opcTheme(matrix.brightness)),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(matrix.scale)),
                  child: child!,
                ),
                home: page.build(app, repository),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '${page.name}: initial');
        await page.exercise?.call(tester, app, repository, strings);
        expect(
          tester.takeException(),
          isNull,
          reason: '${page.name}: interaction',
        );
        await _capture(tester, boundaryKey, page, matrix, 'top');
        await _bottom(tester);
        await _capture(tester, boundaryKey, page, matrix, 'bottom');
        for (final key in page.reachKeys) {
          await _reach(tester, find.byKey(Key(key)));
        }
        if (page.reachLabel != null) {
          await _reach(tester, find.text(page.reachLabel!(strings)).last);
        }
        await _capture(tester, boundaryKey, page, matrix, 'action');
        _checkActionLabels(tester);
        expect(
          tester.takeException(),
          isNull,
          reason: '${page.name}: complete',
        );
        // Dispose route observers/renderers before disposing their controller.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      });
    }
  }
}
