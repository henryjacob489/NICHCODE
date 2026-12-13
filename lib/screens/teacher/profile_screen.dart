import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/signature_scanner.dart';
import '../../core/theme.dart';
import '../../domain/responsibility.dart';
import '../../models/models.dart';
import '../../providers/app_state.dart';
import '../auth/login_selection_screen.dart';
import '../admin/sync_screen.dart';

/// Shared by teachers and the administrator (last tab).
class TeacherProfileScreen extends StatefulWidget {
  const TeacherProfileScreen({super.key});
  @override
  State<TeacherProfileScreen> createState() => _TeacherProfileScreenState();
}

class _TeacherProfileScreenState extends State<TeacherProfileScreen> {
  late final TextEditingController nameCtrl = TextEditingController(text: appState.name);
  late final TextEditingController trcnCtrl = TextEditingController(text: appState.teacherTrcn);
  String? _signatureBase64 = appState.teacherSignatureBase64.isEmpty ? null : appState.teacherSignatureBase64;

  @override
  void dispose() {
    nameCtrl.dispose();
    trcnCtrl.dispose();
    super.dispose();
  }

  /// Opens the front camera so the user can take a selfie for their profile
  /// picture. The photo is shrunk by the camera plugin itself (no extra package).
  Future<void> _takeSelfie() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.front,
        maxWidth: 480,
        maxHeight: 480,
        imageQuality: 80,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      appState.updateProfilePhoto(base64Encode(bytes));
      setState(() {});
      messenger.showSnackBar(const SnackBar(content: Text('Profile picture updated!')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not open the camera: $e')));
    }
  }

  void _showClaimDialog() {
    final messenger = ScaffoldMessenger.of(context);
    ResponsibilityType? selectedType;
    String? scope;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Add Responsibility'),
          content: SizedBox(
            width: 260,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<ResponsibilityType>(
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Role'),
                  items: ResponsibilityType.values
                      .map((t) => DropdownMenuItem(value: t, child: Text(t.label)))
                      .toList(),
                  onChanged: (v) => setDialogState(() {
                    selectedType = v;
                    scope = null;
                  }),
                  initialValue: selectedType,
                ),
                const SizedBox(height: 15),
                if (selectedType != null && selectedType!.needsScope)
                  DropdownButtonFormField<String>(
                    key: ValueKey(selectedType),
                    isExpanded: true,
                    decoration: InputDecoration(labelText: selectedType!.scopeLabel!.toUpperCase()),
                    items: appState
                        .scopeOptions(selectedType!)
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (v) => setDialogState(() => scope = v),
                    initialValue: scope,
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                final type = selectedType;
                if (type == null) return;
                if (type.needsScope && scope == null) return;
                final result = appState.claimResponsibility(type, scope: scope);
                Navigator.pop(ctx);
                messenger.showSnackBar(SnackBar(content: Text(result.message)));
                if (mounted) setState(() {});
              },
              child: const Text('Claim'),
            ),
          ],
        ),
      ),
    );
  }

  void _signOut() {
    appState.logout();
    Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginSelectionScreen()), (route) => false);
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = appState.role == UserRole.admin;
    final mine = appState.responsibilitiesOf(appState.teacherUsername);
    return Scaffold(
      appBar: AppBar(title: const Text('My Profile')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: Stack(
              alignment: Alignment.bottomRight,
              children: [
                Builder(builder: (context) {
                  final photo = appState.profilePhotoBase64;
                  Uint8List? bytes;
                  if (photo.isNotEmpty) {
                    try {
                      bytes = base64Decode(photo);
                    } catch (_) {
                      bytes = null;
                    }
                  }
                  return CircleAvatar(
                    radius: 55,
                    backgroundColor: const Color(0xFFEEF0FF),
                    backgroundImage: bytes == null ? null : MemoryImage(bytes),
                    child: bytes != null
                        ? null
                        : Text(
                            appState.name.isEmpty ? '?' : appState.name[0].toUpperCase(),
                            style: const TextStyle(fontSize: 45, color: primary, fontWeight: FontWeight.bold),
                          ),
                  );
                }),
                CircleAvatar(
                  radius: 20,
                  backgroundColor: primary,
                  child: IconButton(
                    tooltip: 'Take a profile picture',
                    icon: const Icon(Icons.camera_alt, size: 18, color: Colors.white),
                    onPressed: _takeSelfie,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 30),
          if (!isAdmin) ...[
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Full Name')),
            const SizedBox(height: 10),
            TextField(controller: trcnCtrl, decoration: const InputDecoration(labelText: 'TRCN Number', hintText: 'Not Provided')),
            const SizedBox(height: 10),
            InputDecorator(
              decoration: const InputDecoration(labelText: 'Responsibilities'),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final r in mine)
                    InputChip(
                      label: Text(r.label),
                      onDeleted: () {
                        appState.releaseResponsibility(appState.teacherUsername, r.type, scope: r.scope);
                        setState(() {});
                      },
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.add, size: 18),
                    label: Text(mine.isEmpty ? 'None - tap to add' : 'Add'),
                    onPressed: _showClaimDialog,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SignatureCaptureCard(
              title: 'My Signature',
              subtitle: 'Used on your subject rows and Form Master sign-off on result sheets.',
              base64Value: _signatureBase64,
              onChanged: (value) {
                setState(() => _signatureBase64 = value);
                // Save straight away so it is never lost if Save Changes is skipped.
                appState.updateTeacherSignature(value ?? '');
              },
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () {
                appState.updateName(nameCtrl.text);
                appState.updateTeacherSignature(_signatureBase64 ?? '');
                appState.updateTeacherTrcn(trcnCtrl.text);
                // Save responsibilities - update the teacher's assigned subjects and roles
                // The teacher's assignments are already tracked in appState.myAssignments
                // Responsibilities are managed via claimResponsibility/releaseResponsibility
                // Sync the updated data for admin dashboard and server
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile updated!')));

                // Also trigger a full save to persist changes
                appState.saveNow();
              },
              child: const Text('Save Changes'),
            ),
          ] else ...[
            Center(child: Text(appState.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: ink))),
            Center(child: Text(appState.schoolName, style: const TextStyle(color: muted))),
          ],
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SyncScreen()),
            ),
            icon: const Icon(Icons.cloud_sync_rounded),
            label: const Text('Sync & backup'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(onPressed: _signOut, icon: const Icon(Icons.logout), label: const Text('Sign out')),
        ],
      ),
    );
  }
}
