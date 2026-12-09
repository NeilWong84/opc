import 'package:flutter/material.dart';
import '../l10n/strings.dart';
import 'package:flutter/services.dart';
import '../data/models.dart';
import 'app_controller.dart';
import 'theme.dart';

/// Revalidate a submitted form after a language change, retaining all fields.
/// Untouched forms stay untouched; switching language never submits the form.
class LocalizedForm extends Form {
  const LocalizedForm({super.key, required super.child});

  @override
  FormState createState() => _LocalizedFormState();
}

class _LocalizedFormState extends FormState {
  Locale? _locale;
  bool _validated = false;

  @override
  bool validate() {
    _validated = true;
    return super.validate();
  }

  @override
  void reset() {
    _validated = false;
    super.reset();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = Localizations.localeOf(context);
    if (_locale != null && next != _locale && _validated) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _validated) validate();
      });
    }
    _locale = next;
  }
}

class Gap extends StatelessWidget {
  const Gap(this.size, {super.key});
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(height: size, width: size);
}

/// Keep appearance labels intact at the device's chosen text scale.
class ThemeModeSelector extends StatelessWidget {
  const ThemeModeSelector({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final ThemeMode value;
  final ValueChanged<ThemeMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = l10n(context);
    final colors = AppColors.of(context);
    final style = Theme.of(context).textTheme.labelLarge!;
    final options = [
      (
        ThemeMode.system,
        'system',
        s.customerThemeSystem,
        Icons.brightness_auto,
      ),
      (
        ThemeMode.light,
        'light',
        s.customerThemeLight,
        Icons.light_mode_outlined,
      ),
      (ThemeMode.dark, 'dark', s.customerThemeDark, Icons.dark_mode_outlined),
    ];
    const iconSize = 18.0;
    const iconGap = 8.0;
    const horizontalPadding = 8.0;
    const borderWidth = 1.0;
    final widths = [
      for (final option in options)
        (() {
          final painter = TextPainter(
            text: TextSpan(text: option.$3, style: style),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            locale: Localizations.localeOf(context),
            maxLines: 1,
          )..layout();
          final width = painter.width.ceilToDouble();
          painter.dispose();
          return width + iconSize + iconGap + horizontalPadding * 2 + 2;
        })(),
    ];

    Widget optionButton(int index) {
      final option = options[index];
      final selected = value == option.$1;
      return MergeSemantics(
        child: Semantics(
          key: ValueKey('theme-mode-${option.$2}'),
          checked: selected,
          selected: selected,
          inMutuallyExclusiveGroup: true,
          child: TextButton(
            style: TextButton.styleFrom(
              foregroundColor: selected ? colors.primary : colors.text,
              backgroundColor: selected ? colors.soft : Colors.transparent,
              textStyle: style,
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: 10,
              ),
              shape: const RoundedRectangleBorder(),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.standard,
            ),
            onPressed: () {
              if (!selected) onChanged(option.$1);
            },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ExcludeSemantics(
                  child: Icon(
                    selected ? Icons.check : option.$4,
                    size: iconSize,
                  ),
                ),
                const SizedBox(width: iconGap),
                Text(option.$3, style: style, maxLines: 1, softWrap: false),
              ],
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      key: const ValueKey('theme-mode-selector'),
      builder: (context, constraints) {
        final requiredWidth = widths.reduce((a, b) => a + b) + borderWidth * 4;
        final available = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : requiredWidth;
        final horizontal = available >= requiredWidth;
        final extra = horizontal ? (available - requiredWidth) / 3 : 0.0;
        return Semantics(
          container: true,
          label: s.customerAppearance,
          child: Container(
            width: available,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              border: Border.all(color: colors.border, width: borderWidth),
              borderRadius: BorderRadius.circular(horizontal ? 24 : 16),
            ),
            child: horizontal
                ? IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (
                          var index = 0;
                          index < options.length;
                          index++
                        ) ...[
                          if (index > 0)
                            SizedBox(
                              width: borderWidth,
                              child: ColoredBox(color: colors.border),
                            ),
                          SizedBox(
                            width: widths[index] + extra,
                            child: optionButton(index),
                          ),
                        ],
                      ],
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var index = 0; index < options.length; index++) ...[
                        if (index > 0)
                          Divider(height: borderWidth, color: colors.border),
                        optionButton(index),
                      ],
                    ],
                  ),
          ),
        );
      },
    );
  }
}

/// Inputs keep a complete visible label rather than a clipped floating label.
class OpcLabeledField extends StatelessWidget {
  const OpcLabeledField({super.key, required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ExcludeSemantics(
        child: Text(label, style: Theme.of(context).textTheme.titleSmall),
      ),
      const Gap(8),
      Semantics(label: label, child: child),
    ],
  );
}

