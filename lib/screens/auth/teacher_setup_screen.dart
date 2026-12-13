import 'package:flutter/material.dart';

import '../../core/signature_scanner.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../providers/app_state.dart';
import '../../domain/responsibility.dart';
// Removed unused assessment.dart import
import '../shell/app_shell.dart';

class TeacherSetupScreen extends StatefulWidget {
  const TeacherSetupScreen({super.key});
  @override
  State<TeacherSetupScreen> createState() => _TeacherSetupScreenState();
}

class _TeacherSetupScreenState extends State<TeacherSetupScreen> {
  final nameCtrl = TextEditingController(text: appState.name);
  final pinCtrl = TextEditingController();
  final trcnCtrl = TextEditingController();

  // Selections
  final List<TeachingAssignment> selectedAssignments = [];
  final List<(ResponsibilityType, String?)> claimedRoles = [];
  String? signatureBase64;

  @override
  void dispose() {
    nameCtrl.dispose();
    pinCtrl.dispose();
    trcnCtrl.dispose();
    super.dispose();
  }

  void finishSetup() {
    final result = appState.completeTeacherSetup(
      newPin: pinCtrl.text.trim(),
      newName: nameCtrl.text.trim(),
      trcn: trcnCtrl.text.trim(),
      signatureBase64: signatureBase64,
      assignments: selectedAssignments,
      responsibilities: claimedRoles,
    );

    if (result.error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(result.error!)));
      return;
    }

    if (result.notices.isNotEmpty) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Setup Complete with Notes'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: result.notices
                .map((n) => Text('• $n', style: const TextStyle(fontSize: 13)))
                .toList(),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (_) => const AppShell()),
                  (route) => false,
                );
              },
              child: const Text('Continue to Dashboard'),
            ),
          ],
        ),
      );
    } else {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const AppShell()),
        (route) => false,
      );
    }
  }

  void _showAddAssignmentDialog() {
    String? selectedSubject;
    String? selectedClass;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('Add Subject & Class'),
            content: SizedBox(
              width: 200,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Subject'),
                    items: appState.subjectCatalog
                        .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                        .toList(),
                    onChanged: (v) => setDialogState(() {
                      selectedSubject = v;
                      selectedClass = null;
                    }),
                    initialValue: selectedSubject, // Changed from value
                  ),
                  const SizedBox(height: 15),
                  if (selectedSubject != null)
                    DropdownButtonFormField<String>(
                      key: ValueKey(selectedSubject),
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Class'),
                      items: appState
                          .classesForSubject(selectedSubject!)
                          .map(
                            (c) => DropdownMenuItem(value: c, child: Text(c)),
                          )
                          .toList(),
                      onChanged: (v) => setDialogState(() => selectedClass = v),
                      initialValue: selectedClass, // Changed from value
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  if (selectedSubject != null && selectedClass != null) {
                    setState(() {
                      selectedAssignments.add(
                        TeachingAssignment(selectedSubject!, selectedClass!),
                      );
                    });
                    Navigator.pop(ctx);
                  }
                },
                child: const Text('Add'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showClaimRoleDialog() {
    ResponsibilityType? selectedType;
    String? scope;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('Claim Responsibility'),
            content: SizedBox(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<ResponsibilityType>(
                    decoration: const InputDecoration(labelText: 'Role'),
                    items: ResponsibilityType.values
                        .map(
                          (t) =>
                              DropdownMenuItem(value: t, child: Text(t.label)),
                        )
                        .toList(),
                    onChanged: (v) => setDialogState(() {
                      selectedType = v;
                      scope = null;
                    }),
                    initialValue: selectedType, // Changed from value
                  ),
                  const SizedBox(height: 15),
                  if (selectedType != null && selectedType!.needsScope)
                    DropdownButtonFormField<String>(
                      key: ValueKey(selectedType),
                      decoration: InputDecoration(
                        labelText: selectedType!.scopeLabel!.toUpperCase(),
                      ),
                      items: appState
                          .scopeOptions(selectedType!)
                          .map(
                            (c) => DropdownMenuItem(value: c, child: Text(c)),
                          )
                          .toList(),
                      onChanged: (v) => setDialogState(() => scope = v),
                      initialValue: scope, // Changed from value
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  if (selectedType != null) {
                    if (selectedType!.needsScope && scope == null) return;
                    setState(() {
                      claimedRoles.add((selectedType!, scope));
                    });
                    Navigator.pop(ctx);
                  }
                },
                child: const Text('Claim'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Welcome Setup'),
        automaticallyImplyLeading: false,
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text(
            'Let\'s set up your profile',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w900,
              color: ink,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'This is your first time logging in. Please complete your profile to continue.',
            style: TextStyle(color: muted),
          ),
          const SizedBox(height: 30),

          const SectionHeading(
            title: '1. Profile Details',
            subtitle: 'Update your name and TRCN',
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Full Name'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: trcnCtrl,
                    decoration: const InputDecoration(
                      labelText: 'TRCN Number',
                      hintText: 'TRCN/XXXX/XXXXX',
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          const SectionHeading(
            title: '2. Security',
            subtitle: 'Set a new 4-digit PIN',
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                controller: pinCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 4,
                decoration: const InputDecoration(
                  labelText: 'New PIN',
                  counterText: '',
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),

          const SectionHeading(
            title: '3. Teaching Assignments',
            subtitle: 'What subjects and classes do you teach?',
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  if (selectedAssignments.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: Text(
                        'No assignments added yet.',
                        style: TextStyle(color: muted),
                      ),
                    ),
                  ...selectedAssignments.map(
                    (a) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.book, color: primary),
                      title: Text(
                        a.subject,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: Text(a.className),
                      trailing: IconButton(
                        icon: const Icon(
                          Icons.remove_circle,
                          color: Colors.red,
                        ),
                        onPressed: () =>
                            setState(() => selectedAssignments.remove(a)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _showAddAssignmentDialog,
                      icon: const Icon(Icons.add),
                      label: const Text('Add Subject & Class'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          const SectionHeading(
            title: '4. Digital Signature',
            subtitle:
                'Snap or upload your signature for official result sheets',
          ),
          const SizedBox(height: 10),
          SignatureCaptureCard(
            title: 'Teacher Signature',
            subtitle: 'Required. Appears on your subject rows and Form Master sign-off.',
            base64Value: signatureBase64,
            requiredField: true,
            onChanged: (value) => setState(() => signatureBase64 = value),
          ),
          const SizedBox(height: 24),

          const SectionHeading(
            title: '5. Responsibilities (Optional)',
            subtitle: 'Claim roles like Form Master or House Master',
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  if (claimedRoles.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: Text(
                        'No roles claimed.',
                        style: TextStyle(color: muted),
                      ),
                    ),
                  ...claimedRoles.map(
                    (r) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.verified_user, color: teal),
                      title: Text(
                        r.$1.label,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: r.$2 != null ? Text(r.$2!) : null,
                      trailing: IconButton(
                        icon: const Icon(
                          Icons.remove_circle,
                          color: Colors.red,
                        ),
                        onPressed: () => setState(() => claimedRoles.remove(r)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _showClaimRoleDialog,
                      icon: const Icon(Icons.security),
                      label: const Text('Claim a Role'),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 30),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: finishSetup,
              child: const Text('Complete Setup & Enter Dashboard'),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}
