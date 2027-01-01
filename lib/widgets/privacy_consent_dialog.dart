import 'package:flutter/material.dart';

import 'package:pfm/l10n/app_localizations.dart';
import 'package:pfm/pages/legal/legal_document_page.dart';
import 'package:pfm/utils/legal_links.dart';

/// Shows the first-launch privacy consent dialog.
///
/// Returns `true` only after the user explicitly agrees.
Future<bool> showPrivacyConsentDialog(BuildContext context) async {
  final al = AppLocalizations.of(context);
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      final colorScheme = Theme.of(dialogContext).colorScheme;
      final textTheme = Theme.of(dialogContext).textTheme;
      return PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text(al.privacy_dialogTitle),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(al.privacy_dialogIntro),
                const SizedBox(height: 12),
                _LegalDocumentButton(
                  label: al.privacy_userAgreement,
                  assetPath: LegalLinks.userAgreementAsset,
                ),
                _LegalDocumentButton(
                  label: al.privacy_policy,
                  assetPath: LegalLinks.privacyPolicyAsset,
                ),
                const SizedBox(height: 8),
                Text(
                  al.privacy_dialogHint,
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(al.privacy_decline),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(al.privacy_agree),
            ),
          ],
        ),
      );
    },
  );
  return result ?? false;
}

class _LegalDocumentButton extends StatelessWidget {
  const _LegalDocumentButton({required this.label, required this.assetPath});

  final String label;
  final String assetPath;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        alignment: Alignment.centerLeft,
        minimumSize: const Size(0, 40),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      onPressed: () =>
          openLegalDocument(context, title: label, assetPath: assetPath),
      icon: const Icon(Icons.description_outlined, size: 18),
      label: Text(label),
    );
  }
}
