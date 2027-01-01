import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pfm/l10n/app_localizations.dart';
import 'package:pfm/widgets/markdown_view.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens a bundled legal document page.
Future<void> openLegalDocument(
  BuildContext context, {
  required String title,
  required String assetPath,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => LegalDocumentPage(title: title, assetPath: assetPath),
    ),
  );
}

/// Displays a bundled legal document, such as the privacy policy.
class LegalDocumentPage extends StatefulWidget {
  const LegalDocumentPage({
    super.key,
    required this.title,
    required this.assetPath,
  });

  final String title;
  final String assetPath;

  @override
  State<LegalDocumentPage> createState() => _LegalDocumentPageState();
}

class _LegalDocumentPageState extends State<LegalDocumentPage> {
  late final Future<String> _content;

  @override
  void initState() {
    super.initState();
    _content = rootBundle.loadString(widget.assetPath);
  }

  @override
  Widget build(BuildContext context) {
    final al = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: FutureBuilder<String>(
        future: _content,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(al.privacy_loadFailed, textAlign: TextAlign.center),
              ),
            );
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            child: MarkdownView(
              source: snapshot.data ?? '',
              onLinkTap: (uri) => _openLink(uri, al),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openLink(Uri uri, AppLocalizations al) async {
    var launched = false;
    try {
      launched = await launchUrl(
        uri,
        mode: kIsWeb
            ? LaunchMode.platformDefault
            : LaunchMode.externalApplication,
      );
    } catch (_) {
      launched = false;
    }
    if (!mounted || launched) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(al.privacy_openFailed)));
  }
}
