import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../l10n/strings.dart';
import 'api_workspace.dart';
import 'api_file_card.dart';
import 'api_classifications.dart';
import 'api_request_dates.dart';

/// The injectable picker keeps platform file selection separate from upload.
Future<RemoteFile?> pickAndUpload(
  BuildContext context,
  AppController app,
) async {
  RemoteFile? uploaded;
  await apiAction(context, app, () async {
    final choice = await FilePicker.pickFiles(
      allowMultiple: false,
      withData: false,
    );
    if (choice == null || choice.files.isEmpty) return;
    final picked = choice.files.single;
    if (picked.size <= 0 || picked.size > 20 * 1024 * 1024) {
      throw const RepositoryException('file_too_large', 'Invalid file size');
    }
    final bytes =
        picked.bytes ??
        (picked.path == null ? null : await File(picked.path!).readAsBytes());
    if (bytes == null || bytes.isEmpty || bytes.length > 20 * 1024 * 1024) {
      throw const RepositoryException('file_too_large', 'Invalid file size');
    }
    uploaded = await remote(app).uploadFile(picked.name, bytes);
  });
  return uploaded;
}

/// Keep validation at full width; the unchanged character counter has its own row.
class ApiLengthCounter extends StatelessWidget {
  const ApiLengthCounter({
    super.key,
    required this.controller,
    required this.maxLength,
    required this.builder,
    this.enabled = true,
  });
  final TextEditingController controller;
  final int maxLength;
  final Widget Function(bool overLimit) builder;
  final bool enabled;

  static Widget? inputCounter(
    BuildContext context, {
    required int currentLength,
    required bool isFocused,
    int? maxLength,
  }) => null;

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, value, _) {
          final length = value.text.characters.length;
          final overLimit = length > maxLength;
          final remaining = overLimit ? 0 : maxLength - length;
          final theme = Theme.of(context);
          final states = <WidgetState>{
            if (!enabled) WidgetState.disabled,
            if (overLimit) WidgetState.error,
          };
          final counterStyle = theme.textTheme.bodySmall!
              .copyWith(
                color: enabled
                    ? theme.colorScheme.onSurfaceVariant
                    : theme.colorScheme.onSurface.withValues(alpha: .38),
              )
              .merge(
                WidgetStateProperty.resolveAs<TextStyle?>(
                  theme.inputDecorationTheme.helperStyle,
                  states,
                ),
              )
              .merge(
                WidgetStateProperty.resolveAs<TextStyle?>(
                  theme.inputDecorationTheme.counterStyle,
                  states,
                ),
              );
          final errorStyle = WidgetStateProperty.resolveAs<TextStyle?>(
            theme.inputDecorationTheme.errorStyle,
            states,
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              builder(overLimit),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                child: Text(
                  '$length/$maxLength',
                  textAlign: TextAlign.end,
                  style: overLimit
                      ? counterStyle.copyWith(
                          color: errorStyle?.color ?? theme.colorScheme.error,
                        )
                      : counterStyle,
                  semanticsLabel: MaterialLocalizations.of(
                    context,
                  ).remainingTextFieldCharacterCount(remaining),
                ),
              ),
            ],
          );
        },
      );
}

class ApiFileList extends StatelessWidget {
  const ApiFileList({
    super.key,
    required this.app,
    required this.files,
    this.onRemove,
  });
  final AppController app;
  final List<RemoteFile> files;
  final ValueChanged<RemoteFile>? onRemove;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final file in files)
        ApiFileCard(
          key: ValueKey('api-file-${file.id}'),
          name: file.name,
          mediaType: file.mediaType,
          sizeBytes: file.sizeBytes,
          warning: !file.isReady,
          status: file.isReady
              ? l10n(context).apiFileReady
              : file.scanStatus == 'pending'
              ? l10n(context).apiFilePending
              : l10n(context).apiFileBlocked,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ApiFilePage(app: app, fileId: file.id),
            ),
          ),
          trailing: onRemove == null
              ? null
              : IconButton(
                  tooltip: l10n(context).apiRemoveFile,
                  onPressed: app.busy ? null : () => onRemove!(file),
                  icon: const Icon(Icons.close),
                ),
        ),
    ],
  );
}

class ApiRequestPage extends StatefulWidget {
  const ApiRequestPage({super.key, required this.app, this.item});
  final AppController app;
  final WorkItem? item;
  @override
  State<ApiRequestPage> createState() => _ApiRequestPageState();
}

