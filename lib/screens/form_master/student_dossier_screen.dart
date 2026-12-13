import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../providers/app_state.dart';

class StudentDossierListScreen extends StatelessWidget {
  const StudentDossierListScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Student Dossiers')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          ...appState.formMasterRoster.map((s) => Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: CircleAvatar(backgroundColor: const Color(0xFFEEF0FF), child: const Icon(Icons.person, color: primary)),
              title: Text(s['name'], style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('Adm No: ${s['admission']}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StudentDossierScreen(student: s))),
            ),
          )),
        ],
      ),
    );
  }
}

class StudentDossierScreen extends StatefulWidget {
  final Map<String, dynamic> student;
  const StudentDossierScreen({super.key, required this.student});
  @override
  State<StudentDossierScreen> createState() => _StudentDossierScreenState();
}

class _StudentDossierScreenState extends State<StudentDossierScreen> {
  late bool isNewlyAdmitted;
  late TextEditingController formerSchoolCtrl;
  late TextEditingController transferReasonCtrl;
  late TextEditingController leavingReasonCtrl;
  late TextEditingController stateCtrl;
  late TextEditingController lgaCtrl;

  static String _clean(dynamic v) {
    final t = (v ?? '').toString().trim();
    return t == 'N/A' ? '' : t;
  }

  @override
  void initState() {
    super.initState();
    isNewlyAdmitted = widget.student['isNewlyAdmitted'] ?? false;
    formerSchoolCtrl = TextEditingController(text: widget.student['formerSchool'] ?? '');
    transferReasonCtrl = TextEditingController(text: widget.student['transferReason'] ?? '');
    leavingReasonCtrl = TextEditingController(text: widget.student['leavingReason'] ?? '');
    stateCtrl = TextEditingController(text: _clean(widget.student['state']));
    lgaCtrl = TextEditingController(text: _clean(widget.student['lga']));
  }

  @override
  void dispose() {
    formerSchoolCtrl.dispose();
    transferReasonCtrl.dispose();
    leavingReasonCtrl.dispose();
    stateCtrl.dispose();
    lgaCtrl.dispose();
    super.dispose();
  }

  void _saveAdmissionDetails() {
    appState.updateStudentRecord(widget.student['admission'], {
      'isNewlyAdmitted': isNewlyAdmitted,
      'formerSchool': formerSchoolCtrl.text.trim(),
      'transferReason': transferReasonCtrl.text.trim(),
      'leavingReason': leavingReasonCtrl.text.trim(),
      'state': stateCtrl.text.trim().isEmpty ? 'N/A' : stateCtrl.text.trim(),
      'lga': lgaCtrl.text.trim().isEmpty ? 'N/A' : lgaCtrl.text.trim(),
    });
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Student record updated successfully!')));
  }

