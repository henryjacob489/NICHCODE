import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme.dart';
import '../../data/api_client.dart';
import '../../data/sync_service.dart';
import '../../models/portal_models.dart';
import '../../providers/app_state.dart';

class ParentAccountsScreen extends StatefulWidget {
  const ParentAccountsScreen({super.key});

  @override
  State<ParentAccountsScreen> createState() => _ParentAccountsScreenState();
}

class _ParentAccountsScreenState extends State<ParentAccountsScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  List<ParentAccount> _accounts = const [];
  String _query = '';
  bool _loading = true;
  String? _error;
  String? _resettingLoginId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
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
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final accounts = await syncService.fetchParentAccounts();
      if (!mounted) return;
      setState(() {
        _accounts = accounts;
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
      if (account.whatsapp.toLowerCase().contains(q)) return true;
      for (final child in account.children) {
        if (child.name.toLowerCase().contains(q)) return true;
        if (child.className.toLowerCase().contains(q)) return true;
        if (child.admissionNo.toLowerCase().contains(q)) return true;
      }
      return false;
    }).toList();
  }

  Future<bool> _confirmReset(ParentAccount account) async {
    final label = account.name.isNotEmpty ? account.name : account.loginId;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Parent Password?'),
        content: Text(
          'Generate a new temporary password for $label (${account.loginId})? '
          'Their previous password will stop working immediately.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reset Password'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _resetPassword(ParentAccount account) async {
    if (_resettingLoginId != null) return;
    if (!await _confirmReset(account)) return;
    if (!mounted) return;

    setState(() => _resettingLoginId = account.loginId);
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
      });
      await _showCredentialsDialog(result);
    } on ApiException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Unable to reset parent password.');
    } finally {
      if (mounted) setState(() => _resettingLoginId = null);
    }
  }

  String _credentialsMessage(ParentPasswordResetResult result) {
    final schoolName = appState.schoolName.trim();
    final schoolCode = appState.schoolCode.trim();
    final header = schoolName.isEmpty
        ? 'Parent Portal Login Details'
        : '$schoolName — Parent Portal Login Details';
    final lines = <String>[
      header,
      if (result.parentName.trim().isNotEmpty) 'Parent: ${result.parentName.trim()}',
      if (schoolCode.isNotEmpty) 'School Code: $schoolCode',
      'Login ID: ${result.loginId}',
      'Temporary Password: ${result.tempPassword}',
      'Please sign in and set a new password when prompted.',
    ];
    return lines.join('\n');
  }

  String _normalizePhoneForWhatsApp(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return '';
    if (digits.startsWith('0') && digits.length == 11) {
      return '234${digits.substring(1)}';
    }
    return digits;
  }

  Future<void> _shareViaWhatsApp(ParentPasswordResetResult result) async {
    final message = Uri.encodeComponent(_credentialsMessage(result));
    final phone = _normalizePhoneForWhatsApp(result.whatsapp);
    final uri = phone.isNotEmpty
        ? Uri.parse('https://wa.me/$phone?text=$message')
        : Uri.parse('https://wa.me/?text=$message');
    try {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) {
        _toast('Could not open WhatsApp on this device.');
      }
    } catch (_) {
      _toast('Could not open WhatsApp on this device.');
    }
  }

  Future<void> _showCredentialsDialog(ParentPasswordResetResult result) async {
    final text = _credentialsMessage(result);
    final displayName =
        result.parentName.trim().isNotEmpty ? result.parentName.trim() : result.loginId;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Temporary Password Ready'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Share these details with $displayName. They will be asked to choose a new password on next sign-in.',
                style: const TextStyle(fontSize: 13, color: muted),
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: canvas,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SelectableText(
                  text,
                  style: const TextStyle(fontWeight: FontWeight.w700, height: 1.6),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: text));
              _toast('Login details copied.', ok: true);
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Copy'),
          ),
          TextButton.icon(
            onPressed: () => _shareViaWhatsApp(result),
            icon: const Icon(Icons.share_rounded, size: 18),
            label: const Text('WhatsApp'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredAccounts;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Parent Portal Accounts'),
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
              controller: _searchCtrl,
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                hintText: 'Search parent name, login ID, child or class',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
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
                    _query.trim().isEmpty
                        ? '${_accounts.length} parent account${_accounts.length == 1 ? '' : 's'}'
                        : 'Showing ${filtered.length} of ${_accounts.length}',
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
    if (_loading) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 160),
          Center(child: CircularProgressIndicator()),
        ],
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
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: ink, fontWeight: FontWeight.w600),
                  ),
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

    if (_accounts.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: const [
          SizedBox(height: 100),
          Center(
            child: Text(
              'No parent portal accounts found yet.\nAccounts appear here once results are published.',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 13),
            ),
          ),
        ],
      );
    }

    if (filtered.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: const [
          SizedBox(height: 100),
          Center(
            child: Text(
              'No parent accounts match your search.',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 13),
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

  Widget _accountCard(ParentAccount account) {
    final isResetting = _resettingLoginId == account.loginId;
    final displayName = account.name.trim().isNotEmpty ? account.name.trim() : 'Parent';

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
                CircleAvatar(
                  backgroundColor: const Color(0xFFEEF0FF),
                  child: const Icon(Icons.family_restroom_rounded, color: primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayName,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: ink),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Login ID: ${account.loginId}',
                        style: const TextStyle(fontSize: 12, color: muted, fontWeight: FontWeight.w600),
                      ),
                      if (account.whatsapp.trim().isNotEmpty)
                        Text(
                          'WhatsApp: ${account.whatsapp.trim()}',
                          style: const TextStyle(fontSize: 12, color: muted),
                        ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _badge(
                      account.active ? 'Active' : 'Inactive',
                      account.active ? teal : Colors.grey,
                    ),
                    if (account.mustChangePassword) ...[
                      const SizedBox(height: 4),
                      _badge('Password Change Required', Colors.orange),
                    ],
                  ],
                ),
              ],
            ),
            if (account.children.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final child in account.children)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: canvas,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFE8ECF4)),
                      ),
                      child: Text(
                        child.className.trim().isNotEmpty
                            ? '${child.name} (${child.className})'
                            : child.name,
                        style: const TextStyle(fontSize: 12, color: ink, fontWeight: FontWeight.w600),
                      ),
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
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.lock_reset_rounded, size: 18),
                label: Text(isResetting ? 'Resetting...' : 'Reset Password'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _badge(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
        ),
      );
}
