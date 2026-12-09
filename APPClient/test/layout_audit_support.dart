import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Opt-in device fonts for local visual/geometry audits. Default tests remain
/// portable; device fonts are never bundled into the app or repository.
final auditFontPath = Platform.environment['OPC_AUDIT_FONT'];
final auditLatinFontPath = Platform.environment['OPC_AUDIT_LATIN_FONT'];
bool get hasAuditFont => auditFontPath?.isNotEmpty == true;

Future<void> loadLayoutAuditFonts() async {
  Future<void> load(String family, String path) async {
    final loader = FontLoader(family);
    loader.addFont(
      Future.value(ByteData.sublistView(File(path).readAsBytesSync())),
    );
    await loader.load();
  }

  if (hasAuditFont) await load('AuditCJK', auditFontPath!);
  if (auditLatinFontPath?.isNotEmpty == true) {
    await load('AuditLatin', auditLatinFontPath!);
  }
  final iconsPath = Platform.environment['OPC_AUDIT_ICON_FONT'];
  if (iconsPath?.isNotEmpty == true) await load('MaterialIcons', iconsPath!);
}

ThemeData layoutAuditTheme(ThemeData base) {
  if (!hasAuditFont) return base;
  final family = auditLatinFontPath?.isNotEmpty == true
      ? 'AuditLatin'
      : 'AuditCJK';
  const fallback = ['AuditCJK'];
  TextStyle style(TextStyle source) =>
      source.copyWith(fontFamily: family, fontFamilyFallback: fallback);
  ButtonStyle? buttonStyle(ButtonStyle? source) => source?.copyWith(
    textStyle: source.textStyle == null
        ? null
        : WidgetStateProperty.resolveWith((states) {
            final resolved = source.textStyle!.resolve(states);
            return resolved == null ? null : style(resolved);
          }),
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(
      fontFamily: family,
      fontFamilyFallback: fallback,
    ),
    primaryTextTheme: base.primaryTextTheme.apply(
      fontFamily: family,
      fontFamilyFallback: fallback,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: buttonStyle(base.filledButtonTheme.style),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: buttonStyle(base.outlinedButtonTheme.style),
    ),
    textButtonTheme: TextButtonThemeData(
      style: buttonStyle(base.textButtonTheme.style),
    ),
  );
}
