import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:opc_app/data/models.dart';

import 'api_repository_test.dart' show Server, engagementRow, requestRow;

Map<String, dynamic> customerRecord({String mode = 'schedule_files'}) => {
  ...requestRow(version: 17),
  'current_request_version': 3,
  'customer_edit_mode': mode,
  'original': {
    'original_description': '客户的原始开发需求正文，不应被技术整理目标替代。',
    'timing_text': '2026-12-31',
    'budget_text': '客户预算意向 JPY 50,000',
    'platform_code': 'web',
    'development_type_code': 'crm',
    'completion_date': '2026-12-31',
  },
  'customer_schedule': {
    'completion_date': '2027-01-31',
    'prototype_date': '2027-01-03',
    'first_test_date': '2027-01-10',
    'integration_date': '2027-01-20',
    'launch_test_date': '2027-01-31',
    'schedule_version': 4,
    'source_request_version': 3,
  },
  'private_files': [
    {
      'file_id': 'current-file',
      'original_name': '当前客户补充.xlsx',
      'size_bytes': 120,
      'media_type':
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'scan_status': 'pending',
      'upload_status': 'ready',
    },
  ],
};

RequestDraft changedDraft() => RequestDraft(
  description: '客户在等待承接时更新的完整正文。',
  timing: '2027-02-28',
  budget: 'JPY 80,000',
  platformCode: 'android',
  developmentTypeCode: 'hr',
  completionDate: DateTime(2027, 2, 28),
  prototypeDate: DateTime(2027, 2, 5),
  firstTestDate: DateTime(2027, 2, 10),
  integrationDate: DateTime(2027, 2, 18),
  launchTestDate: DateTime(2027, 2, 28),
  files: const [RemoteFile(id: 'new-upload', name: '新资料.txt', sizeBytes: 5)],
);

