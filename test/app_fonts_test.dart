import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openkey/src/core/theme/app_fonts.dart';
import 'package:openkey/src/core/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('default font resolves by locale', () {
    expect(AppFonts.defaultFont.resolveFamilies(const Locale('en')), isNull);
    expect(AppFonts.defaultFont.resolveFamilies(const Locale('ar')), [
      'packages/openkey/NotoKufiArabic',
      'NotoKufiArabic',
    ]);
  });

  test('selected fonts expose package and root family names', () {
    for (final font in AppFonts.values.where(
      (font) => font != AppFonts.defaultFont,
    )) {
      final families = font.resolveFamilies(const Locale('en'));
      expect(families, ['packages/openkey/${font.assetName}', font.assetName]);
      expect(font.previewFamilies, families);
    }
    expect(AppFonts.defaultFont.previewFamilies, isNull);
  });

  test('theme applies resolved primary family and fallback', () {
    final families = AppFonts.nunito.resolveFamilies(const Locale('en'));
    final theme = AppTheme.build(
      colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
      fontFamilies: families,
    );

    expect(theme.textTheme.bodyMedium?.fontFamily, 'packages/openkey/Nunito');
    expect(theme.textTheme.bodyMedium?.fontFamilyFallback, ['Nunito']);
    expect(
      theme.appBarTheme.titleTextStyle?.fontFamily,
      'packages/openkey/Nunito',
    );
    expect(theme.appBarTheme.titleTextStyle?.fontFamilyFallback, ['Nunito']);
  });

  test('resolved families exist in the bundled FontManifest', () async {
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json'))
            as List<dynamic>;
    final bundledFamilies = {
      for (final entry in manifest.cast<Map<String, dynamic>>())
        entry['family'] as String,
    };

    for (final font in AppFonts.values) {
      for (final locale in const [Locale('en'), Locale('ar')]) {
        final resolved = font.resolveFamilies(locale);
        if (resolved == null) continue;
        expect(
          resolved.any(bundledFamilies.contains),
          isTrue,
          reason: '${font.name} ($locale) is not bundled: $resolved',
        );
      }
    }
  });
}