class _ApiRequestPageState extends State<ApiRequestPage> {
  final _form = GlobalKey<FormState>();
  late final RequestDraft? _initialDraft =
      widget.item?.requestDraft ?? widget.app.repository.draft;
  bool get _editing => widget.item != null;
  bool get _fullEdit =>
      !_editing || (_canEdit && widget.item!.customerEditMode == 'full');
  bool get _canEdit =>
      !_editing || widget.item!.canEditRequestBy(widget.app.repository.session);
  late String? _platformCode = _initialDraft?.platformCode;
  late String? _developmentTypeCode = _initialDraft?.developmentTypeCode;
  late final _description = TextEditingController(
    text: _initialDraft?.description ?? '',
  );
  late final _timing = TextEditingController(
    text: _initialDraft?.completionDate == null
        ? _initialDraft?.timing ?? ''
        : requestDateValue(_initialDraft!.completionDate!),
  );
  late DateTime? _prototypeDate = _initialDraft?.prototypeDate;
  late DateTime? _firstTestDate = _initialDraft?.firstTestDate;
  late DateTime? _integrationDate = _initialDraft?.integrationDate;
  late DateTime? _launchTestDate = _initialDraft?.launchTestDate;
  late final _budget = TextEditingController(text: _initialDraft?.budget ?? '');
  late final List<RemoteFile> _files = [...?_initialDraft?.files];

  List<DateTime?> get _scheduleDates => [
    _prototypeDate,
    _firstTestDate,
    _integrationDate,
    _launchTestDate,
    parseRequestDate(_timing.text),
  ];

  DateTime? _dateFloor(int index) => _scheduleDates
      .take(index)
      .whereType<DateTime>()
      .map((date) => DateUtils.dateOnly(date))
      .fold<DateTime?>(
        null,
        (latest, date) =>
            latest == null || date.isAfter(latest) ? date : latest,
      );

  DateTime? _dateCeiling(int index) => _scheduleDates
      .skip(index + 1)
      .whereType<DateTime>()
      .map((date) => DateUtils.dateOnly(date))
      .fold<DateTime?>(
        null,
        (earliest, date) =>
            earliest == null || date.isBefore(earliest) ? date : earliest,
      );

  @override
  void dispose() {
    _description.dispose();
    _timing.dispose();
    _budget.dispose();
    super.dispose();
  }

  RequestDraft get _draft => RequestDraft(
    platformCode: _platformCode,
    developmentTypeCode: _developmentTypeCode,
    description: _description.text.trim(),
    timing: _timing.text.trim(),
    completionDate: parseRequestDate(_timing.text),
    prototypeDate: _prototypeDate,
    firstTestDate: _firstTestDate,
    integrationDate: _integrationDate,
    launchTestDate: _launchTestDate,
    budget: _budget.text.trim(),
    files: _files,
    attachmentNames: _files.map((f) => f.name).toList(),
  );

  Future<void> _save(bool submit) async {
    if (!_canEdit) return;
    if (!_draft.schedule.isChronological) {
      _form.currentState!.validate();
      return;
    }
    if ((_editing || submit) && !_form.currentState!.validate()) return;
    final s = l10n(context);
    final ok = await apiAction(
      context,
      widget.app,
      () async {
        if (_editing) {
          await remote(widget.app).updateRequest(widget.item!.id, _draft);
        } else if (submit) {
          await widget.app.repository.submitRequest(_draft);
        } else {
          await widget.app.repository.saveDraft(_draft);
        }
      },
      success: _editing
          ? s.apiChanged
          : submit
          ? s.apiSubmitted
          : s.apiDraftSaved,
    );
    if (ok && mounted && (submit || _editing)) Navigator.pop(context);
  }

