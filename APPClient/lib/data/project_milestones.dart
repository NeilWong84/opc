import 'models.dart';

enum MilestoneState {
  notStarted,
  inProgress,
  pendingConfirmation,
  revision,
  completed,
}

class ProjectMilestoneBoard {
  ProjectMilestoneBoard({
    required this.engagementId,
    required this.requestId,
    required this.policy,
    required this.engagementVersion,
    required this.engagementState,
    required this.agreementVersion,
    required this.canSubmitFinal,
    required this.stages,
    this.changes = const [],
  });
  final String engagementId;
  final String requestId;
  final String policy;
  final int engagementVersion;
  final String engagementState;
  bool get editable => ['executing', 'revision'].contains(engagementState);
  final int agreementVersion;
  final bool canSubmitFinal;
  final List<ProjectMilestone> stages;
  final List<MilestoneChange> changes;
  MilestoneChange? get pendingChange =>
      changes.where((c) => c.status == 'pending').firstOrNull;
  bool get legacy => policy == 'legacy';
  factory ProjectMilestoneBoard.fromJson(Map<String, dynamic> json) {
    final policy = json['policy'] as String;
    if (!['legacy', 'four_stage'].contains(policy)) {
      throw const RepositoryException(
        'invalid_response',
        'Unknown milestone policy',
      );
    }
    final stages = (json['stages'] as List)
        .map((s) => ProjectMilestone.fromJson(Map<String, dynamic>.from(s)))
        .toList();
    if (policy == 'four_stage' &&
        (stages.length != 4 || stages.map((s) => s.key).toSet().length != 4)) {
      throw const RepositoryException(
        'invalid_response',
        'Invalid milestone board',
      );
    }
    return ProjectMilestoneBoard(
      engagementId: json['engagement_id'] as String,
      requestId: json['request_id'] as String,
      policy: policy,
      engagementVersion: json['engagement_version'] as int,
      engagementState: json['engagement_state'] as String,
      agreementVersion: json['agreement_version'] as int,
      canSubmitFinal: json['can_submit_final'] == true,
      stages: stages,
      changes: (json['changes'] as List? ?? [])
          .map((c) => MilestoneChange(Map<String, dynamic>.from(c)))
          .toList(),
    );
  }
}

class ProjectMilestone {
  ProjectMilestone({
    required this.id,
    required this.key,
    required this.rowVersion,
    required this.state,
    required this.confirmationValid,
    required this.recordedState,
    required this.submissions,
    required this.events,
    this.planDate,
    this.startedAt,
    this.completedAt,
    this.currentSubmissionId,
    this.onTime,
  });
  final String id;
  final String key;
  final int rowVersion;
  final MilestoneState state;
  final bool confirmationValid;
  final String recordedState;
  final DateTime? planDate;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final bool? onTime;
  final String? currentSubmissionId;
  final List<MilestoneSubmission> submissions;
  final List<MilestoneEvent> events;
  MilestoneSubmission? get current =>
      submissions.where((s) => s.id == currentSubmissionId).firstOrNull;
  factory ProjectMilestone.fromJson(Map<String, dynamic> json) =>
      ProjectMilestone(
        id: json['id'] as String,
        key: json['stage_key'] as String,
        rowVersion: json['row_version'] as int,
        state: switch (json['state']) {
          'not_started' => MilestoneState.notStarted,
          'in_progress' => MilestoneState.inProgress,
          'pending_confirmation' => MilestoneState.pendingConfirmation,
          'revision' => MilestoneState.revision,
          'completed' => MilestoneState.completed,
          _ => throw const RepositoryException(
            'invalid_response',
            'Unknown milestone state',
          ),
        },
        confirmationValid: json['confirmation_valid'] == true,
        recordedState: json['recorded_state'] as String,
        planDate: parseRequestDate(json['plan_date']),
        startedAt: _time(json['started_at']),
        completedAt: _time(json['completed_at']),
        currentSubmissionId: json['current_submission_id'] as String?,
        onTime: json['submitted_on_time'] as bool?,
        submissions: (json['submissions'] as List)
            .map(
              (s) => MilestoneSubmission.fromJson(Map<String, dynamic>.from(s)),
            )
            .toList(),
        events: (json['events'] as List)
            .map((e) => MilestoneEvent(Map<String, dynamic>.from(e)))
            .toList(),
      );
}

