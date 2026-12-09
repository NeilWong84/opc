import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:opc_app/data/api_repository.dart';
import 'package:opc_app/data/models.dart';
import 'package:opc_app/data/repository.dart';

Map<String, dynamic> _task({String kind = 'change_refresh'}) => {
  'request_id': 'request-1',
  'engagement_id': 'engagement-1',
  'public_code': 'REQ-1001',
  'title': '客户原文の長い案件名 & + /',
  'kind': kind,
  'responsible_role': 'provider',
  'responsible_name': '担当者・原名',
  'waiting_since': '2026-11-11T09:30:00+09:00',
  'stage_key': 'integration',
  'submission_id': 'submission-1',
  'change_id': 'change-1',
  'delivery_id': 'delivery-1',
  'version': 7,
  'confirmed_count': 3,
  'confirmed_stage_keys': ['first_test', 'integration', 'launch_test'],
  'action_target': 'change',
  'proposal_id': 'proposal-1',
  'thread_id': 'thread-1',
};

Map<String, dynamic> _taskPage({List<Map<String, dynamic>>? items}) => {
  'items': items ?? [_task()],
  'total': 6,
  'limit': 20,
  'offset': 0,
  'counts': {'admin': 1, 'customer': 2, 'provider': 3},
};

Map<String, dynamic> _event({String type = 'stage_confirmed'}) => {
  'event_id': '$type:event-1',
  'event_type': type,
  'occurred_at': '2026-11-11T11:00:00+09:00',
  'actor_role': 'customer',
  'actor_name': '確認者・原名',
  'version': 7,
  'stage_key': 'integration',
  'summary': 'accepted',
};

Map<String, dynamic> _timelinePage() => {
  'items': [_event()],
  'total': 1,
  'limit': 30,
  'offset': 0,
};

class _Server {
  String role = 'customer';
  String? failureCode;
  int failureStatus = 503;
  Map<String, dynamic> tasks = _taskPage();
  Map<String, dynamic> timeline = _timelinePage();
  final requests = <http.Request>[];
  Future<http.Response> Function(http.Request request)? pendingRead;

  http.Response json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  late final client = MockClient((request) async {
    requests.add(request);
    final path = request.url.path;
    if (path.endsWith('/mobile/auth/login')) {
      return json({'access_token': '$role-token', 'audience': 'mobile'});
    }
    if (path.endsWith('/mobile/auth/me')) {
      return json({
        'id': '$role-1',
        'display_name': '本人',
        'email': '$role@example.test',
        'roles': [role],
        'status': 'active',
        'internally_authorized': role == 'provider',
      });
    }
    if (path.endsWith('/mobile/auth/logout')) return json({'revoked': true});
    if (path.endsWith('/mobile/workbench/tasks') ||
        path.endsWith('/timeline')) {
      if (pendingRead != null) return pendingRead!(request);
      if (failureCode != null) {
        return json({
          'error': {'code': failureCode, 'message': 'service failure'},
        }, failureStatus);
      }
      return json(path.endsWith('/timeline') ? timeline : tasks);
    }
    if (path.endsWith('/mobile/draft')) return json({'draft': null});
    if ([
      '/mobile/requests',
      '/mobile/engagements',
      '/mobile/threads',
      '/mobile/hall',
      '/mobile/notifications',
    ].any(path.endsWith)) {
      return json({'items': [], 'total': 0});
    }
    return json({'unexpected_path': path}, 404);
  });

  ApiOpcRepository repository() =>
      ApiOpcRepository(baseUrl: 'https://api.example.test/', client: client);

  Future<ApiOpcRepository> login() async {
    final repo = repository();
    await repo.login('$role@example.test', 'unused');
    requests.clear();
    return repo;
  }
}

Matcher _error(String code) =>
    isA<RepositoryException>().having((error) => error.code, 'code', code);

