import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme.dart';
import '../../domain/responsibility.dart';
import '../../providers/app_state.dart';
import '../../core/print_service.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class AdminStaffManagementScreen extends StatefulWidget {
  const AdminStaffManagementScreen({super.key});
  @override
  State<AdminStaffManagementScreen> createState() => _AdminStaffManagementScreenState();
}

class _AdminStaffManagementScreenState extends State<AdminStaffManagementScreen> {
  void _toast(String message) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  Future<bool> _confirm(String title, String body, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
        ],
      ),
    );
    return ok == true;
  }

  void _showCredentials(String title, String teacherName, String username, String pin) {
    final text = 'School code: ${appState.schoolCode}\nUsername: $username\nPIN: $pin';
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Give these login details to $teacherName. They will be asked to choose a new PIN on first login.', style: const TextStyle(fontSize: 13, color: muted)),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: canvas, borderRadius: BorderRadius.circular(10)),
              child: SelectableText(text, style: const TextStyle(fontWeight: FontWeight.w700, height: 1.6)),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: text));
              _toast('Login details copied.');
            },
            child: const Text('Copy'),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
        ],
      ),
    );
  }

  void _showAddTeacherDialog() {
    final nameCtrl = TextEditingController();
    final userCtrl = TextEditingController();
    final pinCtrl = TextEditingController(text: (1000 + Random.secure().nextInt(9000)).toString());
    final seatCtrl = TextEditingController();
    String? error;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Create Teacher Account'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nameCtrl, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Full Name', isDense: true)),
                const SizedBox(height: 12),
                TextField(controller: userCtrl, decoration: const InputDecoration(labelText: 'Username', hintText: 'e.g. grace.okafor', isDense: true)),
                const SizedBox(height: 12),
                TextField(
                  controller: pinCtrl,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: '4-Digit PIN',
                    isDense: true,
                    counterText: '',
                    suffixIcon: IconButton(
                      tooltip: 'Generate a PIN',
                      icon: const Icon(Icons.casino_outlined),
                      onPressed: () => setLocal(() => pinCtrl.text = (1000 + Random.secure().nextInt(9000)).toString()),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(controller: seatCtrl, decoration: const InputDecoration(labelText: 'Seat No. (Optional)', isDense: true)),
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Text(error!, style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w600, fontSize: 12)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                final err = appState.addTeacher(nameCtrl.text, userCtrl.text, pinCtrl.text, '', seatCtrl.text);
                if (err != null) {
                  setLocal(() => error = err);
                  return;
                }
                final username = userCtrl.text.trim().toLowerCase().replaceAll(' ', '');
                Navigator.pop(ctx);
                _showCredentials('Teacher account created', nameCtrl.text.trim(), username, pinCtrl.text.trim());
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _resetPin(String username, String teacherName) async {
    if (!await _confirm('Reset PIN?', '$teacherName will be given a new random PIN and the old one stops working.', 'Reset PIN')) return;
    final index = appState.teachers.indexWhere((t) => t['username'] == username);
    final pin = appState.resetTeacherPin(index);
    if (pin == null || !mounted) return;
    _showCredentials('PIN reset', teacherName, username, pin);
  }

  Future<void> _delete(String username, String teacherName) async {
    if (!await _confirm('Delete $teacherName?', 'This removes the account, their subjects and any responsibilities (such as Form Master). It cannot be undone.', 'Delete')) return;
    final index = appState.teachers.indexWhere((t) => t['username'] == username);
    appState.deleteTeacher(index);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final teachers = appState.teachers;
        final provided = teachers.where((t) => t['trcn'] != 'Not Provided').length;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Staff & TRCN Compliance'),
            actions: [
              IconButton(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const _ActivityLogScreen())),
                icon: const Icon(Icons.history),
                tooltip: 'Activity log',
              ),
              IconButton(
                onPressed: () async => _printStaffList(context),
                icon: const Icon(Icons.print),
                tooltip: 'Print Staff List',
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('TRCN compliance', style: TextStyle(fontWeight: FontWeight.w800, color: ink)),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(value: teachers.isEmpty ? 0 : provided / teachers.length, minHeight: 8, borderRadius: BorderRadius.circular(8), color: teal, backgroundColor: const Color(0xFFE8ECF4)),
                      const SizedBox(height: 8),
                      Text('$provided of ${teachers.length} teachers have provided a TRCN number', style: const TextStyle(fontSize: 12, color: muted)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (teachers.isEmpty)
                const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No teachers yet. Tap "Add Teacher" to create the first account.', style: TextStyle(color: muted)))),
              for (final t in teachers) _teacherCard(t),
              const SizedBox(height: 70),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: _showAddTeacherDialog,
            backgroundColor: primary,
            icon: const Icon(Icons.person_add),
            label: const Text('Add Teacher'),
          ),
        );
      },
    );
  }

  Widget _teacherCard(Map<String, String> t) {
    final name = t['name']!;
    final username = t['username']!;
    final hasTrcn = t['trcn'] != 'Not Provided';
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(backgroundColor: const Color(0xFFEEF0FF), child: Text(name[0].toUpperCase(), style: const TextStyle(color: primary, fontWeight: FontWeight.bold))),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      Text('Seat: ${t['seat']} | Username: $username', style: const TextStyle(fontSize: 12, color: muted)),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'reset') _resetPin(username, name);
                    if (value == 'delete') _delete(username, name);
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'reset', child: Text('Reset PIN')),
                    PopupMenuItem(value: 'delete', child: Text('Delete Staff', style: TextStyle(color: Colors.red))),
                  ],
                ),
              ],
            ),
            const Divider(height: 20),
            Text('Subjects: ${t['subject']}', style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 4),
            Row(children: [
              Icon(hasTrcn ? Icons.verified : Icons.warning_amber_rounded, size: 14, color: hasTrcn ? teal : Colors.orange),
              const SizedBox(width: 4),
              Text(hasTrcn ? 'TRCN: ${t['trcn']}' : 'TRCN not provided', style: TextStyle(fontSize: 12, color: hasTrcn ? muted : Colors.orange)),
            ]),
            const SizedBox(height: 4),
            Text('Roles: ${t['responsibility']}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(side: const BorderSide(color: primary), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
                onPressed: () => showDialog<void>(context: context, builder: (_) => _ResponsibilityDialog(username: username, teacherName: name)),
                icon: const Icon(Icons.security, size: 16),
                label: const Text('Manage roles', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Administrator view of a teacher's responsibilities. Teachers claim their own
/// roles automatically; this is where the administrator can add, remove or take
/// over a role (for example a Form Master who has left).
class _ResponsibilityDialog extends StatefulWidget {
  const _ResponsibilityDialog({required this.username, required this.teacherName});
  final String username, teacherName;
  @override
  State<_ResponsibilityDialog> createState() => _ResponsibilityDialogState();
}

class _ResponsibilityDialogState extends State<_ResponsibilityDialog> {
  ResponsibilityType type = ResponsibilityType.formMaster;
  String scope = '';
  String? message;
  bool isError = false;

  void _assign() {
    final r = appState.adminAssignResponsibility(widget.username, type, scope: scope);
    setState(() {
      message = r.message;
      isError = !r.ok;
      if (r.ok) scope = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final mine = appState.responsibilitiesOf(widget.username);
    final holder = type == ResponsibilityType.formMaster && scope.isNotEmpty
        ? appState.responsibilityHolder(type, scope)
        : null;
    return AlertDialog(
      title: Text('Roles: ${widget.teacherName}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (mine.isEmpty)
              const Text('Subject Teacher only.', style: TextStyle(color: muted)),
            for (final r in mine)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(r.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                trailing: IconButton(
                  icon: const Icon(Icons.close, color: Colors.red, size: 20),
                  tooltip: 'Remove',
                  onPressed: () {
                    appState.releaseResponsibility(widget.username, r.type, scope: r.scope);
                    setState(() => message = null);
                  },
                ),
              ),
            const Divider(),
            DropdownButtonFormField<ResponsibilityType>(
              initialValue: type,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Assign role', isDense: true),
              items: [for (final t in ResponsibilityType.values) DropdownMenuItem(value: t, child: Text(t.label))],
              onChanged: (v) => setState(() {
                type = v ?? type;
                scope = '';
                message = null;
              }),
            ),
            if (type.needsScope) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey(type),
                initialValue: scope.isEmpty ? null : scope,
                isExpanded: true,
                decoration: InputDecoration(labelText: 'Which ${type.scopeLabel}?', isDense: true),
                items: [
                  for (final c in appState.scopeOptions(type))
                    DropdownMenuItem(
                      value: c,
                      child: Text(type.exclusive && appState.responsibilityHolder(type, c) != null
                          ? '$c (held by ${appState.responsibilityHolder(type, c)})'
                          : c),
                    ),
                ],
                onChanged: (v) => setState(() {
                  scope = v ?? '';
                  message = null;
                }),
              ),
            ],
            if (holder != null && holder != widget.username) ...[
              const SizedBox(height: 8),
              Text('Assigning will take this class away from $holder.', style: const TextStyle(fontSize: 12, color: Colors.deepOrange, fontWeight: FontWeight.w600)),
            ],
            if (message != null) ...[
              const SizedBox(height: 8),
              Text(message!, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isError ? Colors.red : teal)),
            ],
            const SizedBox(height: 12),
            SizedBox(width: double.infinity, child: FilledButton(onPressed: _assign, child: const Text('Assign'))),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
    );
  }
}

Future<void> _printStaffList(BuildContext context) async {
    final teachers = appState.teachers;
    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context ctx) {
          final headerStyle = pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFF17233D));
          final cellStyle = pw.TextStyle(fontSize: 10);
          final headerCellStyle = pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFF17233D));

          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.SizedBox(height: 20),
              pw.Text('Staff & TRCN Compliance Report', style: headerStyle),
              pw.SizedBox(height: 10),
              pw.Text('School: ${appState.schoolName}', style: pw.TextStyle(fontSize: 12)),
              pw.Text('Session: ${appState.currentSession} • ${appState.currentTerm}', style: pw.TextStyle(fontSize: 12)),
              pw.SizedBox(height: 20),
              pw.Table(
                columnWidths: {
                  0: pw.FlexColumnWidth(1.5),
                  1: pw.FlexColumnWidth(3),
                  2: pw.FlexColumnWidth(2.5),
                  3: pw.FlexColumnWidth(2),
                },
                children: [
                  pw.TableRow(
                    decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFE8ECF4)),
                    children: [
                      pw.Text('No', style: headerCellStyle),
                      pw.Text('Teacher Name', style: headerCellStyle),
                      pw.Text('TRCN', style: headerCellStyle),
                      pw.Text('Subject', style: headerCellStyle),
                    ],
                  ),
                  ...List.generate(teachers.length, (i) {
                    final t = teachers[i];
                    return pw.TableRow(
                      children: [
                        pw.Text('${i + 1}', style: cellStyle),
                        pw.Text(t['name'] ?? '', style: cellStyle),
                        pw.Text(t['trcn'] ?? 'Not provided', style: cellStyle),
                        pw.Text(t['subject'] ?? '', style: cellStyle),
                      ],
                    );
                  }),
                ],
              ),
              pw.SizedBox(height: 20),
              pw.Text(
                'Report generated ${DateTime.now().toString().split(" ").first} • ${teachers.length} teachers',
                style: pw.TextStyle(fontSize: 10, color: PdfColors.grey),
              ),
            ],
          );
        }
      ),
    );

    final bytes = await pdf.save();

    // Use the print service to print or save the PDF
    final printed = await printOrSavePdf(bytes, 'staff_trcn_compliance_${DateTime.now().millisecondsSinceEpoch}.pdf');

    if (context.mounted) {
      if (printed.message != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(printed.message!)),
        );
      } else if (printed.path != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('PDF saved to: ${printed.path}')),
        );
      } else if (printed.dialogOpened) {
        // Android print dialog was opened
      }
    }
  }

  class _ActivityLogScreen extends StatelessWidget {
  const _ActivityLogScreen();

  String _when(DateTime d) =>
      '${d.day}/${d.month}/${d.year} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final log = appState.activityLog;
        return Scaffold(
          appBar: AppBar(title: const Text('Activity Log')),
          body: log.isEmpty
              ? const Center(child: Text('Nothing has happened yet.', style: TextStyle(color: muted)))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: log.length,
                  itemBuilder: (context, i) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      dense: true,
                      title: Text(log[i].action),
                      subtitle: Text('${_when(log[i].at)} • ${log[i].actor}', style: const TextStyle(fontSize: 11, color: muted)),
                    ),
                  ),
                ),
        );
      },
    );
  }
}
