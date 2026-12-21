import 'dart:async';

import 'package:expressive_ui_kit/expressive_ui_kit.dart';
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:openkey/src/core/services/attachment_service.dart';
import 'package:openkey/src/core/widgets/official_app_prompt.dart';
import 'package:openkey/src/features/import/data/export_service.dart';
import 'package:openkey/src/features/settings/data/services/backup_restore_service.dart';
import 'package:openkey/src/features/settings/presentation/widgets/settings_icon.dart';
import 'package:openkey/src/features/vault/domain/entities/vault_entry.dart';
import 'package:openkey/src/core/app_contact.dart';
import 'package:openkey/src/core/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A limit the community client enforces. The official app may lift it for Pro.
enum OpenKeyQuota { entries, collections, wallets, secrets, cryptoWallets }

/// One row on the first-run setup chooser.
class OpenKeySetupChoice {
  const OpenKeySetupChoice({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.route,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final String route;
}

/// Optional product behavior layered on the shared OpenKey library.
///
/// The community app keeps [OpenKeyProduct.current] as this default: free-tier
/// limits, no Nearby/IAP, and stub export/backup/attachment services. The
/// official client replaces [current] with `ProOpenKeyProduct` before
/// [bootstrapOpenKey].
class OpenKeyProduct {
  static OpenKeyProduct current = const OpenKeyProduct();

  const OpenKeyProduct();

  /// Encrypted `.okbak` backup and restore. Official app only.
  bool get hasEncryptedBackup => false;

  /// Store / trial / LAN Pro entitlement without a [BuildContext].
  ///
  /// Used by the desktop native-messaging bridge so the browser extension can
  /// gate sharing. Community builds report false.
  bool get hasProEntitlement => false;

  static const int freeEntryLimit = 50;
  static const int freeFolderLimit = 3;

  /// Community registers no-op export/backup/attachment services.
  Future<void> registerServices(GetIt registry) async {
    registry.registerLazySingleton(
      () => AttachmentService(registry(), registry(), registry(), registry()),
    );
    registry.registerLazySingleton(() => ExportService(registry(), registry()));
    registry.registerLazySingleton(
      () => BackupRestoreService(
        databaseManager: registry(),
        session: registry(),
        metadata: registry(),
        crypto: registry(),
        preferences: registry<SharedPreferences>(),
      ),
    );
  }

  /// Runs after dependency injection, before the widget tree.
  Future<void> afterStartup() async {}

  List<Widget> extraBlocProviders() => const [];

  List<LocalizationsDelegate<dynamic>> get extraLocalizationDelegates =>
      const [];

  void onSettingsBuilt(BuildContext context) {
    if (!context.mounted) return;
  }

  Widget wrapOuter(Widget child) => child;

  Widget wrapInner(Widget child) => child;

  /// Server account id changed, including clearing it.
  void onServerUserChanged(String? serverUserId) {}

  Future<void> onCredentialsApplied({
    required String email,
    required String masterPassword,
  }) async {}

  /// Active account was removed or the vault was cleared.
  Future<void> onAccountScopeChanged() async {}

  Future<void> onAccountDeleted(String accountId) async {}

  Future<void> onAccountRehydrated() async {}

  void resumeAfterUnlock() {}

  Future<void> pauseForLock() async {}

  void onSyncIfConnected() {}

  /// A brand-new local vault was created. The public app does nothing.
  Future<void> onVaultCreated() async {}

  /// A vault was restored from the server or a backup file.
  Future<void> onVaultRestored({
    required String? email,
    required String masterPassword,
  }) async {}

  /// Route to open when setup reaches an unlocked vault. Null opens the vault.
  Future<String?> routeAfterSetupUnlock(
    BuildContext context, {
    required bool offerPostVaultSheet,
  }) async => null;

  Future<void> afterSetupNavigated(
    BuildContext context, {
    required bool offerPostVaultSheet,
  }) async {}

  List<OpenKeySetupChoice> extraSetupChoices(BuildContext context) => const [];

  /// First-run chooser subtitle. The official app mentions Nearby copy.
  String setupChooserSubtitle(BuildContext context) =>
      context.s.setupChooserSubtitle;

  /// Extra brand SVG filenames bundled by the overlay app, not this package.
  Set<String> get extraBrandIconFiles => const {};

  /// Optional overlay catalog JSON with `{name, path}` brand entries.
  String? get extraBrandCatalogAsset => null;

  List<RouteBase> extraSetupRoutes() => const [];

  List<RouteBase> extraSettingsRoutes() => const [];

  /// When the session is unlocked on an auth route, open this path instead of
  /// the vault. Null keeps the vault redirect.
  String? redirectInsteadOfVault() => null;

  /// Return false to cancel creating another [quota] item.
  bool allowQuota(BuildContext context, OpenKeyQuota quota, int usage) {
    final limit = switch (quota) {
      OpenKeyQuota.entries => freeEntryLimit,
      OpenKeyQuota.collections ||
      OpenKeyQuota.wallets ||
      OpenKeyQuota.secrets ||
      OpenKeyQuota.cryptoWallets => freeFolderLimit,
    };
    if (usage < limit) return true;
    final s = context.s;
    final title = switch (quota) {
      OpenKeyQuota.entries => s.limitEntriesTitle,
      OpenKeyQuota.collections => s.limitCollectionsTitle,
      OpenKeyQuota.wallets => s.limitWalletsTitle,
      OpenKeyQuota.cryptoWallets => s.limitCryptoWalletsTitle,
      OpenKeyQuota.secrets => s.limitSecretsTitle,
    };
    unawaited(
      OfficialAppPrompt.show(
        context,
        title: title,
        body: s.officialAppLimitBody,
      ),
    );
    return false;
  }

  /// Features that stay behind Pro / the official app.
  ///
  /// Trash is a core vault action. The community client still points export
  /// and attachments at the official app when those implementations are missing.
  bool requiresPro(String feature) {
    return switch (feature) {
      'trash' => false,
      _ => true,
    };
  }

  /// Return false to cancel a premium-only action such as export or attachments.
  bool allowPro(BuildContext context, String feature) {
    if (!requiresPro(feature)) return true;
    unawaited(OfficialAppPrompt.showProFeature(context));
    return false;
  }

  Widget? premiumBadge(BuildContext context, {String? feature}) => null;

  /// Called after a successful system autofill save. Official app may use this
  /// to offer a Pro trial once the vault is useful.
  Future<void> onAutofillSaved() async {}

  List<Widget> passwordDetailActions(BuildContext context, VaultEntry entry) =>
      const [];

  List<Widget Function(ItemPosition position)> extraAccountSettings(
    BuildContext context,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final s = context.s;
    return [
      (pos) => ActionItem(
        title: s.communityEdition,
        subtitle: Text(
          s.officialAppProBody,
          style: textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
        maxSubtitleLines: 3,
        icon: SettingsIcon(
          Icons.workspace_premium_rounded,
          backgroundColor: scheme.tertiaryContainer,
          foregroundColor: scheme.onTertiaryContainer,
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        itemPosition: pos,
        onTap: () => AppContact.openUrl(OfficialAppPrompt.downloadUrl),
      ),
    ];
  }

  List<Widget Function(ItemPosition position)> extraToolSettings(
    BuildContext context,
  ) => const [];

  List<Widget> extraSettingsSlivers(BuildContext context) => const [];

  List<Widget> extraAppearanceItems(BuildContext context) => const [];

  List<MEAccordionItem> extraFaqItems(BuildContext context) => const [];
}