void main() {
  test(
    'authorized provider reads only sanitized engagement schedule for timeline',
    () async {
      final server = Server()
        ..provider = true
        ..engagement = {
          ...engagementRow(),
          'customer_schedule': {
            'completion_date': '2027-02-28',
            'prototype_date': '2027-02-02',
            'first_test_date': '2027-02-10',
            'integration_date': '2027-02-18',
            'launch_test_date': '2027-02-28',
            'schedule_version': 6,
            'source_request_version': 3,
          },
        };
      final repo = server.repo();
      addTearDown(repo.close);
      await repo.login('provider@example.jp', 'private-password');
      final item = repo.detail('request-1');
      expect(item.customerSchedule.completionDate, DateTime(2027, 2, 28));
      expect(item.customerSchedule.prototypeDate, DateTime(2027, 2, 2));
      expect(item.customerSchedule.version, 6);
      expect(item.originalDescription, isNull);
      expect(item.originalBudget, isNull);
      expect(item.files, isEmpty);
      expect(item.customerEditMode, 'none');
      expect(item.canEditRequestBy(repo.session), isFalse);
      expect(
        server.requests.where(
          (r) => r.url.path.startsWith('/api/v1/mobile/requests'),
        ),
        isEmpty,
      );
    },
  );

  test(
    'effective schedule and original intake survive engagement and message merges',
    () async {
      final server = Server()
        ..row = customerRecord()
        ..engagement = engagementRow();
      final repo = server.repo();
      addTearDown(repo.close);
      await repo.login('customer@example.jp', 'private-password');
      final item = repo.detail('request-1').copyWith(messages: []);
      expect(
        item.rowVersion,
        12,
      ); // The engagement version is intentionally different.
      expect(item.customerEditMode, 'schedule_files');
      expect(item.customerSchedule.completionDate, DateTime(2027, 1, 31));
      expect(item.customerSchedule.version, 4);
      expect(item.customerSchedule.sourceRequestVersion, 3);
      expect(item.requestDraft.description, '客户的原始开发需求正文，不应被技术整理目标替代。');
      expect(item.requestDraft.timing, '2027-01-31');
      expect(item.requestDraft.budget, '客户预算意向 JPY 50,000');
      expect(item.requestDraft.files.single.id, 'current-file');
      expect(item.requestDraft.launchTestDate, DateTime(2027, 1, 31));
      expect(item.canEditRequestBy(repo.session), isTrue);
      expect(item.requestDraft.schedule.hasMilestones, isTrue);
    },
  );

  test(
    'ongoing edits send only dates and file IDs with the request version and targeted refresh',
    () async {
      final server = Server()
        ..row = customerRecord()
        ..engagement = engagementRow();
      final repo = server.repo();
      addTearDown(repo.close);
      await repo.login('customer@example.jp', 'private-password');
      server.requests.clear();
      Map<String, dynamic>? body;
      server.override = (request) {
        if (request.method == 'POST' &&
            request.url.path.endsWith('/request-1/schedule')) {
          body = jsonDecode(request.body) as Map<String, dynamic>;
          server.row['row_version'] = 18;
          server.row['customer_schedule'] = {
            ...body!,
            'schedule_version': 5,
            'source_request_version': 3,
          };
          server.row['private_files'] = <Object>[];
          return server.json(server.row);
        }
        return null;
      };
      await repo.updateRequest('request-1', changedDraft());
      expect(body!.keys.toSet(), {
        'expected_version',
        'completion_date',
        'prototype_date',
        'first_test_date',
        'integration_date',
        'launch_test_date',
        'file_ids',
      });
      expect(
        body!['expected_version'],
        17,
      ); // Never send engagement row_version=12.
      expect(body!['completion_date'], '2027-02-28');
      expect(body!['launch_test_date'], '2027-02-28');
      expect(body!['file_ids'], ['new-upload']);
      expect(repo.detail('request-1').customerSchedule.version, 5);
      expect(
        repo.detail('request-1').customerSchedule.completionDate,
        DateTime(2027, 2, 28),
      );
      expect(repo.detail('request-1').files, isEmpty);
      expect(
        server.requests.where((r) => r.url.path == '/api/v1/mobile/requests'),
        isEmpty,
      );
      expect(
        server.requests.where(
          (r) =>
              r.url.path.endsWith('/mobile/draft') ||
              r.url.path.endsWith('/mobile/notifications'),
        ),
        isEmpty,
      );
      expect(
        server.requests
            .where((r) => r.url.path.endsWith('/mobile/engagements'))
            .single
            .url
            .queryParameters['request_id'],
        'request-1',
      );
      expect(
        server.requests
            .where((r) => r.url.path.endsWith('/mobile/threads'))
            .single
            .url
            .queryParameters['request_id'],
        'request-1',
      );
    },
  );

  test(
    'waiting full edit includes original content, classification and complete schedule',
    () async {
      final server = Server()..row = customerRecord(mode: 'full');
      final repo = server.repo();
      addTearDown(repo.close);
      await repo.login('customer@example.jp', 'private-password');
      Map<String, dynamic>? body;
      server.override = (request) {
        if (request.method == 'POST' &&
            request.url.path.endsWith('/request-1/revisions')) {
          body = jsonDecode(request.body) as Map<String, dynamic>;
          return server.json(server.row, 201);
        }
        return null;
      };
      final value = changedDraft();
      await repo.updateRequest('request-1', value);
      expect(body!['original_description'], value.description);
      expect(body!['budget_text'], value.budget);
      expect(body!['timing_text'], value.timing);
      expect(body!['platform_code'], 'android');
      expect(body!['development_type_code'], 'hr');
      expect(body!['expected_version'], 17);
      expect(body!['prototype_date'], '2027-02-05');
    },
  );

  test(
    'stale updates preserve the input draft and do not replace snapshots or refresh everything',
    () async {
      final server = Server()..row = customerRecord();
      final repo = server.repo();
      addTearDown(repo.close);
      await repo.login('customer@example.jp', 'private-password');
      server.requests.clear();
      server.override = (request) => request.method == 'POST'
          ? server.failure('VERSION_CONFLICT', 409)
          : null;
      final value = changedDraft();
      await expectLater(
        repo.updateRequest('request-1', value),
        throwsA(
          isA<RepositoryException>().having(
            (e) => e.code,
            'code',
            'version_conflict',
          ),
        ),
      );
      expect(value.description, '客户在等待承接时更新的完整正文。');
      expect(value.prototypeDate, DateTime(2027, 2, 5));
      expect(repo.detail('request-1').customerSchedule.version, 4);
      expect(server.requests.length, 1);
    },
  );

  test(
    'none edit mode and provider sessions cannot issue customer edit commands',
    () async {
      final server = Server()..row = customerRecord(mode: 'none');
      final repo = server.repo();
      addTearDown(repo.close);
      await repo.login('customer@example.jp', 'private-password');
      server.requests.clear();
      await expectLater(
        repo.updateRequest('request-1', changedDraft()),
        throwsA(
          isA<RepositoryException>().having((e) => e.code, 'code', 'forbidden'),
        ),
      );
      expect(server.requests, isEmpty);
      server.provider = true;
      await repo.login('provider@example.jp', 'private-password');
      server.requests.clear();
      await expectLater(
        repo.updateRequest('request-1', changedDraft()),
        throwsA(isA<RepositoryException>()),
      );
      expect(server.requests, isEmpty);
    },
  );

  test(
    'milestone dates persist through server draft reload and normal submission',
    () async {
      final server = Server();
      final repo = server.repo();
      addTearDown(repo.close);
      await repo.login('customer@example.jp', 'private-password');
      final value = changedDraft();
      await repo.saveDraft(value);
      expect(server.savedDraft!['integration_date'], '2027-02-18');
      expect(repo.draft!.prototypeDate, value.prototypeDate);
      await repo.refresh();
      expect(repo.draft!.launchTestDate, value.launchTestDate);
      Map<String, dynamic>? body;
      server.override = (request) {
        if (request.method == 'POST' &&
            request.url.path.endsWith('/mobile/requests')) {
          body = jsonDecode(request.body) as Map<String, dynamic>;
          return server.json(server.row, 201);
        }
        return null;
      };
      await repo.submitRequest(value);
      expect(body!['completion_date'], '2027-02-28');
      expect(body!['first_test_date'], '2027-02-10');
    },
  );

  test(
    'milestone after completion is rejected without a network mutation',
    () async {
      final server = Server()..row = customerRecord();
      final repo = server.repo();
      addTearDown(repo.close);
      await repo.login('customer@example.jp', 'private-password');
      server.requests.clear();
      final value = RequestDraft(
        timing: '2027-01-01',
        launchTestDate: DateTime(2027, 1, 2),
      );
      await expectLater(
        repo.updateRequest('request-1', value),
        throwsA(
          isA<RepositoryException>().having(
            (e) => e.code,
            'code',
            'invalid_schedule',
          ),
        ),
      );
      expect(server.requests, isEmpty);
    },
  );

  for (final mode in ['full', 'schedule_files']) {
    test(
      'reversed dates across an empty milestone reject $mode edits',
      () async {
        final server = Server()..row = customerRecord(mode: mode);
        final repo = server.repo();
        addTearDown(repo.close);
        await repo.login('customer@example.jp', 'private-password');
        server.requests.clear();
        final value = RequestDraft(
          timing: '2027-02-28',
          prototypeDate: DateTime(2027, 2, 19),
          integrationDate: DateTime(2027, 2, 18),
        );
        await expectLater(
          repo.updateRequest('request-1', value),
          throwsA(
            isA<RepositoryException>().having(
              (e) => e.code,
              'code',
              'invalid_schedule',
            ),
          ),
        );
        expect(server.requests, isEmpty);
        expect(repo.detail('request-1').customerSchedule.version, 4);
        expect(value.prototypeDate, DateTime(2027, 2, 19));
      },
    );
  }

  test(
    'draft saves and new requests share milestone order validation',
    () async {
      final server = Server();
      final repo = server.repo();
      addTearDown(repo.close);
      await repo.login('customer@example.jp', 'private-password');
      server.requests.clear();
      final value = RequestDraft(
        timing: '2027-02-28',
        firstTestDate: DateTime(2027, 2, 19),
        integrationDate: DateTime(2027, 2, 18),
      );
      final error = throwsA(
        isA<RepositoryException>().having(
          (e) => e.code,
          'code',
          'invalid_schedule',
        ),
      );
      await expectLater(repo.saveDraft(value), error);
      await expectLater(repo.submitRequest(value), error);
      expect(server.requests, isEmpty);
      expect(repo.draft, isNull);
    },
  );

  test(
    'same-day milestones serialize as dates and allow ongoing edits',
    () async {
      final server = Server()..row = customerRecord();
      final repo = server.repo();
      addTearDown(repo.close);
      await repo.login('customer@example.jp', 'private-password');
      Map<String, dynamic>? body;
      server.override = (request) {
        if (request.method == 'POST' &&
            request.url.path.endsWith('/request-1/schedule')) {
          body = jsonDecode(request.body) as Map<String, dynamic>;
          return server.json(server.row);
        }
        return null;
      };
      await repo.updateRequest(
        'request-1',
        RequestDraft(
          timing: '2027-02-28',
          prototypeDate: DateTime.utc(2027, 2, 28, 23, 59),
          firstTestDate: DateTime(2027, 2, 28),
          integrationDate: DateTime.utc(2027, 2, 28, 12),
          launchTestDate: DateTime(2027, 2, 28, 1),
        ),
      );
      for (final key in [
        'completion_date',
        'prototype_date',
        'first_test_date',
        'integration_date',
        'launch_test_date',
      ]) {
        expect(body![key], '2027-02-28');
      }
    },
  );

  test('ordered optional milestones retain explicit empty slots', () async {
    final server = Server();
    final repo = server.repo();
    addTearDown(repo.close);
    await repo.login('customer@example.jp', 'private-password');
    await repo.saveDraft(
      RequestDraft(
        timing: '2027-02-28',
        prototypeDate: DateTime(2027, 2, 5),
        integrationDate: DateTime(2027, 2, 18),
      ),
    );
    expect(server.savedDraft!['prototype_date'], '2027-02-05');
    expect(server.savedDraft!['first_test_date'], isNull);
    expect(server.savedDraft!['integration_date'], '2027-02-18');
    expect(server.savedDraft!['launch_test_date'], isNull);
    expect(server.savedDraft!['completion_date'], '2027-02-28');
  });
}