void main() {
  for (final role in ['customer', 'provider']) {
    test(
      '$role queue is one authenticated paginated read with full metadata',
      () async {
        final server = _Server()..role = role;
        final repo = await server.login();
        addTearDown(repo.close);
        expect(repo, isA<WorkbenchRepository>());

        final page = await repo.workbenchTasks();
        expect(server.requests, hasLength(1));
        final request = server.requests.single;
        expect(request.method, 'GET');
        expect(request.url.path, '/api/v1/mobile/workbench/tasks');
        expect(request.url.queryParameters, {
          'limit': '20',
          'offset': '0',
          'sort_order': 'asc',
        });
        expect(request.headers['Authorization'], 'Bearer $role-token');
        expect(request.body, isEmpty);
        expect(request.headers.containsKey('Idempotency-Key'), isFalse);
        expect(page.total, 6);
        expect(page.limit, 20);
        expect(page.offset, 0);
        expect(page.hasMore, isTrue);
        expect(page.counts.admin, 1);
        expect(page.counts.customer, 2);
        expect(page.counts.provider, 3);
        final task = page.items.single;
        expect(task.requestId, 'request-1');
        expect(task.engagementId, 'engagement-1');
        expect(task.publicCode, 'REQ-1001');
        expect(task.title, '客户原文の長い案件名 & + /');
        expect(task.kind, 'change_refresh');
        expect(task.responsibleRole, 'provider');
        expect(task.responsibleName, '担当者・原名');
        expect(task.waitingSince, DateTime.utc(2026, 11, 11, 0, 30));
        expect(task.stageKey, 'integration');
        expect(task.submissionId, 'submission-1');
        expect(task.changeId, 'change-1');
        expect(task.deliveryId, 'delivery-1');
        expect(task.version, 7);
        expect(task.confirmedCount, 3);
        expect(task.confirmedStageKeys, [
          'first_test',
          'integration',
          'launch_test',
        ]);
        expect(task.confirmedStageKeys, isNot(contains('prototype')));
        expect(() => task.confirmedStageKeys!.clear(), throwsUnsupportedError);
        expect(task.actionTarget, 'change');
        expect(task.proposalId, 'proposal-1');
        expect(task.threadId, 'thread-1');
        expect(
          repo.myRequests(),
          isEmpty,
          reason: 'Queue rows are not details',
        );
        if (role == 'provider') {
          expect(
            repo.hall(),
            isEmpty,
            reason: 'Queue rows do not publish hall data',
          );
        } else {
          expect(
            repo.hall,
            throwsA(_error('provider_required')),
            reason: 'A queue navigation target grants no provider rights',
          );
        }
      },
    );
  }

  test(
    'all filters and server pagination pass through without client sorting',
    () async {
      final server = _Server();
      server.tasks = {
        ..._taskPage(),
        'items': [
          {..._task(kind: 'waiting_delivery'), 'waiting_since': null},
          _task(kind: 'proposal_confirm'),
        ],
        'total': 51,
        'limit': 2,
        'offset': 40,
      };
      final repo = await server.login();
      addTearDown(repo.close);
      final page = await repo.workbenchTasks(
        limit: 2,
        offset: 40,
        q: '  中文 日本語 & + / ?  ',
        dateFrom: DateTime(2026, 11, 1, 23, 59),
        dateTo: DateTime.utc(2026, 11, 30, 5),
        responsibleRole: 'admin',
        requestId: 'request-1',
        engagementId: 'engagement-1',
        sortOrder: 'desc',
      );
      expect(server.requests.single.url.queryParameters, {
        'limit': '2',
        'offset': '40',
        'q': '中文 日本語 & + / ?',
        'date_from': '2026-11-01',
        'date_to': '2026-11-30',
        'responsible_role': 'admin',
        'request_id': 'request-1',
        'engagement_id': 'engagement-1',
        'sort_order': 'desc',
      });
      expect(page.items.map((task) => task.kind), [
        'waiting_delivery',
        'proposal_confirm',
      ]);
      expect(page.items.first.waitingSince, isNull);
      expect(page.total, 51);
      expect(page.offset, 40);
      expect(page.limit, 2);
      expect(page.hasMore, isTrue);
      // Counts describe all matching responsibility groups, not the chosen tab.
      expect(page.counts.customer, 2);
    },
  );

  test(
    'one-sided date filter remains one-sided and blank keyword is omitted',
    () async {
      final server = _Server();
      final repo = await server.login();
      addTearDown(repo.close);
      await repo.workbenchTasks(q: '   ', dateTo: DateTime(2026, 11, 11));
      expect(server.requests.single.url.queryParameters, {
        'limit': '20',
        'offset': '0',
        'sort_order': 'asc',
        'date_to': '2026-11-11',
      });
    },
  );

  test(
    'timeline is independent, preserves server order and all event codes',
    () async {
      final server = _Server();
      server.timeline = {
        'items': [
          {..._event(type: 'future_event'), 'summary': 'future_decision'},
          {
            ..._event(),
            'actor_role': null,
            'actor_name': null,
            'summary': null,
          },
        ],
        'total': 37,
        'limit': 2,
        'offset': 35,
      };
      final repo = await server.login();
      addTearDown(repo.close);
      final page = await repo.engagementTimeline(
        'engagement-1',
        limit: 2,
        offset: 35,
      );
      expect(server.requests, hasLength(1));
      final request = server.requests.single;
      expect(request.method, 'GET');
      expect(
        request.url.path,
        '/api/v1/mobile/engagements/engagement-1/timeline',
      );
      expect(request.url.queryParameters, {'limit': '2', 'offset': '35'});
      expect(page.total, 37);
      expect(page.limit, 2);
      expect(page.offset, 35);
      expect(page.hasMore, isFalse);
      final event = page.items.first;
      expect(event.eventId, 'future_event:event-1');
      expect(event.eventType, 'future_event');
      expect(event.occurredAt, DateTime.utc(2026, 11, 11, 2));
      expect(event.actorRole, 'customer');
      expect(event.actorName, '確認者・原名');
      expect(event.version, 7);
      expect(event.stageKey, 'integration');
      expect(event.summary, 'future_decision');
      expect(page.items.last.actorRole, isNull);
      expect(page.items.last.actorName, isNull);
      expect(page.items.last.summary, isNull);
    },
  );

  test(
    'timeline defaults and encoded ID cannot introduce a path/query segment',
    () async {
      final server = _Server();
      final repo = await server.login();
      addTearDown(repo.close);
      await repo.engagementTimeline('id/../other?admin=true');
      final request = server.requests.single;
      expect(
        request.url.toString(),
        contains('id%2F..%2Fother%3Fadmin%3Dtrue/timeline'),
      );
      expect(request.url.queryParameters, {'limit': '30', 'offset': '0'});
    },
  );

  test('reads require a live session before touching transport', () async {
    final server = _Server();
    final repo = server.repository();
    addTearDown(repo.close);
    await expectLater(
      repo.workbenchTasks(),
      throwsA(_error('unauthenticated')),
    );
    await expectLater(
      repo.engagementTimeline('engagement-1'),
      throwsA(_error('unauthenticated')),
    );
    expect(server.requests, isEmpty);
  });

  for (final timeline in [false, true]) {
    Future<Object> read(ApiOpcRepository repo) => timeline
        ? repo.engagementTimeline('engagement-1')
        : repo.workbenchTasks();
    final name = timeline ? 'timeline' : 'queue';

    test(
      '$name failures never reuse a successful page or refresh account',
      () async {
        final server = _Server();
        final repo = await server.login();
        addTearDown(repo.close);
        await read(repo);
        server.requests.clear();
        for (final failure in [
          (403, 'FORBIDDEN'),
          (404, 'NOT_FOUND'),
          (503, 'DATABASE_UNAVAILABLE'),
        ]) {
          server.failureStatus = failure.$1;
          server.failureCode = failure.$2;
          await expectLater(
            read(repo),
            throwsA(_error(failure.$2.toLowerCase())),
          );
        }
        expect(server.requests, hasLength(3));
        expect(
          server.requests.every((request) => request.method == 'GET'),
          isTrue,
        );
        expect(
          server.requests.every(
            (request) => request.url.path.endsWith(
              timeline ? '/timeline' : '/workbench/tasks',
            ),
          ),
          isTrue,
        );
        expect(repo.session, isNotNull);
      },
    );

    test(
      '$name revoked session clears identity, subsequent read does not send',
      () async {
        final server = _Server();
        final repo = await server.login();
        addTearDown(repo.close);
        server.failureCode = 'SESSION_REVOKED';
        server.failureStatus = 401;
        await expectLater(read(repo), throwsA(_error('unauthenticated')));
        expect(repo.session, isNull);
        await expectLater(read(repo), throwsA(_error('unauthenticated')));
        expect(server.requests, hasLength(1));
      },
    );

    test(
      '$name response from previous account is rejected after account switch',
      () async {
        final server = _Server();
        final repo = await server.login();
        addTearDown(repo.close);
        final entered = Completer<void>();
        final delayed = Completer<http.Response>();
        server.pendingRead = (_) {
          entered.complete();
          return delayed.future;
        };
        final oldRead = read(repo);
        final rejected = expectLater(
          oldRead,
          throwsA(_error('session_changed')),
        );
        await entered.future;
        await repo.logout();
        server.role = 'provider';
        server.pendingRead = null;
        await repo.login('provider@example.test', 'unused');
        delayed.complete(server.json(timeline ? _timelinePage() : _taskPage()));
        await rejected;
        expect(repo.session!.id, 'provider-1');
        server.requests.clear();
        await read(repo);
        expect(
          server.requests.single.headers['Authorization'],
          'Bearer provider-token',
        );
      },
    );
  }

  test(
    'nullable queue metadata stays null and unknown service codes are preserved',
    () {
      final task = WorkbenchTask.fromJson({
        'request_id': 'request-1',
        'public_code': 'REQ-1001',
        'title': '',
        'kind': 'future_task',
        'responsible_role': 'future_role',
        'action_target': 'future_target',
      });
      expect(task.kind, 'future_task');
      expect(task.responsibleRole, 'future_role');
      expect(task.actionTarget, 'future_target');
      expect(task.engagementId, isNull);
      expect(task.responsibleName, isNull);
      expect(task.waitingSince, isNull);
      expect(task.stageKey, isNull);
      expect(task.submissionId, isNull);
      expect(task.changeId, isNull);
      expect(task.deliveryId, isNull);
      expect(task.version, isNull);
      expect(task.confirmedCount, isNull);
      expect(task.confirmedStageKeys, isNull);
      expect(task.proposalId, isNull);
      expect(task.threadId, isNull);
    },
  );

  test(
    'confirmed stage keys are independent immutable values, not a count prefix',
    () {
      final keys = ['first_test', 'integration', 'launch_test'];
      final task = WorkbenchTask.fromJson({
        ..._task(),
        'confirmed_stage_keys': keys,
      });
      keys.insert(0, 'prototype');
      expect(task.confirmedStageKeys, [
        'first_test',
        'integration',
        'launch_test',
      ]);
      expect(task.confirmedStageKeys, isNot(contains('prototype')));
      final direct = WorkbenchTask(
        requestId: 'r',
        publicCode: 'REQ',
        title: '',
        kind: 'stage_revise',
        responsibleRole: 'provider',
        actionTarget: 'milestone',
        confirmedStageKeys: keys,
      );
      keys.clear();
      expect(direct.confirmedStageKeys, hasLength(4));
      expect(() => direct.confirmedStageKeys!.clear(), throwsUnsupportedError);
      expect(
        WorkbenchTask.fromJson({
          ..._task(),
          'confirmed_stage_keys': [],
        }).confirmedStageKeys,
        isEmpty,
      );
    },
  );

  test(
    'change and schedule timeline codes retain their decision summaries',
    () {
      final page = WorkbenchTimelinePage.fromJson({
        'items': [
          {..._event(type: 'stage_change_proposed'), 'summary': null},
          {..._event(type: 'stage_change_decided'), 'summary': 'approved'},
          {..._event(type: 'stage_change_decided'), 'summary': 'rejected'},
          {..._event(type: 'schedule_revised'), 'summary': null},
        ],
        'total': 4,
        'limit': 30,
        'offset': 0,
      });
      expect(page.items.map((event) => event.eventType), [
        'stage_change_proposed',
        'stage_change_decided',
        'stage_change_decided',
        'schedule_revised',
      ]);
      expect(page.items.map((event) => event.summary), [
        null,
        'approved',
        'rejected',
        null,
      ]);
    },
  );

  test(
    'pages copy item lists and expose immutable snapshots and empty totals',
    () {
      final tasks = [WorkbenchTask.fromJson(_task())];
      final page = WorkbenchTaskPage(
        items: tasks,
        total: 1,
        limit: 20,
        offset: 0,
        counts: const WorkbenchCounts(admin: 0, customer: 0, provider: 1),
      );
      tasks.clear();
      expect(page.items, hasLength(1));
      expect(() => page.items.clear(), throwsUnsupportedError);
      expect(page.hasMore, isFalse);
      final events = [WorkbenchTimelineEvent.fromJson(_event())];
      final timeline = WorkbenchTimelinePage(
        items: events,
        total: 1,
        limit: 30,
        offset: 0,
      );
      events.clear();
      expect(timeline.items, hasLength(1));
      expect(() => timeline.items.clear(), throwsUnsupportedError);
      final empty = WorkbenchTaskPage.fromJson({
        ..._taskPage(items: []),
        'total': 0,
        'counts': {'admin': 0, 'customer': 0, 'provider': 0},
      });
      expect(empty.hasMore, isFalse);
      expect(empty.items, isEmpty);
    },
  );

  final malformedTasks = <String, Map<String, dynamic>>{
    'missing items': {..._taskPage()}..remove('items'),
    'non-list items': {..._taskPage(), 'items': {}},
    'non-object row': {
      ..._taskPage(),
      'items': [null],
    },
    'negative total': {..._taskPage(), 'total': -1},
    'zero limit': {..._taskPage(), 'limit': 0},
    'fractional offset': {..._taskPage(), 'offset': 1.5},
    'missing counts': {..._taskPage()}..remove('counts'),
    'negative count': {
      ..._taskPage(),
      'counts': {'admin': -1, 'customer': 0, 'provider': 0},
    },
    'invalid title': _taskPage(
      items: [
        {..._task(), 'title': 42},
      ],
    ),
    'invalid waiting time': _taskPage(
      items: [
        {..._task(), 'waiting_since': 'not a date'},
      ],
    ),
    'invalid version': _taskPage(
      items: [
        {..._task(), 'version': '7'},
      ],
    ),
    'non-list stage keys': _taskPage(
      items: [
        {..._task(), 'confirmed_stage_keys': 'prototype'},
      ],
    ),
    'invalid stage key': _taskPage(
      items: [
        {
          ..._task(),
          'confirmed_stage_keys': ['prototype', 1],
        },
      ],
    ),
  };
  for (final entry in malformedTasks.entries) {
    test(
      'queue rejects malformed ${entry.key} through repository error contract',
      () async {
        final server = _Server()..tasks = entry.value;
        final repo = await server.login();
        addTearDown(repo.close);
        await expectLater(
          repo.workbenchTasks(),
          throwsA(_error('invalid_response')),
        );
        expect(server.requests, hasLength(1));
      },
    );
  }

  for (final entry in <String, Map<String, dynamic>>{
    'missing time': {..._event(), 'occurred_at': null},
    'invalid time': {..._event(), 'occurred_at': 'not a date'},
    'invalid summary': {
      ..._event(),
      'summary': {'private': 'reason'},
    },
  }.entries) {
    test('timeline rejects malformed ${entry.key}', () {
      expect(
        () => WorkbenchTimelinePage.fromJson({
          ..._timelinePage(),
          'items': [entry.value],
        }),
        throwsA(_error('invalid_response')),
      );
    });
  }
}
