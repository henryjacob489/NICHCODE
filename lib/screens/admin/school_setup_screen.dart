import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/signature_scanner.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/assessment.dart';
import '../../models/models.dart';
import '../../providers/app_state.dart';

class AdminSchoolSetupScreen extends StatefulWidget {
  const AdminSchoolSetupScreen({super.key});
  @override
  State<AdminSchoolSetupScreen> createState() => _AdminSchoolSetupScreenState();
}

class _AdminSchoolSetupScreenState extends State<AdminSchoolSetupScreen> {
  // Bumped to rebuild the calendar dropdowns if a switch is cancelled.
  int _calendarRev = 0;

  static String _fmtDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  Future<void> _pickDate(DateTime current, void Function(DateTime) onPicked) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) onPicked(picked);
  }

  Widget _dateRow(String label, DateTime value, void Function(DateTime) onPicked) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600))),
            Text(_fmtDate(value), style: const TextStyle(fontWeight: FontWeight.w800)),
            TextButton(onPressed: () => _pickDate(value, onPicked), child: const Text('Change')),
          ],
        ),
      );

  static const _labels = ['CA1', 'CA2', 'T1', 'T2', 'Exam'];

  late final TextEditingController schoolNameCtrl = TextEditingController(text: appState.schoolName);
  late final TextEditingController boundsCtrl = TextEditingController(text: appState.customBounds);
  final Map<Level, List<TextEditingController>> _scheme = {};

  // Edited locally; nothing is applied until the admin presses Save.
  bool customAssessment = appState.useCustomAssessment;
  bool customGrading = appState.useCustomGrading;
  String? _stampBase64 = appState.schoolStampBase64.isEmpty ? null : appState.schoolStampBase64;
  String? _principalSigBase64 = appState.principalSignatureBase64.isEmpty ? null : appState.principalSignatureBase64;

  @override
  void initState() {
    super.initState();
    for (final level in Level.values) {
      final s = appState.schemeFor(level);
      _scheme[level] = [s.a1, s.a2, s.t1, s.t2, s.exam].map((v) => TextEditingController(text: '$v')).toList();
    }
  }

  @override
  void dispose() {
    schoolNameCtrl.dispose();
    boundsCtrl.dispose();
    for (final list in _scheme.values) {
      for (final c in list) {
        c.dispose();
      }
    }
    super.dispose();
  }

  AssessmentScheme _schemeOf(Level level) {
    int v(int i) => int.tryParse(_scheme[level]![i].text.trim()) ?? 0;
    return AssessmentScheme(a1: v(0), a2: v(1), t1: v(2), t2: v(3), exam: v(4));
  }

  String _typeLabel(SchoolType t) => switch (t) {
        SchoolType.primary => 'Primary school',
        SchoolType.secondary => 'Secondary school (JSS and SSS)',
        SchoolType.both => 'Primary and Secondary',
      };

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

  void _toast(String message) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _addArm(String base) async {
    final arm = await showDialog<String>(
      context: context,
      builder: (_) => _AddArmDialog(base: base),
    );
    if (arm == null || !mounted) return;
    final err = appState.addClassArm(base, arm);
    _toast(err ?? 'Class added. Teachers see it after their next sync.');
  }

  Future<void> _removeArm(String base, String arm) async {
    final cls = AppState.classNameFor(base, arm);
    if (!await _confirm('Remove $cls?', 'This only works if the class has no students, results, teachers or Form Master.', 'Remove')) {
      return;
    }
    final err = appState.removeClassArm(base, arm);
    if (err != null) _toast(err);
  }

  Widget _armRow(String base) {
    final arms = appState.armsFor(base);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 80,
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(base, style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ),
        Expanded(
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final arm in arms)
                InputChip(
                  label: Text(arm),
                  onDeleted: arms.length > 1 ? () => _removeArm(base, arm) : null,
                ),
              ActionChip(
                avatar: const Icon(Icons.add, size: 16),
                label: const Text('Arm'),
                onPressed: () => _addArm(base),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _saveGrading() {
    final err = appState.saveGradingSetup(
      isCustomAssessment: customAssessment,
      isCustomGrading: customGrading,
      schemes: {for (final l in appState.activeLevels) l: _schemeOf(l)},
      cBounds: boundsCtrl.text,
    );
    _toast(err ?? 'Grading configuration saved.');
  }

  Widget _schemeEditor(Level level) {
    final s = _schemeOf(level);
    final err = s.validate();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${levelLabel(level)} limits', style: const TextStyle(fontSize: 12, color: muted, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Row(
          children: [
            for (var i = 0; i < 5; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(
                child: TextField(
                  controller: _scheme[level]![i],
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(labelText: _labels[i], isDense: true),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        Text(
          err ?? 'Total: ${s.total}  (CA ${s.caTotal} + Exam ${s.exam})',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: err == null ? teal : Colors.red),
        ),
        const SizedBox(height: 14),
      ],
    );
  }

  Widget _defaultSummary() {
    final lines = <String>[];
    for (final level in appState.activeLevels) {
      final s = AssessmentScheme.defaultFor(level);
      lines.add('${levelLabel(level)}: ${s.a1} + ${s.a2} + ${s.t1} + ${s.t2} (CA) + ${s.exam} (Exam) = ${s.total}');
    }
    return _note(lines);
  }

  Widget _note(List<String> lines) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: canvas, borderRadius: BorderRadius.circular(8)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [for (final l in lines) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(l, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)))],
        ),
      );

  Widget _gradingBody() {
    if (customGrading) {
      final scale = GradeScale.tryParse(boundsCtrl.text);
      final err = scale == null ? 'Use the form A1(70-100), B2(60-69), ...' : scale.validate();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: boundsCtrl,
            maxLines: 3,
            minLines: 2,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Grade bounds', hintText: 'A1(70-100), B2(60-69), ...', isDense: true),
          ),
          const SizedBox(height: 4),
          Text(err ?? 'Valid: covers 0 to 100 with no gaps.', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: err == null ? teal : Colors.red)),
        ],
      );
    }
    return _note([
      for (final level in appState.activeLevels)
        '${levelLabel(level)}: ${level == Level.primary ? GradeScale.primaryLettersText : GradeScale.waecText}',
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final daysLeft = appState.licenseExpiry.difference(DateTime.now()).inDays;
        final expiringSoon = daysLeft <= 30;
        final e = appState.licenseExpiry;

        return Scaffold(
          appBar: AppBar(title: const Text('School Setup')),
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: expiringSoon ? [Colors.orange.shade800, Colors.orange.shade400] : [ink, primary],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('App License Status', style: TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 15),
                    Text(daysLeft < 0 ? 'License expired' : '$daysLeft Days Remaining', style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 5),
                    Text('Expires on: ${e.day}/${e.month}/${e.year}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  ],
                ),
              ),
              const SizedBox(height: 30),

              const SectionHeading(title: 'School Identity', subtitle: 'The school code and type are set by your vendor'),
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      InfoRow(label: 'School code', value: appState.schoolCode),
                      const Divider(height: 24),
                      InfoRow(label: 'School type', value: _typeLabel(appState.schoolType)),
                      const SizedBox(height: 16),
                      TextField(
                        controller: schoolNameCtrl,
                        decoration: const InputDecoration(labelText: 'School Name', prefixIcon: Icon(Icons.school)),
                      ),
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerRight,
                        child: OutlinedButton(
                          onPressed: () {
                            appState.updateSchool(schoolName: schoolNameCtrl.text);
                            _toast('School name saved.');
                          },
                          child: const Text('Save name'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 30),

              const SectionHeading(title: 'Classes & Arms', subtitle: 'Add arms such as B or C to any class. Teachers and Form Masters then pick the arm they teach.'),
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < appState.classBases.length; i++) ...[
                        _armRow(appState.classBases[i]),
                        if (i < appState.classBases.length - 1) const Divider(height: 20),
                      ],
                      const SizedBox(height: 12),
                      const Text(
                        'A new arm starts with the same subjects as the first arm. An arm can be removed only when it has no students, results or teachers.',
                        style: TextStyle(fontSize: 11, color: muted),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 30),

              const SectionHeading(
                title: 'Official Stamp & Principal Signature',
                subtitle: 'Automatically stamped and signed on every student result sheet',
              ),
              const SizedBox(height: 10),
              SignatureCaptureCard(
                title: 'Official School Stamp',
                subtitle: 'Stamp on plain white paper and snap or upload.',
                base64Value: _stampBase64,
                kind: SignatureScanKind.stamp,
                onChanged: (value) => setState(() => _stampBase64 = value),
              ),
              const SizedBox(height: 12),
              SignatureCaptureCard(
                title: 'Principal / Headteacher Signature',
                subtitle: 'Appears in the Principal / Head Teacher sign-off section.',
                base64Value: _principalSigBase64,
                kind: SignatureScanKind.signature,
                onChanged: (value) => setState(() => _principalSigBase64 = value),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    appState.updateOfficialAssets(
                      stampBase64: _stampBase64 ?? '',
                      principalSignatureBase64: _principalSigBase64 ?? '',
                    );
                    _toast('Official stamp and Principal signature saved.');
                  },
                  icon: const Icon(Icons.save),
                  label: const Text('Save Official Stamp & Signature'),
                ),
              ),
              const SizedBox(height: 30),

              const SectionHeading(title: 'Academic Calendar Control', subtitle: 'Choose the term teachers work on, end or reopen terms, and set the real dates'),
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(color: const Color(0xFFEEF0FF), borderRadius: BorderRadius.circular(10)),
                        child: Text(
                          'Teachers and Form Masters are now working on ${appState.currentTerm}, ${appState.currentSession}'
                          '${appState.isTermActive && appState.isSessionActive ? ' (open for entry).' : ' (ended - reopen it to enter or change scores).'}\n'
                          'Switch to an earlier term to enter and compile its results; everything already entered for other terms is kept.',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      DropdownButtonFormField<String>(
                        key: ValueKey('session-${appState.currentSession}-$_calendarRev'),
                        initialValue: appState.currentSession,
                        isExpanded: true,
                        items: ['2024/2025', '2025/2026', '2026/2027', '2027/2028'].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
                        onChanged: (v) async {
                          if (v == null || v == appState.currentSession) return;
                          if (await _confirm('Switch session?', 'Teachers will work on $v. Results already entered for other sessions are kept.', 'Switch')) {
                            appState.updateSchool(session: v);
                          } else if (mounted) {
                            setState(() => _calendarRev++);
                          }
                        },
                        decoration: const InputDecoration(labelText: 'Session', prefixIcon: Icon(Icons.calendar_today)),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(child: Text(appState.isSessionActive ? 'Session is Active' : 'Session Ended', style: TextStyle(color: appState.isSessionActive ? teal : Colors.red, fontWeight: FontWeight.bold))),
                          appState.isSessionActive
                              ? OutlinedButton(
                                  onPressed: () async {
                                    if (await _confirm('End this session?', 'Teachers will no longer be able to change scores for ${appState.currentSession}.', 'End session')) {
                                      appState.updateSessionStatus(session: false);
                                    }
                                  },
                                  child: const Text('End Session', style: TextStyle(color: Colors.red)),
                                )
                              : FilledButton(onPressed: () => appState.updateSessionStatus(session: true), child: const Text('Reopen Session')),
                        ],
                      ),
                      const Divider(height: 30),
                      DropdownButtonFormField<String>(
                        key: ValueKey('term-${appState.currentTerm}-$_calendarRev'),
                        initialValue: appState.currentTerm,
                        isExpanded: true,
                        items: ['First Term', 'Second Term', 'Third Term'].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
                        onChanged: (v) async {
                          if (v == null || v == appState.currentTerm) return;
                          if (await _confirm('Switch term?', 'Teachers and Form Masters will enter and compile results for $v. Results already entered for other terms are kept.', 'Switch')) {
                            appState.updateSchool(term: v);
                          } else if (mounted) {
                            setState(() => _calendarRev++);
                          }
                        },
                        decoration: const InputDecoration(labelText: 'Term', prefixIcon: Icon(Icons.date_range)),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(child: Text(appState.isTermActive ? 'Term is Active' : 'Term Ended', style: TextStyle(color: appState.isTermActive ? teal : Colors.red, fontWeight: FontWeight.bold))),
                          appState.isTermActive
                              ? OutlinedButton(
                                  onPressed: () async {
                                    if (await _confirm('End this term?', 'Teachers will no longer be able to change scores for ${appState.currentTerm}.', 'End term')) {
                                      appState.updateSessionStatus(term: false);
                                    }
                                  },
                                  child: const Text('End Term', style: TextStyle(color: Colors.red)),
                                )
                              : FilledButton(onPressed: () => appState.updateSessionStatus(term: true), child: const Text('Reopen Term')),
                        ],
                      ),
                      const Divider(height: 30),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text('${appState.currentTerm} dates', style: const TextStyle(fontWeight: FontWeight.w900)),
                      ),
                      const SizedBox(height: 4),
                      _dateRow('Term begins', appState.termBegins, (d) => appState.setTermDates(begin: d)),
                      _dateRow('Term ends', appState.termEnds, (d) => appState.setTermDates(end: d)),
                      if (!appState.termEnds.isAfter(appState.termBegins))
                        const Padding(
                          padding: EdgeInsets.only(top: 4),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text('The end date should be after the start date.', style: TextStyle(color: Colors.red, fontSize: 12)),
                          ),
                        ),
                      const Divider(height: 30),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text('${appState.currentSession} session dates', style: const TextStyle(fontWeight: FontWeight.w900)),
                      ),
                      const SizedBox(height: 4),
                      _dateRow('Session begins', appState.sessionBegins, (d) => appState.setSessionDates(begin: d)),
                      _dateRow('Session ends', appState.sessionEnds, (d) => appState.setSessionDates(end: d)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 30),

              const SectionHeading(title: 'Grading & Assessment', subtitle: 'Shown for the levels your school offers. Applied when you press Save.'),
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('1. Assessment Structure', style: TextStyle(fontWeight: FontWeight.bold, color: ink)),
                      const SizedBox(height: 10),
                      Center(
                        child: SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment<bool>(value: false, label: Text('Standard')),
                            ButtonSegment<bool>(value: true, label: Text('Custom')),
                          ],
                          selected: {customAssessment},
                          onSelectionChanged: (s) => setState(() => customAssessment = s.first),
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (customAssessment)
                        for (final level in appState.activeLevels) _schemeEditor(level)
                      else
                        _defaultSummary(),
                      const Divider(height: 30),
                      const Text('2. Grading Scale', style: TextStyle(fontWeight: FontWeight.bold, color: ink)),
                      const SizedBox(height: 10),
                      Center(
                        child: SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment<bool>(value: false, label: Text('Default')),
                            ButtonSegment<bool>(value: true, label: Text('Custom')),
                          ],
                          selected: {customGrading},
                          onSelectionChanged: (s) => setState(() => customGrading = s.first),
                        ),
                      ),
                      const SizedBox(height: 16),
                      _gradingBody(),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _saveGrading,
                          icon: const Icon(Icons.save),
                          label: const Text('Save Grading Configuration'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Asks for the new arm's name. It owns its text box, which is only thrown away
/// once the dialog has fully closed.
class _AddArmDialog extends StatefulWidget {
  const _AddArmDialog({required this.base});
  final String base;

  @override
  State<_AddArmDialog> createState() => _AddArmDialogState();
}

class _AddArmDialogState extends State<_AddArmDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Add an arm to ${widget.base}'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(
          labelText: 'Arm',
          hintText: 'B   (or a name such as Science)',
        ),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, _controller.text), child: const Text('Add')),
      ],
    );
  }
}
