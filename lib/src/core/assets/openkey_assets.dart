/// Shared OpenKey assets live in this package.
///
/// Both the community app and the official overlay load them through the
/// `packages/openkey/` prefix, which Flutter exposes for the root package and
/// for path dependents.
class OpenKeyAssets {
  OpenKeyAssets._();

  static const package = 'openkey';

  /// Resolves a package asset such as `assets/brands/github.svg`.
  static String shared(String assetPath) => 'packages/$package/$assetPath';

  static String get brandCatalog => shared('assets/brands_icons_list.json');

  static String brandSvg(String fileName, {bool fromApp = false}) {
    if (fromApp) return 'assets/brands/$fileName';
    return shared('assets/brands/$fileName');
  }

  static String get companyLogo => shared('assets/icon/company_logo.svg');

  static String get nativeHostScript =>
      shared('assets/native/openkey_native_host.py.txt');
}