  @override
  Widget build(BuildContext context) {
    final admission = widget.student['admission'].toString();
    final current = appState.resultsFor(admission);
    final history = appState.historyFor(admission);

    return Scaffold(
      appBar: AppBar(title: const Text('Student Record')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(children: [
          CircleAvatar(radius: 34, backgroundColor: const Color(0xFFEEF0FF),
            child: Text(widget.student['name'].toString().isEmpty ? '?' : widget.student['name'].toString()[0].toUpperCase(),
            style: const TextStyle(fontSize: 27, color: primary, fontWeight: FontWeight.w900))),
          const SizedBox(height: 10),
          Text(widget.student['name'].toString(), textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: ink)),
          Text(admission, style: const TextStyle(color: muted)),
          const SizedBox(height: 10),
          Chip(label: Text(widget.student['status'] ?? 'Active')),
        ]))),
        const SectionHeading(title: 'Student Credentials', subtitle: 'Identity and school access details'),
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(children: [
          InfoRow(label: 'Student ID', value: '${widget.student['studentId'] ?? admission}'),
          const Divider(),
          InfoRow(label: 'Username', value: '${widget.student['username'] ?? 'Not set'}'),
          const Divider(),
          const InfoRow(label: 'Login PIN', value: 'Hidden for security'),
          const Divider(),
          InfoRow(label: 'Gender', value: '${widget.student['gender'] ?? 'N/A'}'),
          const Divider(),
          InfoRow(label: 'Date of Birth', value: '${widget.student['dob'] ?? 'N/A'}'),
          const Divider(),
          InfoRow(label: 'State of Origin', value: _clean(widget.student['state']).isEmpty ? 'N/A' : _clean(widget.student['state'])),
          const Divider(),
          InfoRow(label: 'LGA', value: _clean(widget.student['lga']).isEmpty ? 'N/A' : _clean(widget.student['lga'])),
          const Divider(),
          InfoRow(label: 'Parent/Guardian', value: '${widget.student['parent'] ?? 'N/A'}'),
          const Divider(),
          InfoRow(label: 'Father (parent login)', value: '${widget.student['father'] ?? ''}'.isEmpty ? 'Not set' : '${widget.student['father']}'),
          const Divider(),
          InfoRow(label: 'WhatsApp', value: '${widget.student['whatsapp'] ?? ''}'.isEmpty ? 'Not set' : '${widget.student['whatsapp']}'),
          const Divider(),
          InfoRow(label: 'Address', value: '${widget.student['address'] ?? 'N/A'}'),
        ]))),
        const SizedBox(height: 18),
        const SectionHeading(title: 'Admission & Transfer Details', subtitle: 'Manage former school info and transfer letters'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                TextField(controller: stateCtrl, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'State of Origin', hintText: 'e.g. Kano', isDense: true)),
                const SizedBox(height: 12),
                TextField(controller: lgaCtrl, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'LGA (Local Government Area)', hintText: 'e.g. Nassarawa', isDense: true)),
                const Divider(height: 28),
                SwitchListTile(
                  title: const Text('Newly Admitted?', style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: const Text('Toggle if student recently joined this school'),
                  value: isNewlyAdmitted, activeThumbColor: primary,
                  onChanged: (val) { setState(() { isNewlyAdmitted = val; }); },
                ),
                if (isNewlyAdmitted) ...[
                  const Divider(),
                  TextField(controller: formerSchoolCtrl, decoration: const InputDecoration(labelText: 'Name of Former School', isDense: true)),
                  const SizedBox(height: 12),
                  TextField(controller: transferReasonCtrl, decoration: const InputDecoration(labelText: 'Reason for Transfer (From former school)', isDense: true), maxLines: 2),
                ],
                const Divider(),
                TextField(controller: leavingReasonCtrl, decoration: const InputDecoration(labelText: 'Reason for Leaving (Current school)', hintText: 'e.g., Relocation of parents', isDense: true), maxLines: 2),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(child: FilledButton.icon(onPressed: _saveAdmissionDetails, icon: const Icon(Icons.save, size: 18), label: const Text('Save Details'))),
                    const SizedBox(width: 10),
                    Expanded(child: OutlinedButton.icon(
                      onPressed: () { Navigator.push(context, MaterialPageRoute(builder: (_) => TransferLetterScreen(student: widget.student))); },
                      icon: const Icon(Icons.print, size: 18),
                      label: const Text('Transfer Letter'),
                    )),
                  ],
                )
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        const SectionHeading(title: 'Present Term Record', subtitle: 'Current session subject scores and grades'),
        Card(child: Padding(padding: const EdgeInsets.all(14), child: current.isEmpty
          ? const Text('No subject scores have been submitted for the current term.')
          : Column(children: current.map((r) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(children: [
                Expanded(child: Text(r.subject, style: const TextStyle(fontWeight: FontWeight.w700))),
                Text('${r.total}/100 ${r.grade}', style: const TextStyle(fontWeight: FontWeight.w800, color: primary)),
                if (r.isDraft) const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.edit_note, color: Colors.orange, size: 18)),
              ]),
            )).toList()))),
        const SizedBox(height: 18),
        const SectionHeading(title: 'Previous Results', subtitle: 'Finalized term performance history'),
        if (history.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No previous finalized results are available yet.')))
        else ...history.map((r) => Card(margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            title: Text('${r.term} • ${r.session}', style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text('${r.className} | ${r.subjectResults.length} subjects'),
            trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end,
              children: [Text(r.average.toStringAsFixed(1), style: const TextStyle(fontWeight: FontWeight.w900, color: primary)),
              Text('Position ${r.position}', style: const TextStyle(fontSize: 11, color: muted))]),
          ))),
      ]),
    );
  }
}

class TransferLetterScreen extends StatelessWidget {
  final Map<String, dynamic> student;
  const TransferLetterScreen({super.key, required this.student});
  @override
  Widget build(BuildContext context) {
    final reason = student['leavingReason']?.toString() ?? '';
    final displayReason = reason.isEmpty ? '[Not Specified - Please update in Student Record]' : reason;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Transfer Letter'),
        actions: [
          IconButton(
            icon: const Icon(Icons.print),
            tooltip: 'Print Letter',
            onPressed: () { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sending to printer...'))); },
          )
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.grey.shade300),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10)],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Column(
                    children: [
                      const Icon(Icons.school, size: 50, color: primary),
                      const SizedBox(height: 10),
                      Text(appState.schoolName.toUpperCase(), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: ink)),
                      Text('${student['address'] ?? 'School Address'}, Nigeria', style: const TextStyle(fontSize: 12, color: muted)),
                      const SizedBox(height: 20),
                      const Divider(thickness: 2),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const Text('TO WHOM IT MAY CONCERN', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 20),
                Text('Date: ${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}', style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 20),
                const Text('Dear Sir/Madam,', style: TextStyle(fontSize: 16)),
                const SizedBox(height: 20),
                Text('This is to certify that ${student['name']} with Admission Number ${student['admission']} was a student of this institution in ${appState.currentTerm} of the ${appState.currentSession} academic session.', style: const TextStyle(fontSize: 16, height: 1.5)),
                const SizedBox(height: 15),
                const Text('The student is being transferred to your institution. The reason for leaving is stated below:', style: TextStyle(fontSize: 16, height: 1.5)),
                const SizedBox(height: 15),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: const Color(0xFFF5F7FC), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.grey.shade300)),
                  child: Text(displayReason, style: const TextStyle(fontSize: 16, fontStyle: FontStyle.italic, fontWeight: FontWeight.w600, color: ink)),
                ),
                const SizedBox(height: 20),
                const Text('We wish the student the very best in their future academic endeavors.', style: TextStyle(fontSize: 16, height: 1.5)),
                const SizedBox(height: 40),
                const Text('Yours faithfully,', style: TextStyle(fontSize: 16)),
                const SizedBox(height: 30),
                const Text('____________________________________', style: TextStyle(fontSize: 16)),
                const Text('Principal / Head Teacher', style: TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Generating PDF for Printing...'))); },
            icon: const Icon(Icons.picture_as_pdf),
            label: const Text('Download / Print PDF'),
          )
        ],
      ),
    );
  }
}