class MilestoneSubmission {
  MilestoneSubmission(this.data, this.files);
  final Map<String, dynamic> data;
  final List<RemoteFile> files;
  String get id => data['id'] as String;
  int get version => data['version'] as int;
  String get artifactVersion => data['artifact_version'] as String;
  String get summary => data['summary'] as String;
  String get instructions => data['instructions'] as String;
  String get author => data['submitted_name'] as String;
  DateTime get submittedAt => DateTime.parse(data['submitted_at'] as String);
  bool get filesAvailable => data['files_available'] == true;
  Map<String, dynamic>? get decision => data['decision'] == null
      ? null
      : Map<String, dynamic>.from(data['decision']);
  factory MilestoneSubmission.fromJson(Map<String, dynamic> json) =>
      MilestoneSubmission(
        json,
        (json['files'] as List).map((value) {
          final f = Map<String, dynamic>.from(value);
          return RemoteFile(
            id: f['id'] as String,
            name: f['original_name'] as String,
            sizeBytes: f['size_bytes'] as int,
            mediaType: f['media_type'] as String,
            scanStatus: f['scan_status'] as String,
            uploadStatus: f['upload_status'] as String,
            sha256: f['sha256'] as String,
          );
        }).toList(),
      );
}

class MilestoneEvent {
  MilestoneEvent(this.data);
  final Map<String, dynamic> data;
  String get kind => data['event_type'] as String;
  String get author => data['actor_name'] as String;
  String get role => data['actor_role'] as String;
  DateTime get occurredAt => DateTime.parse(data['occurred_at'] as String);
  String get reason => data['reason'] as String;
}

class MilestoneChange {
  MilestoneChange(this.data);
  final Map<String, dynamic> data;
  String get id => data['id'] as String;
  String get status => data['status'] as String;
  bool get canApprove => data['can_approve'] == true;
  bool get canReject => data['can_reject'] == true;
  String get reason => data['reason'] as String;
  String get author => data['proposed_name'] as String;
  DateTime get proposedAt => DateTime.parse(data['proposed_at'] as String);
  List<String> get affected => List<String>.from(data['affected_stage_keys']);
  Map<String, dynamic>? get decision => data['decision'] == null
      ? null
      : Map<String, dynamic>.from(data['decision']);
}

DateTime? _time(Object? value) =>
    value == null ? null : DateTime.parse(value as String);

/// 与旧Mock接口分开；真实API不能用缺少阶段功能的Mock代替成功。
abstract class ProjectMilestoneRepository {
  Future<void> proposeMilestoneChange(
    ProjectMilestoneBoard board,
    String reason,
    List<String> affected,
  );
  Future<void> decideMilestoneChange(
    ProjectMilestoneBoard board,
    MilestoneChange change,
    String decision,
    String feedback,
  );
  Future<ProjectMilestoneBoard> projectMilestones(String engagementId);
  Future<void> startMilestone(
    ProjectMilestoneBoard board,
    ProjectMilestone stage,
  );
  Future<void> submitMilestone(
    ProjectMilestoneBoard board,
    ProjectMilestone stage,
    Map<String, dynamic> content,
  );
  Future<void> decideMilestone(
    ProjectMilestoneBoard board,
    ProjectMilestone stage,
    String submissionId,
    String decision,
    String feedback,
  );
  Future<void> withdrawMilestone(
    ProjectMilestoneBoard board,
    ProjectMilestone stage,
    String submissionId,
    String reason,
  );
}
