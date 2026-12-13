import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme.dart';
import '../../data/api_client.dart';
import '../../data/sync_service.dart';
import '../../models/portal_models.dart';
import '../../providers/app_state.dart';

class ParentLoginsScreen extends StatefulWidget {
  const ParentLoginsScreen({super.key});

  @override
  State<ParentLoginsScreen> createState() => _ParentLoginsScreenState();
}

class _ParentLoginsScreenState extends State<ParentLoginsScreen> {
  List<ParentAccount> _accounts = const [];
  String _query = '';
  bool _loading = true;
  String? _error;
  bool _revealing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _toast(String message, {bool ok = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: ok ? teal : null,
      ),
    );
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final accounts = await syncService.fetchParentAccounts();
      final cls = appState.formMasterClass;
      if (!mounted) return;
      setState(() {
        _accounts = accounts
            .where((a) => a.children.any((c) => c.className == cls))
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name));
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to load parent portal accounts.';
        _loading = false;
      });
    }
  }

  List<ParentAccount> get _filteredAccounts {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _accounts;
    return _accounts.where((account) {
      if (account.name.toLowerCase().contains(q)) return true;
      if (account.loginId.toLowerCase().contains(q)) return true;
      for (final child in account.children) {
        if (child.name.toLowerCase().contains(q)) return true;
        if (child.admissionNo.toLowerCase().contains(q)) return true;
      }
      return false;
    }).toList();
  }

  void _copy(String text) {
    Clipboard.setData(ClipboardData(text: text));
    _toast('Login details copied.', ok: true);
  }

  Future<bool> _confirmReset(ParentAccount account) async {
    final label = account.name.trim().isNotEmpty ? account.name.trim() : account.loginId;
    return await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Parent Password?'),
        content: Text('Generate a new temporary password for $label (${account.loginId})? Their previous password will stop working immediately.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Reset Password')),
        ],
      ),
    ) == true;
  }

  Future<void> _resetPassword(ParentAccount account) async {
    if (_revealing || _error != null) return;
    if (!await _confirmReset(account)) return;
    if (!mounted) return;
    setState(() => _revealing = true);
    try {
      final result = await syncService.resetParentPassword(account.loginId);
      if (!mounted) return;
      setState(() {
        _accounts = [
          for (final item in _accounts)
            if (item.loginId == account.loginId)
              ParentAccount(
                loginId: item.loginId,
                name: item.name,
                whatsapp: item.whatsapp,
                active: item.active,
                mustChangePassword: result.mustChangePassword,
                children: item.children,
              )
            else
              item,
        ];
        _revealing = false;
      });
      await _showCredentialsDialog(result);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _revealing = false);
      _toast(e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _revealing = false);
      _toast('Unable to reset parent password.');
    }
  }

  Future<void> _showCredentialsDialog(ParentPasswordResetResult result) {
    final text = result.parentName.trim().isNotEmpty
        ? '${result.parentName.trim()}\nLogin ID: ${result.loginId}\nTemporary Password: ${result.tempPassword}\nSchool Code: ${appState.schoolCode.trim()}'
        : 'Login ID: ${result.loginId}\nTemporary Password: ${result.tempPassword}\nSchool Code: ${appState.schoolCode.trim()}';
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Temporary Password Ready'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Share these details with the parent. They will be asked to choose a new password on next sign-in.', style: const TextStyle(fontSize: 13, color: muted)),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: canvas, borderRadius: BorderRadius.circular(10)),
                child: SelectableText(text, style: const TextStyle(fontWeight: FontWeight.w700, height: 1.6)),
              ),
            ],
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () => _copy(text),
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Copy'),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
        ],
      ),
    );
  }

  Widget _accountCard(ParentAccount account) {
    final isResetting = _revealing;
    final displayName = account.name.trim().isNotEmpty ? account.name.trim() : 'Parent';
    final childrenInClass = account.children.where((c) => c.className == appState.formMasterClass).toList();

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CircleAvatar(
                  backgroundColor: Color(0xFFEEF0FF),
                  child: Icon(Icons.family_restroom_rounded, color: primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(displayName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: ink)),
                      const SizedBox(height: 2),
                      Text('Login ID: ${account.loginId}', style: const TextStyle(fontSize: 12, color: muted, fontWeight: FontWeight.w600)),
                      if (account.whatsapp.trim().isNotEmpty)
                        Text('WhatsApp: ${account.whatsapp.trim()}', style: const TextStyle(fontSize: 12, color: muted)),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: teal.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                      child: const Text('Active', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: teal)),
                    ),
                    if (account.mustChangePassword) ...[
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: Colors.orange.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                        child: const Text('Change Required', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.orange)),
                      ),
                    ],
                  ],
                ),
              ],
            ),
            if (childrenInClass.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final child in childrenInClass)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: canvas, borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE8ECF4))),
                      child: Text(child.name.isNotEmpty ? '${child.name} (${child.className})' : child.className, style: const TextStyle(fontSize: 12, color: ink, fontWeight: FontWeight.w600)),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: isResetting ? null : () => _resetPassword(account),
                icon: isResetting
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.lock_reset_rounded, size: 18),
                label: Text(isResetting ? 'Resetting...' : 'Reset Password'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cls = appState.formMasterClass;
    final filtered = _filteredAccounts;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Parent Portal Logins'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                hintText: 'Search parent name, login ID or child',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () => setState(() => _query = ''),
                      )
                    : null,
              ),
            ),
          ),
          if (!_loading && _error == null && _accounts.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 6),
              child: Row(
                children: [
                  Text(
                    '${filtered.length} parent account${filtered.length == 1 ? '' : 's'} in $cls',
                    style: const TextStyle(fontSize: 12, color: muted, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: _buildBody(filtered),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(List<ParentAccount> filtered) {
    final cls = appState.formMasterClass;
    if (_loading) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [SizedBox(height: 160), Center(child: CircularProgressIndicator())],
      );
    }

    if (_error != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 80),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off_rounded, size: 36, color: Colors.orange),
                  const SizedBox(height: 12),
                  Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: ink, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: _load,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Try Again'),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    if (filtered.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 100),
          Center(
            child: Text(
              'No parent portal accounts found for $cls.\nAccounts appear here once results are published to the parent portal.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: muted, fontSize: 13),
            ),
          ),
        ],
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: filtered.length,
      itemBuilder: (context, index) => _accountCard(filtered[index]),
    );
  }
}