  Future<void> _pick() async {
    final result = await pickAndUpload(context, widget.app);
    if (result != null && mounted) setState(() => _files.add(result));
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.app,
    builder: (context, _) {
      final s = l10n(context);
      return OpcPage(
        title: _editing
            ? (_fullEdit ? s.requestEdit : s.requestEditScheduleFiles)
            : s.apiRequestTitle,
        bottom: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PrimaryButton(
              key: Key(
                _editing ? 'api-save-request-changes' : 'api-submit-request',
              ),
              label: _editing ? s.requestSaveChanges : s.apiSubmitRequest,
              icon: _editing ? Icons.save_outlined : Icons.send_outlined,
              onPressed: widget.app.busy || !_canEdit
                  ? null
                  : () => _save(true),
            ),
            if (!_editing) ...[
              const Gap(8),
              PrimaryButton(
                key: const Key('api-save-draft'),
                label: s.apiSaveDraft,
                secondary: true,
                onPressed: widget.app.busy ? null : () => _save(false),
              ),
            ],
          ],
        ),
        child: LocalizedForm(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InfoNote(
                _editing
                    ? (_fullEdit
                          ? s.requestEditReviewNotice
                          : s.requestEditLimitedNotice)
                    : s.apiReviewNotice,
              ),
              const Gap(20),
              ApiClassificationFields(
                app: widget.app,
                enabled: _fullEdit,
                platformCode: _platformCode,
                developmentTypeCode: _developmentTypeCode,
                onPlatformChanged: (value) =>
                    setState(() => _platformCode = value),
                onTypeChanged: (value) =>
                    setState(() => _developmentTypeCode = value),
              ),
              const Gap(20),
              OpcCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OpcLabeledField(
                      label: s.apiDescription,
                      child: ApiLengthCounter(
                        controller: _description,
                        maxLength: 4000,
                        enabled: !widget.app.busy && _fullEdit,
                        builder: (overLimit) => TextFormField(
                          key: const Key('api-request-description'),
                          decoration: InputDecoration(
                            errorText: overLimit ? '' : null,
                          ),
                          controller: _description,
                          minLines: 6,
                          maxLines: 12,
                          maxLength: 4000,
                          buildCounter: ApiLengthCounter.inputCounter,
                          enabled: !widget.app.busy && _fullEdit,
                          validator: (value) => (value ?? '').trim().length < 10
                              ? s.errorDescription
                              : null,
                        ),
                      ),
                    ),
                    const Gap(16),
                    ApiRequestDateField(
                      fieldKey: 'api-request-timing',
                      pickerKey: 'api-pick-completion-date',
                      label: s.apiTiming,
                      value: _timing.text,
                      enabled: _canEdit && !widget.app.busy,
                      onChanged: (value) =>
                          setState(() => _timing.text = value),
                    ),
                    const Gap(12),
                    Text(
                      s.requestMilestoneHint,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const Gap(12),
                    for (final indexed in [
                      (
                        'prototype',
                        s.requestPrototypeDate,
                        _prototypeDate,
                        (DateTime? date) => _prototypeDate = date,
                      ),
                      (
                        'first-test',
                        s.requestFirstTestDate,
                        _firstTestDate,
                        (DateTime? date) => _firstTestDate = date,
                      ),
                      (
                        'integration',
                        s.requestIntegrationDate,
                        _integrationDate,
                        (DateTime? date) => _integrationDate = date,
                      ),
                      (
                        'launch-test',
                        s.requestLaunchTestDate,
                        _launchTestDate,
                        (DateTime? date) => _launchTestDate = date,
                      ),
                    ].asMap().entries) ...[
                      ApiRequestDateField(
                        fieldKey: 'api-request-${indexed.value.$1}',
                        label: indexed.value.$2,
                        value: indexed.value.$3 == null
                            ? ''
                            : requestDateValue(indexed.value.$3!),
                        optional: true,
                        firstDate: _dateFloor(indexed.key),
                        lastDate: _dateCeiling(indexed.key),
                        enabled:
                            _canEdit &&
                            !widget.app.busy &&
                            parseRequestDate(_timing.text) != null,
                        onChanged: (value) => setState(
                          () => indexed.value.$4(parseRequestDate(value)),
                        ),
                      ),
                      const Gap(12),
                    ],
                    const Gap(8),
                    OpcLabeledField(
                      label: s.apiBudget,
                      child: ApiLengthCounter(
                        controller: _budget,
                        maxLength: 500,
                        enabled: !widget.app.busy && _fullEdit,
                        builder: (overLimit) => TextFormField(
                          key: const Key('api-request-budget'),
                          decoration: InputDecoration(
                            errorText: overLimit ? '' : null,
                          ),
                          controller: _budget,
                          maxLength: 500,
                          buildCounter: ApiLengthCounter.inputCounter,
                          maxLines: null,
                          enabled: !widget.app.busy && _fullEdit,
                          validator: (v) =>
                              (v ?? '').trim().isEmpty ? s.apiRequired : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Gap(20),
              SectionLabel(s.apiFiles),
              const Gap(8),
              ApiFileList(
                app: widget.app,
                files: _files,
                onRemove: _canEdit
                    ? (file) => setState(() => _files.remove(file))
                    : null,
              ),
              PrimaryButton(
                key: const Key('api-file-pick'),
                label: s.apiPickFile,
                icon: Icons.attach_file,
                secondary: true,
                onPressed: widget.app.busy || !_canEdit ? null : _pick,
              ),
              const Gap(12),
              InfoNote(s.apiUploaded),
            ],
          ),
        ),
      );
    },
  );
}

