import 'package:flutter/material.dart';
import 'package:openkey/src/core/l10n/l10n.dart';

enum AppFonts {
  defaultFont('default'),
  arabic('NotoKufiArabic'),
  developer('Inconsolata'),
  technical('RobotoMono'),
  standard('OpenSans'),

  /// Google's next-gen brand typeface for Material 3 Expressive.
  googleSansFlex('GoogleSansFlex'),

  /// Material Design variable font — weight, width, optical size.
  robotoFlex('RobotoFlex'),

  /// Soft geometric companion often used with Material You.
  figtree('Figtree'),

  /// Rounded, approachable geometric sans for a friendly modern tone.
  nunito('Nunito');

  final String assetName;
  const AppFonts(this.assetName);

  /// Package that declares the shared font families in its `pubspec.yaml`.
  static const String packageName = 'openkey';

  /// Family names for a font declared by this package, in lookup order.
  ///
  /// When the package is consumed as a dependency (for example the official
  /// OpenKey_app overlay), Flutter registers its fonts under
  /// `packages/openkey/<family>`. When this package is built directly as the
  /// root app, Flutter registers the bare `<family>` name. Passing both lets
  /// the engine use whichever one exists.
  static List<String> familyCandidates(String family) => [
    'packages/$packageName/$family',
    family,
  ];

  static AppFonts fromIndex(int? index) {
    if (index == null || index < 0 || index >= values.length) {
      return AppFonts.defaultFont;
    }
    return values[index];
  }

  String title(AppLocalizations s) => switch (this) {
    AppFonts.defaultFont => s.defaultFont,
    AppFonts.arabic => s.arabicFont,
    AppFonts.developer => s.developerFont,
    AppFonts.technical => s.technicalFont,
    AppFonts.standard => s.standardFont,
    AppFonts.googleSansFlex => s.googleSansFlexFont,
    AppFonts.robotoFlex => s.robotoFlexFont,
    AppFonts.figtree => s.figtreeFont,
    AppFonts.nunito => s.nunitoFont,
  };

  String subtitle(AppLocalizations s) => switch (this) {
    AppFonts.defaultFont => s.defaultFontDes,
    AppFonts.arabic => s.arabicFontDes,
    AppFonts.developer => s.developerFontDes,
    AppFonts.technical => s.technicalFontDes,
    AppFonts.standard => s.standardFontDes,
    AppFonts.googleSansFlex => s.googleSansFlexFontDes,
    AppFonts.robotoFlex => s.robotoFlexFontDes,
    AppFonts.figtree => s.figtreeFontDes,
    AppFonts.nunito => s.nunitoFontDes,
  };

  /// Resolves the effective font family candidates for [locale].
  ///
  /// The first entry is the primary `fontFamily`; the remaining entries are
  /// `fontFamilyFallback`. Returns `null` when the platform default font
  /// should be used. Default font uses Noto Kufi for Arabic locales.
  List<String>? resolveFamilies(Locale locale) {
    final family = switch (this) {
      AppFonts.defaultFont =>
        locale.languageCode == 'ar' ? 'NotoKufiArabic' : null,
      _ => assetName,
    };
    if (family == null) return null;
    return familyCandidates(family);
  }

  /// Family candidates used to preview this font in pickers, or `null` for
  /// the default theme font.
  List<String>? get previewFamilies =>
      this == AppFonts.defaultFont ? null : familyCandidates(assetName);
}
