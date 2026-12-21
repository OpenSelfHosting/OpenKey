import 'package:expressive_ui_kit/expressive_ui_kit.dart';
import 'package:flutter/material.dart';
import 'package:openkey/src/core/app_contact.dart';
import 'package:openkey/src/core/l10n/l10n.dart';

/// Points community-edition users at the official OpenKey client.
abstract final class OfficialAppPrompt {
  static const downloadUrl = 'https://openkey.openselfhosting.com/guide/download';

  static Future<void> show(
    BuildContext context, {
    required String title,
    required String body,
  }) {
    return showMEDialog<void>(
      context: context,
      builder: (dialogContext) {
        final s = dialogContext.s;
        return MEDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            MEButton(
              variant: MEButtonVariant.text,
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(s.ok),
            ),
            MEButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                AppContact.openUrl(downloadUrl);
              },
              child: Text(s.getOfficialApp),
            ),
          ],
        );
      },
    );
  }

  static Future<void> showProFeature(BuildContext context) {
    final s = context.s;
    return show(
      context,
      title: s.premiumFeatureTitle,
      body: s.officialAppProBody,
    );
  }
}
