import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../providers/app_state.dart';
import '../../core/print_service.dart';

String _two(int value) => value.toString().padLeft(2, '0');
String _timeLabel(TimeOfDay time) => '${_two(time.hour)}:${_two(time.minute)}';
String _dateLabel(DateTime date) => '${date.day}/${date.month}/${date.year}';

const List<String> _dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri'];

int _minutes(String hhmm) {
  final parts = hhmm.split(':');
  return (int.tryParse(parts.first) ?? 0) * 60 + (int.tryParse(parts.last) ?? 0);
}

String _fromMinutes(int total) {
  final int m = total < 0 ? 0 : (total > 23 * 60 + 59 ? 23 * 60 + 59 : total);
  return '${_two(m ~/ 60)}:${_two(m % 60)}';
}

/// Create examination timetables and publish them.
///
/// One entry is a subject paper sitting on a date, for one or more classes. The
/// admin saves drafts, the app flags overlapping papers for a shared class, and
/// publishing makes it visible to teachers (through the school's own data) and
/// to parents (through the portal).
class AdminExamTimetableScreen extends StatefulWidget {
  const AdminExamTimetableScreen({super.key});
  @override
  State<AdminExamTimetableScreen> createState() => _AdminExamTimetableScreenState();
}

/// One paper inside a grid cell (a class can sit several papers in one day).
class _GridPaper {
  _GridPaper({this.subject = '', this.start = '09:00', this.end = '11:00'});
  String subject;
  String start; // 'HH:MM'
  String end; // 'HH:MM'
  _GridPaper copy() => _GridPaper(subject: subject, start: start, end: end);
}

class _GridCell {
  _GridCell({
    required this.className,
    required this.weekIndex,
    required this.dayIndex,
    List<_GridPaper>? papers,
  }) : papers = papers ?? <_GridPaper>[];
  final String className;
  final int weekIndex;
  final int dayIndex;
  List<_GridPaper> papers;
}

class _AdminExamTimetableScreenState extends State<AdminExamTimetableScreen> with SingleTickerProviderStateMixin {
  final _title = TextEditingController();
  final _session = TextEditingController(text: appState.currentSession);
  late String _term = appState.currentTerm;
  final List<TimetableEntry> _entries = [];
  late final TabController _tabController;

