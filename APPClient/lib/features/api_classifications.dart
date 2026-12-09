import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../l10n/strings.dart';
import 'api_workspace.dart';

/// Both filters and intake use the server's bilingual dictionary and stable codes.
class ApiClassificationFields extends StatefulWidget {
  const ApiClassificationFields({
    super.key,
    required this.app,
    this.platformCode,
    this.developmentTypeCode,
    required this.onPlatformChanged,
    required this.onTypeChanged,
    this.filter = false,
    this.enabled = true,
  });
  final AppController app;
  final String? platformCode;
  final String? developmentTypeCode;
  final ValueChanged<String?> onPlatformChanged;
  final ValueChanged<String?> onTypeChanged;
  final bool filter;
  final bool enabled;
  @override
  State<ApiClassificationFields> createState() =>
      _ApiClassificationFieldsState();
}

class _ApiClassificationFieldsState extends State<ApiClassificationFields> {
  late Future<RequestClassifications> _catalog = remote(
    widget.app,
  ).requestClassifications();
  @override
  Widget build(BuildContext context) => FutureBuilder<RequestClassifications>(
    future: _catalog,
    builder: (context, snapshot) {
      final s = l10n(context);
      if (snapshot.hasError) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InfoNote(apiError(context, snapshot.error!), warning: true),
            TextButton(
              onPressed: () => setState(
                () => _catalog = remote(widget.app).requestClassifications(),
              ),
              child: Text(s.apiRetry),
            ),
          ],
        );
      }
      if (!snapshot.hasData) return const LinearProgressIndicator();
      final data = snapshot.data!;
      final language = Localizations.localeOf(context).languageCode;
      Widget field(
        String key,
        String label,
        String? value,
        List<RequestClassification> options,
        ValueChanged<String?> changed,
      ) {
        final values = options
            .where((o) => widget.filter || o.enabled || o.code == value)
            .toList();
        final placeholder = widget.filter
            ? s.classificationAll
            : s.classificationUnclassified;
        final choices = <(String?, String, bool)>[
          (null, placeholder, true),
          if (widget.filter)
            ('unclassified', s.classificationUnclassified, true),
          for (final option in values)
            (
              option.code,
              option.label(language),
              widget.filter || option.enabled,
            ),
        ];
        return OpcLabeledField(
          label: label,
          child: DropdownButtonFormField<String>(
            key: ValueKey('$key-${value ?? "all"}'),
            initialValue: value,
            isExpanded: true,
            isDense: false,
            itemHeight: null,
            hint: Text(placeholder),
            selectedItemBuilder: (_) => [
              for (final choice in choices)
                if (choice.$1 == value)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(choice.$2),
                  )
                else
                  const SizedBox.shrink(),
            ],
            items: [
              for (final choice in choices)
                DropdownMenuItem(
                  value: choice.$1,
                  enabled: choice.$3,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(choice.$2),
                  ),
                ),
            ],
            onChanged: widget.app.busy || !widget.enabled ? null : changed,
          ),
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          field(
            'classification-platform',
            s.classificationPlatform,
            widget.platformCode,
            data.platforms,
            widget.onPlatformChanged,
          ),
          const Gap(12),
          field(
            'classification-type',
            s.classificationType,
            widget.developmentTypeCode,
            data.developmentTypes,
            widget.onTypeChanged,
          ),
          if (!widget.filter) ...[
            const Gap(8),
            Text(
              s.classificationOptional,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      );
    },
  );
}
