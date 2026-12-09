import 'package:flutter_test/flutter_test.dart';
import 'package:opc_app/data/models.dart';

void main() {
  test('empty and completion-only plans remain valid', () {
    expect(const RequestSchedule().isChronological, isTrue);
    expect(
      RequestSchedule(completionDate: DateTime(2027, 2, 28)).isChronological,
      isTrue,
    );
  });

  test('any milestone requires a completion date', () {
    final date = DateTime(2027, 2, 5);
    for (final schedule in [
      RequestSchedule(prototypeDate: date),
      RequestSchedule(firstTestDate: date),
      RequestSchedule(integrationDate: date),
      RequestSchedule(launchTestDate: date),
    ]) {
      expect(schedule.hasMilestones, isTrue);
      expect(schedule.isChronological, isFalse);
    }
  });

  test('optional empty milestones are skipped in an ordered plan', () {
    final schedule = RequestSchedule(
      prototypeDate: DateTime(2027, 2, 5),
      integrationDate: DateTime(2027, 2, 18),
      completionDate: DateTime(2027, 2, 28),
    );
    expect(schedule.isChronological, isTrue);
  });

  test('same calendar dates are valid regardless of time and timezone', () {
    final schedule = RequestSchedule(
      prototypeDate: DateTime.utc(2027, 2, 28, 23, 59),
      firstTestDate: DateTime(2027, 2, 28),
      integrationDate: DateTime.utc(2027, 2, 28, 12),
      launchTestDate: DateTime(2027, 2, 28, 1),
      completionDate: DateTime.utc(2027, 2, 28),
    );
    expect(schedule.isChronological, isTrue);
  });

  final reversed = <String, RequestSchedule>{
    'prototype before first test': RequestSchedule(
      prototypeDate: DateTime(2027, 2, 11),
      firstTestDate: DateTime(2027, 2, 10),
      completionDate: DateTime(2027, 2, 28),
    ),
    'first test before integration': RequestSchedule(
      firstTestDate: DateTime(2027, 2, 19),
      integrationDate: DateTime(2027, 2, 18),
      completionDate: DateTime(2027, 2, 28),
    ),
    'integration before launch test': RequestSchedule(
      integrationDate: DateTime(2027, 2, 21),
      launchTestDate: DateTime(2027, 2, 20),
      completionDate: DateTime(2027, 2, 28),
    ),
    'launch test before completion': RequestSchedule(
      launchTestDate: DateTime(2027, 3, 1),
      completionDate: DateTime(2027, 2, 28),
    ),
    'prototype before integration across an empty first test': RequestSchedule(
      prototypeDate: DateTime(2027, 2, 19),
      integrationDate: DateTime(2027, 2, 18),
      completionDate: DateTime(2027, 2, 28),
    ),
  };
  for (final entry in reversed.entries) {
    test('rejects reversed ${entry.key}', () {
      expect(entry.value.isChronological, isFalse);
    });
  }
}
