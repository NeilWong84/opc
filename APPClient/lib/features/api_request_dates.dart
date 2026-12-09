import 'package:flutter/material.dart';

import '../core/widgets.dart';
import '../data/models.dart';
import '../l10n/strings.dart';

/// Date-only customer plans. The same field is used for the final date and milestones.
class ApiRequestDateField extends StatefulWidget {
  const ApiRequestDateField({
    super.key,
    required this.fieldKey,
    required this.label,
    required this.value,
    required this.onChanged,
    this.firstDate,
    this.lastDate,
    this.optional = false,
    this.enabled = true,
    this.pickerKey,
  });
  final String fieldKey;
  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final bool optional;
  final bool enabled;
  final String? pickerKey;
  @override
  State<ApiRequestDateField> createState() => _ApiRequestDateFieldState();
}

class _ApiRequestDateFieldState extends State<ApiRequestDateField> {
  final _display = TextEditingController();
  String? _nextDisplay;
  bool _open = false;
  void _sync() {
    // Controller changes notify Form ancestors. Defer while rebuilding a field
    // after a picked date/locale change so validation runs outside build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final date = parseRequestDate(widget.value);
      final localized = date == null
          ? widget.value
          : MaterialLocalizations.of(context).formatShortDate(date);
      final text = _nextDisplay ?? localized;
      if (_display.text != text) _display.text = text;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(ApiRequestDateField oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _display.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    if (_open || !widget.enabled) return;
    _open = true;
    FocusScope.of(context).unfocus();
    final now = DateTime.now().toUtc().add(const Duration(hours: 9));
    final today = DateTime(now.year, now.month, now.day);
    final maximum = widget.lastDate == null
        ? DateTime(today.year + 100, 12, 31)
        : DateUtils.dateOnly(widget.lastDate!);
    var initial = parseRequestDate(widget.value) ?? today;
    final minimum = widget.firstDate == null
        ? DateTime(
            initial.year < today.year - 100 ? initial.year : today.year - 100,
          )
        : DateUtils.dateOnly(widget.firstDate!);
    try {
      if (minimum.isAfter(maximum)) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text(l10n(context).requestMilestoneOrder)),
        );
        return;
      }
      if (initial.isBefore(minimum)) initial = minimum;
      if (initial.isAfter(maximum)) initial = maximum;
      final date = await showDatePicker(
        context: context,
        helpText: widget.label,
        initialDate: initial,
        currentDate: today,
        firstDate: minimum,
        lastDate: maximum,
        initialEntryMode: DatePickerEntryMode.calendarOnly,
      );
      if (date != null && mounted) widget.onChanged(requestDateValue(date));
    } finally {
      _open = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = l10n(context);
    final prompt = widget.optional
        ? s.requestMilestoneDatePrompt(widget.label)
        : s.apiPickCompletionDate;
    final style = Theme.of(context).textTheme.bodyLarge!;
    Widget actions() => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.optional && widget.value.isNotEmpty)
          IconButton(
            key: Key('${widget.fieldKey}-clear'),
            tooltip: s.requestClearDate,
            onPressed: widget.enabled ? () => widget.onChanged('') : null,
            icon: const Icon(Icons.close),
          ),
        IconButton(
          key: Key(widget.pickerKey ?? '${widget.fieldKey}-pick'),
          tooltip: prompt,
          onPressed: widget.enabled ? _pick : null,
          icon: const Icon(Icons.calendar_month_outlined),
        ),
      ],
    );
    return OpcLabeledField(
      label: widget.label,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final date = parseRequestDate(widget.value);
          final material = MaterialLocalizations.of(context);
          final localized = date == null
              ? widget.value
              : material.formatShortDate(date);
          double width(String text) {
            final painter = TextPainter(
              text: TextSpan(text: text, style: style),
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
              locale: Localizations.localeOf(context),
              maxLines: 1,
            )..layout();
            final result = painter.width;
            painter.dispose();
            return result;
          }

          // First let the date use the full field width, with actions below.
          // Use compact locale formatting only if the date itself still wraps.
          final compact =
              date != null &&
              width(localized) >
                  (constraints.maxWidth - 28).clamp(0, double.infinity);
          final display = compact
              ? material.formatCompactDate(date)
              : localized;
          _nextDisplay = display;
          if (_display.text != display) _sync();
          final actionWidth = widget.optional && widget.value.isNotEmpty
              ? 96
              : 48;
          final inline =
              width(
                    display.isEmpty
                        ? (widget.optional
                              ? s.requestMilestoneOptional
                              : prompt)
                        : display,
                  ) +
                  actionWidth +
                  28 <=
              constraints.maxWidth;
          final field = Semantics(
            value: compact ? localized : null,
            child: TextFormField(
              key: Key(widget.fieldKey),
              controller: _display,
              style: style,
              minLines: 1,
              maxLines: null,
              readOnly: true,
              enabled: widget.enabled,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              onTap: _pick,
              validator: (_) {
                if (widget.optional && widget.value.isEmpty) return null;
                final date = parseRequestDate(widget.value);
                if (date == null) return prompt;
                if ((widget.optional && widget.lastDate == null) ||
                    (widget.firstDate != null &&
                        date.isBefore(DateUtils.dateOnly(widget.firstDate!))) ||
                    (widget.lastDate != null &&
                        date.isAfter(DateUtils.dateOnly(widget.lastDate!)))) {
                  return s.requestMilestoneOrder;
                }
                return null;
              },
              decoration: InputDecoration(
                maintainHintSize: false,
                hintText: widget.optional ? s.requestMilestoneOptional : prompt,
                suffixIcon: inline ? actions() : null,
              ),
            ),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              field,
              if (!inline)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: actions(),
                ),
            ],
          );
        },
      ),
    );
  }
}

class ApiRequestTimeline extends StatelessWidget {
  const ApiRequestTimeline({super.key, required this.schedule});
  final RequestSchedule schedule;
  @override
  Widget build(BuildContext context) {
    final s = l10n(context);
    final entries = [
      ('prototype', s.requestPrototypeDate, schedule.prototypeDate),
      ('first-test', s.requestFirstTestDate, schedule.firstTestDate),
      ('integration', s.requestIntegrationDate, schedule.integrationDate),
      ('launch-test', s.requestLaunchTestDate, schedule.launchTestDate),
      ('completion', s.apiTiming, schedule.completionDate),
    ];
    if (entries.every((entry) => entry.$3 == null)) {
      return const SizedBox.shrink();
    }
    return OpcCard(
      key: const Key('request-milestone-timeline'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionLabel(s.requestTimeline),
          const Gap(8),
          Text(
            s.requestTimelineNotice,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (!schedule.isChronological) ...[
            const Gap(8),
            InfoNote(s.requestMilestoneOrder),
          ],
          const Gap(16),
          for (final entry in entries)
            Padding(
              key: Key('request-timeline-${entry.$1}'),
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 12, top: 2),
                    child: Icon(
                      Icons.radio_button_unchecked,
                      size: 18,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.$2,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          entry.$3 == null
                              ? s.requestDateUnset
                              : MaterialLocalizations.of(
                                  context,
                                ).formatShortDate(entry.$3!),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
