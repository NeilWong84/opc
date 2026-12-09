import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opc_app/core/theme.dart';
import 'package:opc_app/core/widgets.dart';
import 'package:opc_app/l10n/app_localizations.dart';
import 'package:opc_app/l10n/app_localizations_ja.dart';

class _LongJapanese extends AppLocalizationsJa {
  @override
  String get customerThemeSystem => 'システム設定';
}

class _LongJapaneseDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _LongJapaneseDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'ja';

  @override
  Future<AppLocalizations> load(Locale locale) async => _LongJapanese();

  @override
  bool shouldReload(_LongJapaneseDelegate old) => false;
}

const _modes = [ThemeMode.system, ThemeMode.light, ThemeMode.dark];

Finder _option(ThemeMode mode) => find.byKey(Key('theme-mode-${mode.name}'));

Map<ThemeMode, String> _labels(String language, {bool longJapanese = false}) {
  final strings = longJapanese
      ? _LongJapanese()
      : lookupAppLocalizations(Locale(language));
  return {
    ThemeMode.system: strings.customerThemeSystem,
    ThemeMode.light: strings.customerThemeLight,
    ThemeMode.dark: strings.customerThemeDark,
  };
}

void _resetViewport(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

Future<void> _pumpSelector(
  WidgetTester tester, {
  required double width,
  required double scale,
  required String language,
  required Brightness brightness,
  bool longJapanese = false,
  ValueChanged<ThemeMode>? onChanged,
}) async {
  tester.view.physicalSize = Size(width, 900);
  var selected = ThemeMode.system;
  await tester.pumpWidget(
    MaterialApp(
      locale: Locale(language),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: [
        if (longJapanese) const _LongJapaneseDelegate(),
        ...AppLocalizations.localizationsDelegates,
      ],
      theme: opcTheme(brightness),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(
        body: Padding(
          // Match the page's 20px inset plus the card's 16px inset.
          padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 20),
          child: Align(
            alignment: Alignment.topCenter,
            child: StatefulBuilder(
              builder: (context, setState) => ThemeModeSelector(
                value: selected,
                onChanged: (value) {
                  setState(() => selected = value);
                  onChanged?.call(value);
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _richLabel(ThemeMode mode, String label) => find.descendant(
  of: _option(mode),
  matching: find.byWidgetPredicate(
    (widget) => widget is RichText && widget.text.toPlainText() == label,
  ),
);

Map<ThemeMode, double> _fontSizes(
  WidgetTester tester,
  Map<ThemeMode, String> labels,
) => {
  for (final mode in _modes)
    mode: tester
        .renderObject<RenderParagraph>(_richLabel(mode, labels[mode]!))
        .text
        .style!
        .fontSize!,
};

void _expectCompleteLabels(
  WidgetTester tester, {
  required Map<ThemeMode, String> labels,
  required double scale,
  required Map<ThemeMode, double> originalFontSizes,
}) {
  final selector = find.byKey(const Key('theme-mode-selector'));
  expect(selector, findsOneWidget);
  final selectorRect = tester.getRect(selector);
  for (final mode in _modes) {
    final option = _option(mode);
    final label = labels[mode]!;
    expect(option, findsOneWidget);
    final richText = _richLabel(mode, label);
    expect(richText, findsOneWidget);
    expect(
      find.ancestor(of: richText, matching: find.byType(FittedBox)),
      findsNothing,
    );
    final paragraph = tester.renderObject<RenderParagraph>(richText);
    final optionRect = tester.getRect(option);
    final textRect = tester.getRect(richText);
    expect(paragraph.overflow, isNot(TextOverflow.ellipsis), reason: label);
    expect(paragraph.text.style!.fontSize, originalFontSizes[mode]);
    expect(paragraph.textScaler.scale(10), closeTo(scale * 10, 0.001));
    expect(
      paragraph.getMaxIntrinsicWidth(double.infinity),
      lessThanOrEqualTo(paragraph.size.width + 0.01),
      reason: '$label must fit in full, even if maxLines hides overflow',
    );
    final painter = TextPainter(
      text: paragraph.text,
      textDirection: paragraph.textDirection,
      textScaler: paragraph.textScaler,
      locale: paragraph.locale,
      strutStyle: paragraph.strutStyle,
      textWidthBasis: paragraph.textWidthBasis,
      textHeightBehavior: paragraph.textHeightBehavior,
    )..layout(maxWidth: paragraph.size.width);
    expect(painter.computeLineMetrics(), hasLength(1), reason: label);
    expect(painter.didExceedMaxLines, isFalse);
    painter.dispose();
    expect(textRect.width, closeTo(paragraph.size.width, 0.01));
    expect(optionRect.left, greaterThanOrEqualTo(selectorRect.left - 0.01));
    expect(optionRect.right, lessThanOrEqualTo(selectorRect.right + 0.01));
    expect(textRect.left, greaterThanOrEqualTo(optionRect.left - 0.01));
    expect(textRect.right, lessThanOrEqualTo(optionRect.right + 0.01));
    expect(textRect.top, greaterThanOrEqualTo(optionRect.top - 0.01));
    expect(textRect.bottom, lessThanOrEqualTo(optionRect.bottom + 0.01));
  }
  expect(tester.takeException(), isNull);
}

void _expectUniformLayout(WidgetTester tester, {bool? horizontal}) {
  final rects = _modes.map((mode) => tester.getRect(_option(mode))).toList();
  final sameRow =
      (rects[0].center.dy - rects[1].center.dy).abs() < 0.01 &&
      (rects[1].center.dy - rects[2].center.dy).abs() < 0.01;
  final sameColumn =
      ((rects[0].center.dx - rects[1].center.dx).abs() < 0.01 &&
          (rects[1].center.dx - rects[2].center.dx).abs() < 0.01) ||
      ((rects[0].left - rects[1].left).abs() < 0.01 &&
          (rects[1].left - rects[2].left).abs() < 0.01);
  expect(sameRow || sameColumn, isTrue, reason: 'No mixed two-plus-one layout');
  if (horizontal != null) expect(sameRow, horizontal);
  for (var index = 0; index < rects.length - 1; index++) {
    if (sameRow) {
      expect(
        rects[index].right,
        lessThanOrEqualTo(rects[index + 1].left + 0.01),
      );
    } else {
      expect(
        rects[index].bottom,
        lessThanOrEqualTo(rects[index + 1].top + 0.01),
      );
    }
  }
}

void main() {
  for (final language in ['zh', 'ja']) {
    for (final brightness in Brightness.values) {
      testWidgets(
        '$language ${brightness.name} preserves complete labels at phone widths and text scales',
        (tester) async {
          _resetViewport(tester);
          final longJapanese = language == 'ja';
          final labels = _labels(language, longJapanese: longJapanese);
          await _pumpSelector(
            tester,
            width: 1000,
            scale: 1,
            language: language,
            brightness: brightness,
            longJapanese: longJapanese,
          );
          final originalFontSizes = _fontSizes(tester, labels);
          for (final width in [320.0, 360.0, 411.0]) {
            for (final scale in [1.0, 1.4, 2.0]) {
              await _pumpSelector(
                tester,
                width: width,
                scale: scale,
                language: language,
                brightness: brightness,
                longJapanese: longJapanese,
              );
              _expectCompleteLabels(
                tester,
                labels: labels,
                scale: scale,
                originalFontSizes: originalFontSizes,
              );
              _expectUniformLayout(tester);
            }
          }
        },
      );
    }

    testWidgets('$language switches the whole group from row to column', (
      tester,
    ) async {
      _resetViewport(tester);
      final longJapanese = language == 'ja';
      await _pumpSelector(
        tester,
        width: 1000,
        scale: 2,
        language: language,
        brightness: Brightness.light,
        longJapanese: longJapanese,
      );
      _expectUniformLayout(tester, horizontal: true);
      await _pumpSelector(
        tester,
        width: 320,
        scale: 2,
        language: language,
        brightness: Brightness.light,
        longJapanese: longJapanese,
      );
      _expectUniformLayout(tester, horizontal: false);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$language taps update the accessible selected option', (
      tester,
    ) async {
      _resetViewport(tester);
      final semantics = tester.ensureSemantics();
      try {
        final labels = _labels(language);
        final changed = <ThemeMode>[];
        await _pumpSelector(
          tester,
          width: 320,
          scale: 2,
          language: language,
          brightness: Brightness.dark,
          onChanged: changed.add,
        );
        void expectSelection(ThemeMode selected) {
          for (final mode in _modes) {
            final data = tester.getSemantics(_option(mode)).getSemanticsData();
            expect(data.label, contains(labels[mode]!));
            expect(data.flagsCollection.isButton, isTrue);
            expect(data.flagsCollection.isSelected, mode == selected);
            if (mode != selected) {
              expect(data.hasAction(SemanticsAction.tap), isTrue);
            }
          }
        }

        expectSelection(ThemeMode.system);
        for (final selected in [
          ThemeMode.dark,
          ThemeMode.light,
          ThemeMode.system,
        ]) {
          await tester.tap(_option(selected));
          await tester.pumpAndSettle();
          expectSelection(selected);
        }
        expect(changed, [ThemeMode.dark, ThemeMode.light, ThemeMode.system]);
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    });
  }
}