  // Grid view state
  int _gridWeeks = 2;
  final List<_GridCell> _gridCells = [];
  DateTime? _gridStartDate;
  DateTime? _examStart; // Monday of the first exam week

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _initGrid();
  }

  @override
  void dispose() {
    _title.dispose();
    _session.dispose();
    _tabController.dispose();
    super.dispose();
  }

  static DateTime _mondayOf(DateTime d) {
    final day = DateTime(d.year, d.month, d.day);
    return DateTime(day.year, day.month, day.day - (day.weekday - 1));
  }

  static DateTime _mondayOnOrAfter(DateTime d) {
    final day = DateTime(d.year, d.month, d.day);
    return DateTime(day.year, day.month, day.day + (8 - day.weekday) % 7);
  }

  DateTime _dateOf(int weekIndex, int dayIndex) {
    final s = _gridStartDate!;
    return DateTime(s.year, s.month, s.day + weekIndex * 7 + dayIndex);
  }

  void _initGrid({bool keep = false}) {
    final old = keep ? List<_GridCell>.of(_gridCells) : <_GridCell>[];
    _gridCells.clear();
    // Weeks always start on a Monday, so Friday papers never fall on a weekend.
    _examStart ??= _mondayOnOrAfter(appState.termBegins);
    _gridStartDate = _examStart;

    for (final cls in appState.availableClasses) {
      for (int w = 0; w < _gridWeeks; w++) {
        for (int d = 0; d < 5; d++) { // Mon-Fri
          final prev = old.indexWhere(
              (c) => c.className == cls && c.weekIndex == w && c.dayIndex == d);
          _gridCells.add(_GridCell(
            className: cls,
            weekIndex: w,
            dayIndex: d,
            papers: prev >= 0 ? old[prev].papers : null,
          ));
        }
      }
    }
  }

  Future<void> _pickExamStart() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _gridStartDate ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
    if (picked == null) return;
    setState(() {
      _examStart = _mondayOf(picked);
      _initGrid(keep: true);
    });
  }

  List<String> _subjectsForClass(String className) {
    return appState.subjectListFor(className);
  }

  void _updateGridWeeks(int weeks) {
    if (weeks < 1 || weeks > 4) return;
    setState(() {
      _gridWeeks = weeks;
      _initGrid(keep: true);
    });
  }

  Future<void> _openCell(String className, int weekIndex, int dayIndex) async {
    final idx = _gridCells.indexWhere((c) =>
        c.className == className && c.weekIndex == weekIndex && c.dayIndex == dayIndex);
    if (idx < 0) return;
    final result = await showDialog<List<_GridPaper>>(
      context: context,
      builder: (_) => _CellPapersDialog(
        title: '$className - ${_dayNames[dayIndex]} ${_dateLabel(_dateOf(weekIndex, dayIndex))}',
        subjects: _subjectsForClass(className),
        initial: _gridCells[idx].papers,
      ),
    );
    if (result == null || !mounted) return;
    setState(() => _gridCells[idx].papers = result);
  }

  /// Every paper in the grid as a timetable entry, in date and time order.
  List<TimetableEntry> _entriesFromGrid() {
    final out = <TimetableEntry>[];
    for (final cell in _gridCells) {
      final date = _dateOf(cell.weekIndex, cell.dayIndex);
      for (final p in cell.papers) {
        if (p.subject.trim().isEmpty) continue;
        out.add(TimetableEntry(
          subject: p.subject.trim(),
          classes: [cell.className],
          date: date,
          startTime: p.start,
          endTime: p.end,
          venue: '',
          notes: '',
        ));
      }
    }
    out.sort((a, b) {
      final byDate = a.date.compareTo(b.date);
      if (byDate != 0) return byDate;
      final byTime = a.startTime.compareTo(b.startTime);
      if (byTime != 0) return byTime;
      return a.classes.first.compareTo(b.classes.first);
    });
    return out;
  }

  void _saveGrid({required bool publish}) {
    if (_title.text.trim().isEmpty) {
      _toast('Give the timetable a title, for example "First Term Examination".');
      return;
    }
    if (_gridStartDate == null) {
      _toast('Could not determine the exam start date.');
      return;
    }

    final entries = _entriesFromGrid();
    if (entries.isEmpty) {
      _toast('Add at least one examination paper in the grid.');
      return;
    }

    final clash = appState.firstTimetableClash(entries);
    if (clash != null) {
      _toast(clash);
      return;
    }

    final timetable = ExamTimetable(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      title: _title.text.trim(),
      session: _session.text.trim().isEmpty ? appState.currentSession : _session.text.trim(),
      term: _term,
      entries: entries,
    );
    final error = appState.addTimetable(timetable);
    if (error != null) {
      _toast(error);
      return;
    }
    if (publish) {
      final publishError = appState.publishTimetable(timetable.id);
      if (publishError != null) {
        _toast(publishError);
        return;
      }
    }
    setState(() {
      _entries.clear();
      _title.clear();
      _initGrid();
    });
    _toast(
      publish ? 'Published to teachers and parents.' : 'Saved as a draft.',
      ok: true,
    );
  }

  void _toast(String message, {bool ok = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: ok ? teal : null,
    ));
  }

  Future<void> _printTimetablePdf() async {
    if (_gridStartDate == null) {
      _toast('Could not determine the exam start date.');
      return;
    }
    final entries = _entriesFromGrid();
    if (entries.isEmpty) {
      _toast('No examination subjects selected in the grid.');
      return;
    }

    final clash = appState.firstTimetableClash(entries);
    if (clash != null) {
      _toast(clash);
      return;
    }

    final pdfBytes = await _generateTimetablePdfBytes(entries);
    final result = await printOrSavePdf(
      pdfBytes,
      '${_title.text.trim().isEmpty ? 'Examination' : _title.text.trim()}_Timetable',
    );

    if (result.path != null) {
      _toast('PDF saved: ${result.path}');
    } else if (result.dialogOpened) {
      _toast('Print dialog opened on device');
    } else {
      _toast('PDF saved to documents folder');
    }
  }

  /// A real PDF: one table per class, one row per exam day, with every paper
  /// of that day (time and subject) listed in that row.
  Future<Uint8List> _generateTimetablePdfBytes(List<TimetableEntry> entries) async {
    String clean(String s) => s.replaceAll(RegExp(r'[^\x20-\x7E]'), '-');
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    pw.Widget cell(String text, {bool bold = false}) => pw.Padding(
          padding: const pw.EdgeInsets.all(4),
          child: pw.Text(
            clean(text),
            style: pw.TextStyle(fontSize: 9, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal),
          ),
        );

    final byClass = <String, Map<DateTime, List<TimetableEntry>>>{};
    for (final e in entries) {
      byClass
          .putIfAbsent(e.classes.first, () => <DateTime, List<TimetableEntry>>{})
          .putIfAbsent(e.date, () => <TimetableEntry>[])
          .add(e);
    }
    final classNames = byClass.keys.toList()..sort();

    final doc = pw.Document(title: clean(_title.text.trim()));
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          pw.Text(clean(appState.schoolName),
              style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
          pw.Text(clean(_title.text.trim().isEmpty ? 'Examination Timetable' : _title.text.trim()),
              style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
          pw.Text(clean('${_session.text.trim()} - $_term'), style: const pw.TextStyle(fontSize: 10)),
          pw.SizedBox(height: 10),
          for (final cls in classNames) ...[
            pw.SizedBox(height: 8),
            pw.Text(clean(cls), style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 3),
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey600, width: 0.5),
              columnWidths: {
                0: const pw.FlexColumnWidth(2),
                1: const pw.FlexColumnWidth(6),
              },
              children: [
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: PdfColors.grey300),
                  children: [cell('Date', bold: true), cell('Papers (time and subject)', bold: true)],
                ),
                for (final day in (byClass[cls]!.keys.toList()..sort()))
                  pw.TableRow(
                    children: [
                      cell('${weekdays[day.weekday - 1]} ${_dateLabel(day)}'),
                      cell(
                        (byClass[cls]![day]!..sort((a, b) => a.startTime.compareTo(b.startTime)))
                            .map((e) => '${e.startTime}-${e.endTime}  ${e.subject}')
                            .join('\n'),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ],
      ),
    );
    return doc.save();
  }

  Future<void> _addPaper() async {
    final entry = await showDialog<TimetableEntry>(
      context: context,
      builder: (_) => const _PaperDialog(),
    );
    if (entry == null) return;
    final clash = appState.firstTimetableClash([..._entries, entry]);
    if (clash != null) {
      _toast(clash);
      return;
    }
    setState(() => _entries.add(entry));
  }

  void _save({required bool publish}) {
    if (_title.text.trim().isEmpty) {
      _toast('Give the timetable a title, for example "First Term Examination".');
      return;
    }
    if (_entries.isEmpty) {
      _toast('Add at least one examination paper.');
      return;
    }
    final timetable = ExamTimetable(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      title: _title.text.trim(),
      session: _session.text.trim().isEmpty ? appState.currentSession : _session.text.trim(),
      term: _term,
      entries: List<TimetableEntry>.of(_entries),
    );
    final error = appState.addTimetable(timetable);
    if (error != null) {
      _toast(error);
      return;
    }
    if (publish) {
      final publishError = appState.publishTimetable(timetable.id);
      if (publishError != null) {
        _toast(publishError);
        return;
      }
    }
    setState(() {
      _entries.clear();
      _title.clear();
    });
    _toast(
      publish ? 'Published to teachers and parents.' : 'Saved as a draft.',
      ok: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: const Text('Examination Timetable'),
          bottom: TabBar(
            controller: _tabController,
            tabs: const [
              Tab(text: 'List View', icon: Icon(Icons.list)),
              Tab(text: 'Grid View', icon: Icon(Icons.grid_view)),
            ],
          ),
        ),
        body: TabBarView(
          controller: _tabController,
          children: [
            _listView(),
            _gridView(),
          ],
        ),
      ),
    );
  }

  Widget _listView() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ..._buildForm(),
        const SizedBox(height: 24),
        const Text('Timetables',
            style: TextStyle(fontWeight: FontWeight.w900, color: ink, fontSize: 15)),
        const SizedBox(height: 8),
        if (appState.timetables.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No timetable yet. Create one above.',
                  style: TextStyle(color: muted, fontSize: 12)),
            ),
          ),
        ...appState.timetables.map(_timetableCard),
        const SizedBox(height: 60),
      ],
    );
  }

  Widget _gridView() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ..._buildGridForm(),
        const SizedBox(height: 16),
        _buildGrid(),
        const SizedBox(height: 60),
      ],
    );
  }

  List<Widget> _buildForm() {
    final classes = appState.availableClasses;
    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('New timetable',
                  style: TextStyle(fontWeight: FontWeight.w900, color: ink)),
              const SizedBox(height: 12),
              TextField(
                controller: _title,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  hintText: 'First Term Examination',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _session,
                      decoration: const InputDecoration(labelText: 'Session'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('term-$_term'),
                      initialValue: _term,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Term'),
                      items: const ['First Term', 'Second Term', 'Third Term']
                          .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                          .toList(),
                      onChanged: (value) => setState(() => _term = value ?? _term),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_entries.isEmpty)
                const Text('No papers added yet.',
                    style: TextStyle(fontSize: 12, color: muted)),
              for (var i = 0; i < _entries.length; i++)
                _entryRow(_entries[i], i, classes),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _addPaper,
                icon: const Icon(Icons.add),
                label: const Text('Add examination paper'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _entries.isEmpty ? null : () => _save(publish: false),
                      child: const Text('Save draft'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: _entries.isEmpty ? null : () => _save(publish: true),
                      child: const Text('Publish'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ];
  }

  List<Widget> _buildGridForm() {
    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Examination Grid Schedule',
                  style: TextStyle(fontWeight: FontWeight.w900, color: ink)),
              const SizedBox(height: 12),
              TextField(
                controller: _title,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  hintText: 'First Term Examination',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _session,
                      decoration: const InputDecoration(labelText: 'Session'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('grid-term-$_term'),
                      initialValue: _term,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Term'),
                      items: const ['First Term', 'Second Term', 'Third Term']
                          .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                          .toList(),
                      onChanged: (value) => setState(() => _term = value ?? _term),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('Number of weeks:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  ChoiceChip(
                    label: const Text('2 weeks'),
                    selected: _gridWeeks == 2,
                    onSelected: (selected) => selected ? _updateGridWeeks(2) : null,
                  ),
                  ChoiceChip(
                    label: const Text('3 weeks'),
                    selected: _gridWeeks == 3,
                    onSelected: (selected) => selected ? _updateGridWeeks(3) : null,
                  ),
                  ChoiceChip(
                    label: const Text('4 weeks'),
                    selected: _gridWeeks == 4,
                    onSelected: (selected) => selected ? _updateGridWeeks(4) : null,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Expanded(
                    child: Text('Exams start (Monday):', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
                  Text(_dateLabel(_gridStartDate ?? DateTime.now()), style: const TextStyle(fontWeight: FontWeight.w800)),
                  TextButton(onPressed: _pickExamStart, child: const Text('Change')),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Tap a cell to choose the subjects (one or several, each with its own time) for that class and day. Empty cells are skipped.',
                style: TextStyle(fontSize: 12, color: muted),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _saveGrid(publish: false),
                      child: const Text('Save draft'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => _saveGrid(publish: true),
                      child: const Text('Publish'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        // Build PDF from grid entries and print/save
                        await _printTimetablePdf();
                      },
                      child: const Text('Print/Save PDF'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _buildGrid() {
    final classes = appState.availableClasses;
    final dayNames = _dayNames;

    // Column headers: Day names repeated per week
    final headerCells = <Widget>[];
    headerCells.add(const SizedBox(width: 120));
    for (var w = 0; w < _gridWeeks; w++) {
      headerCells.add(const SizedBox(width: 16));
      for (var d = 0; d < 5; d++) {
        headerCells.add(_GridHeaderCell(text: '${dayNames[d]} W${w + 1}'));
      }
    }

    // Build rows: one row per class, each row has class label + one cell per day
    final rows = <Widget>[];
    for (final cls in classes) {
      final rowCells = <Widget>[];
      rowCells.add(_GridRowLabel(text: cls));
      for (var w = 0; w < _gridWeeks; w++) {
        rowCells.add(const SizedBox(width: 16));
        for (var d = 0; d < 5; d++) {
          final cell = _gridCells.firstWhere(
            (c) => c.className == cls && c.weekIndex == w && c.dayIndex == d,
            orElse: () => _GridCell(className: cls, weekIndex: w, dayIndex: d),
          );
          rowCells.add(
            _GridCellWidget(
              papers: cell.papers,
              onTap: () => _openCell(cls, w, d),
            ),
          );
        }
      }
      rows.add(Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: rowCells,
      ));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: headerCells,
              ),
              const SizedBox(height: 6),
              ...rows,
            ],
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          'Tap a cell to add one or more papers for that class on that day, '
          'each with its own time. Leave a cell empty for no examination.',
          style: TextStyle(fontSize: 11, color: muted, fontStyle: FontStyle.italic),
        ),
      ],
    );
  }

  Widget _entryRow(TimetableEntry entry, int index, List<String> classes) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${entry.subject} • ${entry.startTime}-${entry.endTime}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  Text(
                    '${entry.dateLabel}${entry.venue.isEmpty ? '' : ' • ${entry.venue}'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: muted),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (final c in entry.classes)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEEF0FF),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(c, style: const TextStyle(fontSize: 10, color: primary)),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Remove',
              icon: const Icon(Icons.close, size: 18, color: Colors.red),
              onPressed: () => setState(() => _entries.removeAt(index)),
            ),
          ],
        ),
      );

  Widget _timetableCard(ExamTimetable timetable) => Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      timetable.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _statusChip(timetable),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${timetable.session} • ${timetable.term} • '
                '${timetable.entries.length} paper${timetable.entries.length == 1 ? '' : 's'}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: muted),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  TextButton.icon(
                    onPressed: () {
                      final error = appState.publishTimetable(timetable.id);
                      _toast(
                        error ?? 'Published. Parents will see it on their portal.',
                        ok: error == null,
                      );
                    },
                    icon: const Icon(Icons.publish, size: 16),
                    label: Text(timetable.published ? 'Publish update' : 'Publish'),
                  ),
                  TextButton.icon(
                    onPressed: () => appState.removeTimetable(timetable.id),
                    icon: const Icon(Icons.delete_outline, size: 16, color: Colors.red),
                    label: const Text('Delete', style: TextStyle(color: Colors.red)),
                  ),
                ],
              ),
            ],
          ),
        ),
      );

  Widget _statusChip(ExamTimetable timetable) {
    final published = timetable.published;
    final label = published
        ? (timetable.version > 1 ? 'Updated v${timetable.version}' : 'Published')
        : 'Draft';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: (published ? teal : Colors.orange).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: published ? teal : Colors.orange,
        ),
      ),
    );
  }
}