/// Related actions use complete full-width buttons when a row would be cramped.
class AdaptiveActions extends StatelessWidget {
  const AdaptiveActions({
    super.key,
    required this.children,
    this.minimumWidth = 140,
    this.spacing = 12,
  });
  final List<Widget> children;
  final double minimumWidth;
  final double spacing;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scaledWidth =
          minimumWidth * MediaQuery.textScalerOf(context).scale(14) / 14;
      final horizontal =
          constraints.maxWidth >=
          scaledWidth * children.length + spacing * (children.length - 1);
      if (horizontal) {
        return Row(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) SizedBox(width: spacing),
              Expanded(child: children[i]),
            ],
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(height: spacing),
            children[i],
          ],
        ],
      );
    },
  );
}

class OpcPage extends StatelessWidget {
  const OpcPage({
    super.key,
    required this.title,
    this.subtitle,
    required this.child,
    this.bottom,
    this.navigation,
    this.back = true,
    this.actions,
    this.onRefresh,
  });
  final String title;
  final String? subtitle;
  final Widget child;
  final Widget? bottom;
  final Widget? navigation;
  final bool back;
  final List<Widget>? actions;
  final Future<void> Function()? onRefresh;
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final inlineBottom =
        bottom != null &&
        navigation == null &&
        (MediaQuery.viewInsetsOf(context).bottom > 0 ||
            MediaQuery.sizeOf(context).height < 500 ||
            MediaQuery.textScalerOf(context).scale(14) > 21);
    Widget header(bool stacked) => Padding(
      padding: EdgeInsets.fromLTRB(back ? 8 : 20, 10, 12, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (back)
                IconButton(
                  tooltip: l10n(context).coreBack,
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => Navigator.maybePop(context),
                ),
              if (stacked)
                const Spacer()
              else
                Expanded(
                  child: Text(
                    title,
                    key: const ValueKey('opc-page-title'),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
              ...?actions,
            ],
          ),
          if (stacked) ...[
            const Gap(8),
            Padding(
              padding: EdgeInsetsDirectional.only(start: back ? 12 : 0, end: 8),
              child: Text(
                title,
                key: const ValueKey('opc-page-title'),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
          ],
          if (subtitle != null)
            Padding(
              padding: EdgeInsetsDirectional.only(
                start: stacked ? (back ? 12 : 0) : (back ? 48 : 0),
                end: stacked ? 8 : 0,
              ),
              child: Text(
                subtitle!,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        child,
        if (inlineBottom) ...[const Gap(24), bottom!],
      ],
    );
    Widget scrollView(bool includeHeader, bool stackedHeader) =>
        SingleChildScrollView(
          physics: onRefresh == null
              ? null
              : const AlwaysScrollableScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (includeHeader) header(stackedHeader),
              Padding(
                key: const ValueKey('opc-page-content'),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: content,
              ),
            ],
          ),
        );
    Widget refreshable(Widget scroll) => onRefresh == null
        ? scroll
        : RefreshIndicator(onRefresh: onRefresh!, child: scroll);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: c.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final textWidth =
                  (constraints.maxWidth -
                          (back ? 56 : 20) -
                          12 -
                          (actions?.length ?? 0) * 48)
                      .clamp(1.0, double.infinity);
              (double, int) dimensions(
                String text,
                TextStyle? style,
                double width,
              ) {
                final painter = TextPainter(
                  text: TextSpan(
                    text: text,
                    style: MediaQuery.boldTextOf(context)
                        ? style?.copyWith(fontWeight: FontWeight.bold)
                        : style,
                  ),
                  textDirection: Directionality.of(context),
                  textScaler: MediaQuery.textScalerOf(context),
                  locale: Localizations.localeOf(context),
                )..layout(maxWidth: width);
                final result = (
                  painter.height,
                  painter.computeLineMetrics().length,
                );
                painter.dispose();
                return result;
              }

              final theme = Theme.of(context).textTheme;
              final inlineTitle = dimensions(
                title,
                theme.headlineSmall,
                textWidth,
              );
              final fullTitleWidth = (constraints.maxWidth - 40).clamp(
                1.0,
                double.infinity,
              );
              final fullTitle = dimensions(
                title,
                theme.headlineSmall,
                fullTitleWidth,
              );
              final hasControls = back || actions?.isNotEmpty == true;
              final stackedHeader =
                  hasControls && fullTitle.$2 < inlineTitle.$2;
              final titleHeight = stackedHeader ? fullTitle.$1 : inlineTitle.$1;
              final headerHeight =
                  28 +
                  (stackedHeader ? 56 : 0) +
                  (titleHeight < 48 && hasControls && !stackedHeader
                      ? 48
                      : titleHeight) +
                  (subtitle == null
                      ? 0
                      : dimensions(
                          subtitle!,
                          theme.bodySmall,
                          stackedHeader
                              ? fullTitleWidth
                              : (constraints.maxWidth - (back ? 56 : 20) - 12)
                                    .clamp(1.0, double.infinity),
                        ).$1);
              final includeHeader =
                  constraints.maxHeight < 420 ||
                  headerHeight > constraints.maxHeight * .4;
              return Column(
                children: [
                  if (!includeHeader) header(stackedHeader),
                  Expanded(
                    key: const ValueKey('opc-page-scroll'),
                    child: refreshable(
                      scrollView(includeHeader, stackedHeader),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        bottomNavigationBar:
            inlineBottom || (bottom == null && navigation == null)
            ? null
            : Container(
                decoration: BoxDecoration(
                  color: c.footer,
                  border: Border(top: BorderSide(color: c.border)),
                ),
                child: SafeArea(
                  top: false,
                  child:
                      navigation ??
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
                        child: bottom,
                      ),
                ),
              ),
      ),
    );
  }
}

/// Refreshes protected reads and turns expected access failures into a page.
/// Unexpected programming errors are deliberately not swallowed here.
class RepositoryPageGuard extends StatelessWidget {
  const RepositoryPageGuard({
    super.key,
    required this.app,
    required this.title,
    required this.builder,
  });

  final AppController app;
  final String title;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: app,
    builder: (context, _) {
      try {
        return builder(context);
      } on RepositoryException catch (error) {
        return RepositoryUnavailablePage(
          app: app,
          title: title,
          message: repositoryError(context, error),
        );
      }
    },
  );
}

class RepositoryUnavailablePage extends StatelessWidget {
  const RepositoryUnavailablePage({
    super.key,
    required this.app,
    required this.title,
    required this.message,
  });

