import 'models.dart';

/// A server-scoped queue row. Its target identifies navigation, not permission
/// to execute an action; detail and command endpoints recheck authorization.
class WorkbenchTask {
  WorkbenchTask({
    required this.requestId,
    required this.publicCode,
    required this.title,
    required this.kind,
    required this.responsibleRole,
    required this.actionTarget,
    this.engagementId,
    this.responsibleName,
    this.waitingSince,
    this.stageKey,
    this.submissionId,
    this.changeId,
    this.deliveryId,
    this.version,
    this.confirmedCount,
    List<String>? confirmedStageKeys,
    this.proposalId,
    this.threadId,
  }) : confirmedStageKeys = confirmedStageKeys == null
           ? null
           : List.unmodifiable(confirmedStageKeys);

  final String requestId;
  final String? engagementId;
  final String publicCode;
  final String title;
  // Keep service codes, including future values, for controlled UI translation.
  final String kind;
  final String responsibleRole;
  final String? responsibleName;
  final DateTime? waitingSince;
  final String? stageKey;
  final String? submissionId;
  final String? changeId;
  final String? deliveryId;
  final int? version;
  final int? confirmedCount;
  final List<String>? confirmedStageKeys;
  final String actionTarget;
  final String? proposalId;
  final String? threadId;

  factory WorkbenchTask.fromJson(Map<String, dynamic> json) => WorkbenchTask(
    requestId: _string(json, 'request_id'),
    engagementId: _optionalString(json, 'engagement_id'),
    publicCode: _string(json, 'public_code'),
    title: _string(json, 'title'),
    kind: _string(json, 'kind'),
    responsibleRole: _string(json, 'responsible_role'),
    responsibleName: _optionalString(json, 'responsible_name'),
    waitingSince: _optionalTime(json, 'waiting_since'),
    stageKey: _optionalString(json, 'stage_key'),
    submissionId: _optionalString(json, 'submission_id'),
    changeId: _optionalString(json, 'change_id'),
    deliveryId: _optionalString(json, 'delivery_id'),
    version: _optionalInt(json, 'version'),
    confirmedCount: _optionalInt(json, 'confirmed_count'),
    confirmedStageKeys: _optionalStrings(json, 'confirmed_stage_keys'),
    actionTarget: _string(json, 'action_target'),
    proposalId: _optionalString(json, 'proposal_id'),
    threadId: _optionalString(json, 'thread_id'),
  );
}

class WorkbenchCounts {
  const WorkbenchCounts({
    required this.admin,
    required this.customer,
    required this.provider,
  });

  final int admin;
  final int customer;
  final int provider;

  factory WorkbenchCounts.fromJson(Map<String, dynamic> json) =>
      WorkbenchCounts(
        admin: _nonnegativeInt(json, 'admin'),
        customer: _nonnegativeInt(json, 'customer'),
        provider: _nonnegativeInt(json, 'provider'),
      );
}

class WorkbenchTaskPage {
  WorkbenchTaskPage({
    required List<WorkbenchTask> items,
    required this.total,
    required this.limit,
    required this.offset,
    required this.counts,
  }) : items = List.unmodifiable(items);

  final List<WorkbenchTask> items;
  final int total;
  final int limit;
  final int offset;
  final WorkbenchCounts counts;
  bool get hasMore => offset + items.length < total;

  factory WorkbenchTaskPage.fromJson(Map<String, dynamic> json) =>
      WorkbenchTaskPage(
        items: _rows(json).map(WorkbenchTask.fromJson).toList(),
        total: _nonnegativeInt(json, 'total'),
        limit: _pageLimit(json),
        offset: _nonnegativeInt(json, 'offset'),
        counts: WorkbenchCounts.fromJson(_object(json['counts'])),
      );
}

/// A visible business record. `summary` is a service decision code, not a
/// translated label or unrestricted customer/admin text.
class WorkbenchTimelineEvent {
  const WorkbenchTimelineEvent({
    required this.eventId,
    required this.eventType,
    required this.occurredAt,
    this.actorRole,
    this.actorName,
    this.version,
    this.stageKey,
    this.summary,
  });

  final String eventId;
  final String eventType;
  final DateTime occurredAt;
  final String? actorRole;
  final String? actorName;
  final int? version;
  final String? stageKey;
  final String? summary;

  factory WorkbenchTimelineEvent.fromJson(Map<String, dynamic> json) =>
      WorkbenchTimelineEvent(
        eventId: _string(json, 'event_id'),
        eventType: _string(json, 'event_type'),
        occurredAt: _optionalTime(json, 'occurred_at') ?? _invalid(),
        actorRole: _optionalString(json, 'actor_role'),
        actorName: _optionalString(json, 'actor_name'),
        version: _optionalInt(json, 'version'),
        stageKey: _optionalString(json, 'stage_key'),
        summary: _optionalString(json, 'summary'),
      );
}

class WorkbenchTimelinePage {
  WorkbenchTimelinePage({
    required List<WorkbenchTimelineEvent> items,
    required this.total,
    required this.limit,
    required this.offset,
  }) : items = List.unmodifiable(items);

  final List<WorkbenchTimelineEvent> items;
  final int total;
  final int limit;
  final int offset;
  bool get hasMore => offset + items.length < total;

  factory WorkbenchTimelinePage.fromJson(Map<String, dynamic> json) =>
      WorkbenchTimelinePage(
        items: _rows(json).map(WorkbenchTimelineEvent.fromJson).toList(),
        total: _nonnegativeInt(json, 'total'),
        limit: _pageLimit(json),
        offset: _nonnegativeInt(json, 'offset'),
      );
}

Never _invalid() => throw const RepositoryException(
  'invalid_response',
  'Invalid workbench response',
);

Map<String, dynamic> _object(dynamic value) =>
    value is Map<String, dynamic> ? value : _invalid();

Iterable<Map<String, dynamic>> _rows(Map<String, dynamic> json) {
  final value = json['items'];
  if (value is! List) _invalid();
  return value.map(_object);
}

String _string(Map<String, dynamic> json, String key) =>
    json[key] is String ? json[key] as String : _invalid();

String? _optionalString(Map<String, dynamic> json, String key) =>
    json[key] == null ? null : _string(json, key);

List<String>? _optionalStrings(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is! List || value.any((item) => item is! String)) _invalid();
  return value.cast<String>();
}

int? _optionalInt(Map<String, dynamic> json, String key) => json[key] == null
    ? null
    : (json[key] is int ? json[key] as int : _invalid());

int _nonnegativeInt(Map<String, dynamic> json, String key) {
  final value = _optionalInt(json, key);
  return value != null && value >= 0 ? value : _invalid();
}

int _pageLimit(Map<String, dynamic> json) {
  final value = _nonnegativeInt(json, 'limit');
  return value > 0 ? value : _invalid();
}

DateTime? _optionalTime(Map<String, dynamic> json, String key) {
  final value = _optionalString(json, key);
  return value == null ? null : DateTime.tryParse(value) ?? _invalid();
}
