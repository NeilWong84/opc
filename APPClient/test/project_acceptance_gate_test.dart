import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opc_app/core/app_controller.dart';
import 'package:opc_app/data/models.dart';
import 'package:opc_app/data/repository.dart';
import 'package:opc_app/features/api_work_page.dart';

import 'api_project_detail_test.dart' show ProjectRepository, task;
import 'api_ui_test.dart' show host, record, tapKey;
import 'project_milestone_test.dart' show phaseBoard;

class _Repository extends ProjectRepository {
  bool queueFails = false;
  @override
  Future<WorkbenchTaskPage> workbenchTasks({
    int limit = 20,
    int offset = 0,
    String q = '',
    DateTime? dateFrom,
    DateTime? dateTo,
    String? responsibleRole,
    String? requestId,
    String? engagementId,
    String sortOrder = 'asc',
  }) {
    if (queueFails) {
      throw const RepositoryException('network_unavailable', 'Offline');
    }
    return super.workbenchTasks(
      limit: limit,
      offset: offset,
      q: q,
      dateFrom: dateFrom,
      dateTo: dateTo,
      responsibleRole: responsibleRole,
      requestId: requestId,
      engagementId: engagementId,
      sortOrder: sortOrder,
    );
  }
}

const _delivery = Delivery(
  id: 'released-final',
  version: 4,
  sourceName: 'source.zip',
  sourceRef: 'fixed',
  guideName: '使用说明',
  testName: '测试结果',
  note: '已公开成果',
  published: true,
);

Future<void> _mount(WidgetTester tester, _Repository repo) async {
  final app = AppController(repo);
  addTearDown(app.dispose);
  await app.setLocale(const Locale('zh'));
  await tester.pumpWidget(host(app, ApiWorkPage(app: app, id: 'request-1')));
  await tester.pumpAndSettle();
}

void main() {
  for (final scenario in [
    'waiting_delivery',
    'queue_failure',
    'wrong_id',
    'wrong_version',
  ]) {
    testWidgets(
      'final acceptance fails closed for $scenario while published revision stays available',
      (tester) async {
        final repo = _Repository()
          ..item = record(state: 'awaiting_acceptance', deliveries: [_delivery])
          ..queueFails = scenario == 'queue_failure'
          ..tasks = [
            task(
              kind: scenario == 'waiting_delivery'
                  ? 'waiting_delivery'
                  : 'acceptance',
              target: 'delivery',
              stage: null,
              submission: null,
              delivery: scenario == 'wrong_id' ? 'another-final' : _delivery.id,
              version: scenario == 'wrong_version' ? 3 : 4,
            ),
          ];
        await _mount(tester, repo);
        expect(find.byKey(const Key('api-accept-delivery')), findsNothing);
        expect(find.byKey(const Key('api-revision')), findsOneWidget);
        expect(repo.accepted, 0);
        expect(repo.fullReads, 0);
      },
    );
  }
  for (final policy in ['four_stage', 'legacy']) {
    testWidgets(
      'exact authorized acceptance task permits final acceptance for $policy',
      (tester) async {
        final repo = _Repository()
          ..item = record(state: 'awaiting_acceptance', deliveries: [_delivery])
          ..data = phaseBoard(policy: policy)
          ..tasks = [
            task(
              kind: 'acceptance',
              target: 'delivery',
              stage: null,
              submission: null,
              delivery: _delivery.id,
              version: _delivery.version,
            ),
          ];
        await _mount(tester, repo);
        expect(find.byKey(const Key('api-revision')), findsOneWidget);
        await tapKey(tester, 'api-accept-delivery');
        expect(repo.accepted, 0);
        await tapKey(tester, 'api-confirm-dialog');
        expect(repo.accepted, _delivery.version);
        expect(repo.fullReads, 0);
      },
    );
  }
}