  final AppController app;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final canGoBack = Navigator.of(context).canPop();
    return OpcPage(
      title: title,
      back: canGoBack,
      bottom: canGoBack
          ? null
          : PrimaryButton(
              label: l10n(context).coreBackLogin,
              secondary: true,
              onPressed: app.busy
                  ? null
                  : () => performAction(context, app, app.repository.logout),
            ),
      child: InfoNote(message, warning: true),
    );
  }
}

class OpcCard extends StatelessWidget {
  const OpcCard({
    super.key,
    required this.child,
    this.color,
    this.padding,
    this.onTap,
  });
  final Widget child;
  final Color? color;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Material(
      color: color ?? c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: color == null
              ? c.border.withValues(alpha: .65)
              : Colors.transparent,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: padding ?? const EdgeInsets.all(16),
          child: child,
        ),
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill(this.text, {super.key, this.warning = false});
  final String text;
  final bool warning;
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: warning ? c.warningSoft : c.soft,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          height: 1.5,
          fontWeight: FontWeight.w600,
          color: warning ? c.warning : c.primary,
        ),
      ),
    );
  }
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.secondary = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool secondary;
  @override
  Widget build(BuildContext context) {
    final content = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 7)],
        Flexible(child: Text(label, textAlign: TextAlign.center)),
      ],
    );
    return SizedBox(
      width: double.infinity,
      child: secondary
          ? OutlinedButton(onPressed: onPressed, child: content)
          : FilledButton(onPressed: onPressed, child: content),
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});
  final String text;
  final String? trailing;
  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 16,
    runSpacing: 6,
    children: [
      Text(text, style: Theme.of(context).textTheme.titleMedium),
      if (trailing != null)
        Text(trailing!, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

class InfoNote extends StatelessWidget {
  const InfoNote(
    this.text, {
    super.key,
    this.icon = Icons.info_outline,
    this.warning = false,
  });
  final String text;
  final IconData icon;
  final bool warning;
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Icon(
          icon,
          size: 15,
          color: warning
              ? AppColors.of(context).warning
              : AppColors.of(context).primary,
        ),
      ),
      const SizedBox(width: 8),
      Expanded(child: Text(text, style: Theme.of(context).textTheme.bodySmall)),
    ],
  );
}

Future<bool> performAction(
  BuildContext context,
  AppController app,
  Future<void> Function() action, {
  String? success,
}) async {
  if (app.busy) return false;
  try {
    await app.run(action);
    if (context.mounted && success != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(success)));
    }
    return true;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is RepositoryException
                ? repositoryError(context, e)
                : l10n(context).coreActionFailed,
          ),
        ),
      );
    }
    return false;
  }
}

String statusLabel(BuildContext context, WorkStatus status) => switch (status) {
  WorkStatus.needsInfo => l10n(context).coreNeedsInfo,
  WorkStatus.reviewing => l10n(context).coreReviewing,
  WorkStatus.published => l10n(context).corePublished,
  WorkStatus.developing => l10n(context).coreDeveloping,
  WorkStatus.internalReview => l10n(context).coreInternalReview,
  WorkStatus.awaitingAcceptance => l10n(context).coreAwaitingAcceptance,
  WorkStatus.revision => l10n(context).coreRevision,
  WorkStatus.completed => l10n(context).coreCompleted,
};

Future<void> showDetailSheet(BuildContext context, String title, String body) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              const Gap(16),
              Text(body),
              const Gap(24),
              PrimaryButton(
                label: l10n(context).coreClose,
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ),
    );