// --- Grid View Helper Widgets ---

class _GridHeaderCell extends StatelessWidget {
  const _GridHeaderCell({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 90,
      child: Center(
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: primary,
          ),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

class _GridRowLabel extends StatelessWidget {
  const _GridRowLabel({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 120,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: ink,
          ),
        ),
      ),
    );
  }
}

class _GridCellWidget extends StatelessWidget {
  const _GridCellWidget({required this.papers, required this.onTap});
  final List<_GridPaper> papers;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final filled = papers.where((p) => p.subject.isNotEmpty).toList();
    return SizedBox(
      width: 90,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
            decoration: BoxDecoration(
              color: filled.isEmpty ? null : const Color(0xFFEEF0FF),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: filled.isEmpty ? const Color(0xFFE8ECF4) : primary,
                width: filled.isEmpty ? 1 : 1.2,
              ),
            ),
            child: filled.isEmpty
                ? const Center(child: Icon(Icons.add, size: 16, color: muted))
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final p in filled.take(3))
                        Text(
                          p.subject,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
                        ),
                      if (filled.length > 3)
                        Text('+${filled.length - 3} more', style: const TextStyle(fontSize: 9, color: muted)),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// Papers of one class on one day: pick as many subjects as needed, each with
/// its own start and end time.
class _CellPapersDialog extends StatefulWidget {
  const _CellPapersDialog({
    required this.title,
    required this.subjects,
    required this.initial,
  });
  final String title;
  final List<String> subjects;
  final List<_GridPaper> initial;

