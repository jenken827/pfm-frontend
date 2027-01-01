import 'package:flutter/material.dart';
import 'package:pfm/api/fm_repository.dart';
import 'package:pfm/l10n/app_localizations.dart';
import 'package:pfm_proto/native/app.pb.dart';

/// 应用凭据管理：查看并撤销给 Homekeeper 等外部应用的长期凭据。
class AppCredentialPage extends StatefulWidget {
  const AppCredentialPage({super.key});

  @override
  State<AppCredentialPage> createState() => _AppCredentialPageState();
}

class _AppCredentialPageState extends State<AppCredentialPage> {
  final _repo = FmRepository();
  bool _loading = true;
  String? _error;
  List<AppCredentialInfo> _credentials = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await _repo.listAppCredentials();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (result.success && result.data != null) {
        _credentials = result.data!.credentials;
      } else {
        _error =
            result.message ??
            AppLocalizations.of(context).appCredential_loadFailed;
      }
    });
  }

  Future<void> _revoke(AppCredentialInfo info) async {
    final al = AppLocalizations.of(context);
    final id = info.id;
    if (id == 0) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(al.appCredential_revokeTitle),
        content: Text(
          al.appCredential_revokeMessage(
            info.name.isEmpty ? info.clientId : info.name,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(al.common_cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(al.appCredential_revoke),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final result = await _repo.revokeAppCredential(id);
    if (!mounted) return;
    if (!result.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message ?? al.appCredential_revokeFailed),
        ),
      );
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(al.appCredential_revoked)));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final al = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(al.appCredential_title)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: _load,
                    child: Text(al.common_retry),
                  ),
                ],
              ),
            )
          : _credentials.isEmpty
          ? Center(child: Text(al.appCredential_empty))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: _credentials.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final info = _credentials[index];
                  final root = info.rootFolderPath.isEmpty
                      ? info.rootFolderId
                      : info.rootFolderPath;
                  return Card(
                    child: ListTile(
                      leading: Icon(
                        info.expired == true || info.enabled == false
                            ? Icons.link_off
                            : Icons.link,
                      ),
                      title: Text(
                        info.name.isEmpty ? info.clientId : info.name,
                      ),
                      subtitle: Text(
                        '${info.clientId}\n${al.appCredential_root}: $root\n${al.appCredential_scopes}: ${info.scopes}',
                      ),
                      isThreeLine: true,
                      trailing: IconButton(
                        tooltip: al.appCredential_revoke,
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _revoke(info),
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}
