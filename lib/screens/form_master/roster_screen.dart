import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../providers/app_state.dart';

class RosterScreen extends StatelessWidget {
  const RosterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final className = appState.formMasterClass;
        final students = appState.formMasterRoster;
        return Scaffold(
          appBar: AppBar(title: Text(className == null ? 'Class Roster' : 'Roster • $className')),
          body: className == null
              ? const Center(child: Text('You are not a Form Master of any class.'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text('Students you add here appear automatically for every teacher of this class.', style: TextStyle(color: muted, fontSize: 12)),
                  ),
                  if (students.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No students yet. Tap Add Student.'))),
                  ...students.asMap().entries.map((e) => Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: CircleAvatar(backgroundColor: const Color(0xFFECEFFF), child: Text('${e.key + 1}', style: const TextStyle(color: primary, fontWeight: FontWeight.w800))),
                          title: Text(e.value['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text('${e.value['admission']} • ${e.value['gender'] ?? 'N/A'}'),
                        ),
                      )),
                  const SizedBox(height: 70),
                ]),
          floatingActionButton: className == null
              ? null
              : FloatingActionButton.extended(
                  onPressed: () => showDialog<void>(context: context, builder: (_) => const _AddStudentDialog()),
                  backgroundColor: primary,
                  icon: const Icon(Icons.add),
                  label: const Text('Add Student'),
                ),
        );
      },
    );
  }
}

class _AddStudentDialog extends StatefulWidget {
  const _AddStudentDialog();
  @override
  State<_AddStudentDialog> createState() => _AddStudentDialogState();
}

class _AddStudentDialogState extends State<_AddStudentDialog> {
  final nameCtrl = TextEditingController();
  final admCtrl = TextEditingController();
  final dobCtrl = TextEditingController();
  final parentCtrl = TextEditingController();
  final fatherCtrl = TextEditingController();
  final whatsappCtrl = TextEditingController();
  final addressCtrl = TextEditingController();
  final stateCtrl = TextEditingController();
  final lgaCtrl = TextEditingController();
  String gender = 'Male';
  String? error;

  @override
  void dispose() {
    nameCtrl.dispose();
    admCtrl.dispose();
    dobCtrl.dispose();
    parentCtrl.dispose();
    fatherCtrl.dispose();
    whatsappCtrl.dispose();
    addressCtrl.dispose();
    stateCtrl.dispose();
    lgaCtrl.dispose();
    super.dispose();
  }

  void _add() {
    // Students added here belong to this Form Master's class.
    final err = appState.addStudent(nameCtrl.text, admCtrl.text, className: appState.formMasterClass, details: {
      'gender': gender,
      'dob': dobCtrl.text.trim().isEmpty ? 'N/A' : dobCtrl.text.trim(),
      'parent': parentCtrl.text.trim().isEmpty ? 'N/A' : parentCtrl.text.trim(),
      'father': fatherCtrl.text.trim(),
      'whatsapp': whatsappCtrl.text.trim(),
      'address': addressCtrl.text.trim(),
      'state': stateCtrl.text.trim().isEmpty ? 'N/A' : stateCtrl.text.trim(),
      'lga': lgaCtrl.text.trim().isEmpty ? 'N/A' : lgaCtrl.text.trim(),
    });
    if (err != null) {
      setState(() => error = err);
      return;
    }
    // Capture both before closing the dialog: its context is dead afterwards.
    final messenger = ScaffoldMessenger.of(context);
    final added = nameCtrl.text.trim();
    final cls = appState.formMasterClass;
    Navigator.pop(context);
    messenger.showSnackBar(
      SnackBar(content: Text('$added added to $cls'), backgroundColor: teal),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add Student'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: nameCtrl, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Full Name', isDense: true)),
          const SizedBox(height: 12),
          TextField(controller: admCtrl, decoration: const InputDecoration(labelText: 'Admission No', hintText: 'e.g. JSS/26/005', isDense: true)),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: gender,
            decoration: const InputDecoration(labelText: 'Gender', isDense: true),
            items: const [DropdownMenuItem(value: 'Male', child: Text('Male')), DropdownMenuItem(value: 'Female', child: Text('Female'))],
            onChanged: (v) => setState(() => gender = v ?? gender),
          ),
          const SizedBox(height: 12),
          TextField(controller: dobCtrl, decoration: const InputDecoration(labelText: 'Date of Birth (optional)', hintText: 'dd/mm/yyyy', isDense: true)),
          const SizedBox(height: 12),
          TextField(controller: stateCtrl, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'State of Origin (optional)', hintText: 'e.g. Kano', isDense: true)),
          const SizedBox(height: 12),
          TextField(controller: lgaCtrl, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'LGA (optional)', hintText: 'e.g. Nassarawa', isDense: true)),
          const SizedBox(height: 12),
          TextField(controller: parentCtrl, decoration: const InputDecoration(labelText: 'Parent / Guardian (optional)', isDense: true)),
          const SizedBox(height: 12),
          TextField(controller: fatherCtrl, decoration: const InputDecoration(labelText: 'Father\'s full name (for parent login)', isDense: true)),
          const SizedBox(height: 12),
          TextField(controller: whatsappCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Father\'s WhatsApp number', isDense: true)),
          const SizedBox(height: 12),
          TextField(controller: addressCtrl, decoration: const InputDecoration(labelText: 'Address (optional)', isDense: true)),
          if (error != null) ...[
            const SizedBox(height: 12),
            Text(error!, style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w600)),
          ],
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _add, child: const Text('Add')),
      ],
    );
  }
}