  @override
  State<_CellPapersDialog> createState() => _CellPapersDialogState();
}

class _CellPapersDialogState extends State<_CellPapersDialog> {
  late final List<_GridPaper> _papers = widget.initial.map((p) => p.copy()).toList();
  String? _error;

  void _add() {
    setState(() {
      if (_papers.isEmpty) {
        _papers.add(_GridPaper());
      } else {
        final start = _minutes(_papers.last.end) + 30;
        _papers.add(_GridPaper(start: _fromMinutes(start), end: _fromMinutes(start + 120)));
      }
      _error = null;
    });
  }

  Future<void> _pickTime(_GridPaper paper, {required bool start}) async {
    final current = _minutes(start ? paper.start : paper.end);
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );
    if (picked == null) return;
    setState(() {
      final label = '${_two(picked.hour)}:${_two(picked.minute)}';
      if (start) {
        paper.start = label;
      } else {
        paper.end = label;
      }
      _error = null;
    });
  }

  void _done() {
    for (var i = 0; i < _papers.length; i++) {
      final p = _papers[i];
      if (p.subject.isEmpty) {
        setState(() => _error = 'Choose a subject for paper ${i + 1}, or remove it.');
        return;
      }
      if (_minutes(p.end) <= _minutes(p.start)) {
        setState(() => _error = 'Paper ${i + 1}: the end time must be after the start time.');
        return;
      }
    }
    final sorted = List<_GridPaper>.of(_papers)..sort((a, b) => _minutes(a.start).compareTo(_minutes(b.start)));
    for (var i = 1; i < sorted.length; i++) {
      if (_minutes(sorted[i].start) < _minutes(sorted[i - 1].end)) {
        setState(() => _error = '${sorted[i - 1].subject} and ${sorted[i].subject} overlap. Change one of the times.');
        return;
      }
    }
    Navigator.pop(context, sorted);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title, style: const TextStyle(fontSize: 16)),
      content: SizedBox(
        width: 320,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.subjects.isEmpty)
                const Text('No subjects are set for this class yet. Add them under Subjects & Assessment.',
                    style: TextStyle(fontSize: 12, color: muted)),
              if (_papers.isEmpty && widget.subjects.isNotEmpty)
                const Text('No paper yet. Tap "Add paper".', style: TextStyle(fontSize: 12, color: muted)),
              for (var i = 0; i < _papers.length; i++) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        key: ObjectKey(_papers[i]),
                        isExpanded: true,
                        isDense: true,
                        initialValue: widget.subjects.contains(_papers[i].subject) ? _papers[i].subject : null,
                        decoration: InputDecoration(labelText: 'Paper ${i + 1} subject', isDense: true),
                        items: [
                          for (final s in widget.subjects)
                            DropdownMenuItem<String>(value: s, child: Text(s, style: const TextStyle(fontSize: 13))),
                        ],
                        onChanged: (v) => setState(() {
                          _papers[i].subject = v ?? '';
                          _error = null;
                        }),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove this paper',
                      icon: const Icon(Icons.close, size: 18, color: Colors.red),
                      onPressed: () => setState(() => _papers.removeAt(i)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _pickTime(_papers[i], start: true),
                        child: Text('Start ${_papers[i].start}', style: const TextStyle(fontSize: 12)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _pickTime(_papers[i], start: false),
                        child: Text('End ${_papers[i].end}', style: const TextStyle(fontSize: 12)),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 22),
              ],
              OutlinedButton.icon(
                onPressed: widget.subjects.isEmpty ? null : _add,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add paper'),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 12)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _done, child: const Text('Done')),
      ],
    );
  }
}