class ApiDeliveryPage extends StatefulWidget {
  const ApiDeliveryPage({super.key, required this.app, required this.id});
  final AppController app;
  final String id;
  @override
  State<ApiDeliveryPage> createState() => _ApiDeliveryPageState();
}

class _ApiDeliveryPageState extends State<ApiDeliveryPage> {
  final _form = GlobalKey<FormState>();
  final _repoUrl = TextEditingController();
  final _commit = TextEditingController();
  final _archiveRef = TextEditingController();
  final _guide = TextEditingController();
  final _tests = TextEditingController();
  final _note = TextEditingController();
  final List<RemoteFile> _files = [];
  String? _sourceId;
  @override
  void dispose() {
    for (final controller in [
      _repoUrl,
      _commit,
      _archiveRef,
      _guide,
      _tests,
      _note,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _refreshFiles() async {
    await apiAction(context, widget.app, () async {
      final fresh = await Future.wait(
        _files.map((f) => remote(widget.app).fileMetadata(f.id)),
      );
      if (mounted) {
        setState(() {
          _files.clear();
          _files.addAll(fresh);
        });
      }
    });
  }

  Future<void> _pick() async {
    final result = await pickAndUpload(context, widget.app);
    if (result != null && mounted) setState(() => _files.add(result));
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final ok = await apiAction(context, widget.app, () async {
      final item = widget.app.repository.detail(widget.id);
      final source = _files.where((f) => f.id == _sourceId).firstOrNull;
      await widget.app.repository.submitDelivery(
        widget.id,
        Delivery(
          version:
              item.deliveries.fold<int>(
                0,
                (n, d) => d.version > n ? d.version : n,
              ) +
              1,
          sourceName: source?.name ?? _repoUrl.text.trim(),
          sourceRef: _sourceId == null ? _commit.text.trim() : '',
          sourceFileId: _sourceId,
          sourceArchiveRef: _sourceId == null ? _archiveRef.text.trim() : null,
          repositoryUrl: _sourceId == null ? _repoUrl.text.trim() : null,
          guideName: _guide.text.trim(),
          testName: _tests.text.trim(),
          note: _note.text.trim(),
          files: _files.where((f) => f.id != _sourceId).toList(),
        ),
      );
    }, success: l10n(context).apiDeliverySubmitted);
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.app,
    builder: (context, _) {
      final s = l10n(context);
      String? required(String? value) =>
          (value ?? '').trim().isEmpty ? s.apiRequired : null;
      return OpcPage(
        title: s.apiDelivery,
        actions: [ApiRefreshButton(app: widget.app, onRefresh: _refreshFiles)],
        bottom: PrimaryButton(
          key: const Key('api-submit-delivery'),
          label: s.apiSubmitDelivery,
          icon: Icons.cloud_upload_outlined,
          onPressed: widget.app.busy ? null : _submit,
        ),
        child: LocalizedForm(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InfoNote(s.apiSourceHelp),
              const Gap(20),
              OpcCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OpcLabeledField(
                      label: s.apiSourceRepo,
                      child: TextFormField(
                        key: const Key('api-source-repository'),
                        controller: _repoUrl,
                        enabled: _sourceId == null,
                        maxLines: null,
                        keyboardType: TextInputType.url,
                        textInputAction: TextInputAction.next,
                        validator: (value) {
                          if (_sourceId != null) return null;
                          final uri = Uri.tryParse(value ?? '');
                          return uri != null &&
                                  uri.scheme == 'https' &&
                                  uri.host.isNotEmpty &&
                                  uri.userInfo.isEmpty &&
                                  !uri.hasFragment
                              ? null
                              : s.errorSource;
                        },
                      ),
                    ),
                    const Gap(16),
                    OpcLabeledField(
                      label: s.apiSourceCommit,
                      child: TextFormField(
                        key: const Key('api-source-commit'),
                        controller: _commit,
                        enabled: _sourceId == null,
                        maxLines: null,
                        validator: (value) =>
                            _sourceId != null ||
                                RegExp(
                                  r'^[a-f0-9]{40}([a-f0-9]{24})?$',
                                ).hasMatch(value ?? '')
                            ? null
                            : s.errorSource,
                      ),
                    ),
                    if (_files.isNotEmpty) ...[
                      const Gap(16),
                      OpcLabeledField(
                        label: s.apiSourceFile,
                        child: DropdownButtonFormField<String>(
                          key: ValueKey(_sourceId),
                          initialValue: _sourceId,
                          isExpanded: true,
                          isDense: false,
                          itemHeight: null,
                          selectedItemBuilder: (_) => [
                            if (_sourceId == null)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                child: Text(s.apiSourceRepo),
                              )
                            else
                              const SizedBox.shrink(),
                            for (final file in _files)
                              if (file.id == _sourceId)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Text(file.name),
                                )
                              else
                                const SizedBox.shrink(),
                          ],
                          items: [
                            DropdownMenuItem(
                              value: null,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                child: Text(s.apiSourceRepo),
                              ),
                            ),
                            for (final f in _files)
                              DropdownMenuItem(
                                value: f.id,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Text(f.name),
                                ),
                              ),
                          ],
                          onChanged: (value) =>
                              setState(() => _sourceId = value),
                        ),
                      ),
                    ],
                    if (_sourceId == null) ...[
                      const Gap(16),
                      OpcLabeledField(
                        label: s.apiSourceArchiveRef,
                        child: TextFormField(
                          key: const Key('api-source-archive-ref'),
                          controller: _archiveRef,
                          minLines: 2,
                          maxLines: null,
                          validator: required,
                        ),
                      ),
                    ],
                    const Gap(20),
                    OpcLabeledField(
                      label: s.apiGuide,
                      child: ApiLengthCounter(
                        controller: _guide,
                        maxLength: 12000,
                        builder: (overLimit) => TextFormField(
                          key: const Key('api-delivery-guide'),
                          decoration: InputDecoration(
                            errorText: overLimit ? '' : null,
                          ),
                          controller: _guide,
                          minLines: 3,
                          maxLines: 8,
                          maxLength: 12000,
                          buildCounter: ApiLengthCounter.inputCounter,
                          validator: required,
                        ),
                      ),
                    ),
                    const Gap(12),
                    OpcLabeledField(
                      label: s.apiTestEvidence,
                      child: ApiLengthCounter(
                        controller: _tests,
                        maxLength: 12000,
                        builder: (overLimit) => TextFormField(
                          key: const Key('api-delivery-tests'),
                          decoration: InputDecoration(
                            errorText: overLimit ? '' : null,
                          ),
                          controller: _tests,
                          minLines: 3,
                          maxLines: 8,
                          maxLength: 12000,
                          buildCounter: ApiLengthCounter.inputCounter,
                          validator: required,
                        ),
                      ),
                    ),
                    const Gap(12),
                    OpcLabeledField(
                      label: s.apiDeliveryNote,
                      child: ApiLengthCounter(
                        controller: _note,
                        maxLength: 12000,
                        builder: (overLimit) => TextFormField(
                          key: const Key('api-delivery-note'),
                          decoration: InputDecoration(
                            errorText: overLimit ? '' : null,
                          ),
                          controller: _note,
                          minLines: 3,
                          maxLines: 8,
                          maxLength: 12000,
                          buildCounter: ApiLengthCounter.inputCounter,
                          validator: required,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Gap(20),
              SectionLabel(s.apiFiles),
              ApiFileList(
                app: widget.app,
                files: _files,
                onRemove: (f) => setState(() {
                  _files.remove(f);
                  if (_sourceId == f.id) _sourceId = null;
                }),
              ),
              PrimaryButton(
                key: const Key('api-file-pick'),
                label: s.apiPickFile,
                secondary: true,
                onPressed: widget.app.busy ? null : _pick,
              ),
              const Gap(12),
              InfoNote(s.apiSafetyNotice),
            ],
          ),
        ),
      );
    },
  );
}