/// One subject paper: subject, the classes sitting it, date, time and venue.
class _PaperDialog extends StatefulWidget {
  const _PaperDialog();
  @override
  State<_PaperDialog> createState() => _PaperDialogState();
}

class _PaperDialogState extends State<_PaperDialog> {
  final _subject = TextEditingController();
  final _venue = TextEditingController();
  final _notes = TextEditingController();
  final Set<String> _classes = {};
  DateTime? _date;
  TimeOfDay? _start;
  TimeOfDay? _end;
  String? _error;

  @override
  void dispose() {
    _subject.dispose();
    _venue.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime({required bool start}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: (start ? _start : _end) ?? const TimeOfDay(hour: 9, minute: 0),
    );
    if (picked == null) return;
    setState(() {
      if (start) {
        _start = picked;
      } else {
        _end = picked;
      }
    });
  }

  void _submit() {
    final subject = _subject.text.trim();
    if (subject.isEmpty) {
      setState(() => _error = 'Enter the subject.');
      return;
    }
    if (_classes.isEmpty) {
      setState(() => _error = 'Choose at least one class.');
      return;
    }
    if (_date == null || _start == null || _end == null) {
      setState(() => _error = 'Set the date, start time and end time.');
      return;
    }
    if (_end!.hour * 60 + _end!.minute <= _start!.hour * 60 + _start!.minute) {
      setState(() => _error = 'The end time must be after the start time.');
      return;
    }
    Navigator.pop(
      context,
      TimetableEntry(
        subject: subject,
        classes: _classes.toList()..sort(),
        date: _date!,
        startTime: _timeLabel(_start!),
        endTime: _timeLabel(_end!),
        venue: _venue.text.trim(),
        notes: _notes.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final classes = appState.availableClasses;
    return AlertDialog(
      title: const Text('Examination paper'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _subject,
              decoration: const InputDecoration(labelText: 'Subject', isDense: true),
            ),
            const SizedBox(height: 12),
            const Text('Classes sitting this paper',
                style: TextStyle(fontSize: 11, color: muted)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final c in classes)
                  FilterChip(
                    label: Text(c, style: const TextStyle(fontSize: 11)),
                    selected: _classes.contains(c),
                    onSelected: (on) => setState(() {
                      if (on) {
                        _classes.add(c);
                      } else {
                        _classes.remove(c);
                      }
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.event, size: 16),
                    label: Text(_date == null ? 'Date' : _dateLabel(_date!)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _pickTime(start: true),
                    child: Text(_start == null ? 'Start' : _timeLabel(_start!)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _pickTime(start: false),
                    child: Text(_end == null ? 'End' : _timeLabel(_end!)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _venue,
              decoration: const InputDecoration(labelText: 'Venue (optional)', isDense: true),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _notes,
              decoration: const InputDecoration(labelText: 'Notes (optional)', isDense: true),
              maxLines: 2,
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 12)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _submit, child: const Text('Add paper')),
      ],
    );
  }
}
