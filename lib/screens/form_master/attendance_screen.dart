import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../providers/app_state.dart';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});
  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final activeWeek = appState.currentWeek;
        final students = appState.formMasterRoster;
        return Scaffold(
          appBar: AppBar(
            title: Text('Attendance${appState.formMasterClass == null ? '' : ' • ${appState.formMasterClass}'}'),
            actions: [
              IconButton(
                icon: const Icon(Icons.history),
                tooltip: 'Attendance History',
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AttendanceHistoryScreen())),
              )
            ],
          ),
          body: Column(
            children: [
              Container(
                height: 50, color: Colors.white,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: 15,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  itemBuilder: (context, index) {
                    final weekNum = index + 1;
                    final isSelected = weekNum == activeWeek;
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                      child: ChoiceChip(
                        label: Text('Week $weekNum'),
                        selected: isSelected,
                        onSelected: (val) { appState.setCurrentWeek(weekNum); },
                        selectedColor: primary,
                        labelStyle: TextStyle(color: isSelected ? Colors.white : ink, fontWeight: FontWeight.bold),
                      ),
                    );
                  },
                ),
              ),
              Container(
                color: Colors.white,
                padding: const EdgeInsets.only(bottom: 8),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.calendar_view_week, size: 18),
                        label: Text('Week $activeWeek Summary'),
                        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AttendanceWeekSummaryScreen(week: activeWeek))),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.summarize_outlined, size: 18),
                        label: const Text('Term Summary'),
                        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AttendanceTermSummaryScreen())),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.groups_outlined, size: 18),
                        label: const Text('Student Totals'),
                        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AttendanceStudentTotalsScreen(week: activeWeek))),
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
                color: const Color(0xFFE8EAF6),
                child: const Row(
                  children: [
                    Expanded(flex: 3, child: Text('Student', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                    Expanded(child: Text('Mon', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                    Expanded(child: Text('Tue', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                    Expanded(child: Text('Wed', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                    Expanded(child: Text('Thu', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                    Expanded(child: Text('Fri', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: students.length,
                  itemBuilder: (context, index) {
                    final student = students[index];
                    final admNo = student['admission'];
                    final weekData = appState.weeklyAttendance[activeWeek]?[admNo] ?? {'Mon': null, 'Tue': null, 'Wed': null, 'Thu': null, 'Fri': null};
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8.0),
                        child: Row(
                          children: [
                            Expanded(flex: 3, child: Padding(padding: const EdgeInsets.only(left: 12), child: Text(student['name'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)))),
                            _buildSquareToggle(activeWeek, admNo, 'Mon', weekData['Mon']),
                            _buildSquareToggle(activeWeek, admNo, 'Tue', weekData['Tue']),
                            _buildSquareToggle(activeWeek, admNo, 'Wed', weekData['Wed']),
                            _buildSquareToggle(activeWeek, admNo, 'Thu', weekData['Thu']),
                            _buildSquareToggle(activeWeek, admNo, 'Fri', weekData['Fri']),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              Container(
                padding: const EdgeInsets.all(16),
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    appState.saveWeekAttendance(activeWeek);
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Week $activeWeek attendance saved! Unmarked days marked absent.')));
                  },
                  child: Text('Save Week $activeWeek Attendance'),
                ),
              )
            ],
          ),
        );
      },
    );
  }

  Widget _buildSquareToggle(int week, String admNo, String day, bool? isPresent) {
    return Expanded(
      child: GestureDetector(
        onTap: () => appState.toggleAttendance(week, admNo, day),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          height: 36,
          decoration: BoxDecoration(
            color: isPresent == true ? teal : (isPresent == false ? Colors.red : Colors.transparent),
            border: Border.all(color: isPresent == null ? Colors.grey.shade400 : (isPresent == true ? teal : Colors.red), width: 1.5),
            borderRadius: BorderRadius.circular(6),
          ),
          child: isPresent == true
              ? const Icon(Icons.check, color: Colors.white, size: 20)
              : isPresent == false
                  ? const Icon(Icons.close, color: Colors.white, size: 20)
                  : null,
        ),
      ),
    );
  }
}

class AttendanceHistoryScreen extends StatelessWidget {
  const AttendanceHistoryScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final weeks = appState.weeklyAttendance.keys.toList()..sort();
        return Scaffold(
          appBar: AppBar(title: const Text('Attendance History')),
          body: weeks.isEmpty
              ? const Center(child: Text('No attendance history available.'))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: weeks.length,
                  itemBuilder: (context, index) {
                    final week = weeks[index];
                    final weekData = appState.weeklyAttendance[week]!;
                    int totalPresent = 0;
                    int totalAbsent = 0;
                    for (var studentData in weekData.values) {
                      studentData.forEach((day, status) {
                        if (status == true) totalPresent++;
                        if (status == false) totalAbsent++;
                      });
                    }
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: const Color(0xFFEEF0FF),
                          child: Text('W$week', style: const TextStyle(color: primary, fontWeight: FontWeight.bold)),
                        ),
                        title: Text('Week $week', style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('Total Present: $totalPresent | Total Absent: $totalAbsent'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () {
                          appState.setCurrentWeek(week);
                          Navigator.pop(context);
                        },
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Register calculations (the same sums a paper attendance register asks for).
//
// One mark per pupil per day: tick = present, cross = absent.
// A day counts as "school open" when at least one pupil was present, so a
// holiday (everybody absent / nothing marked) is never counted as a school day.
// ---------------------------------------------------------------------------

const List<String> _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri'];

bool _isGirl(Map<String, dynamic> s) =>
    '${s['gender'] ?? ''}'.trim().toLowerCase().startsWith('f');
bool _isBoy(Map<String, dynamic> s) =>
    '${s['gender'] ?? ''}'.trim().toLowerCase().startsWith('m');

String _num(num v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

class _DayStats {
  int boys = 0, girls = 0, other = 0, absent = 0;
  int get present => boys + girls + other;
  bool get open => present > 0;
}

class _WeekStats {
  _WeekStats(this.week, this.students) {
    for (final s in students) {
      if (_isGirl(s)) {
        girlsOnRoll++;
      } else if (_isBoy(s)) {
        boysOnRoll++;
      }
    }
    onRoll = students.length;
    for (final day in _days) {
      final d = _DayStats();
      for (final s in students) {
        final v = appState.weeklyAttendance[week]?['${s['admission']}']?[day];
        if (v == true) {
          if (_isGirl(s)) {
            d.girls++;
          } else if (_isBoy(s)) {
            d.boys++;
          } else {
            d.other++;
          }
        } else if (v == false) {
          d.absent++;
        }
      }
      days[day] = d;
    }
  }

  final int week;
  final List<Map<String, dynamic>> students;
  int boysOnRoll = 0, girlsOnRoll = 0, onRoll = 0;
  final Map<String, _DayStats> days = {};

  int get boys => days.values.fold(0, (a, d) => a + d.boys);
  int get girls => days.values.fold(0, (a, d) => a + d.girls);
  int get total => days.values.fold(0, (a, d) => a + d.present);
  int get absent => days.values.fold(0, (a, d) => a + d.absent);
  int get open => days.values.where((d) => d.open).length;
  double get average => open == 0 ? 0 : total / open;
  double get percent => (open == 0 || onRoll == 0) ? 0 : average / onRoll * 100;
}

List<_WeekStats> _termWeeks(List<Map<String, dynamic>> students) {
  final weeks = appState.weeklyAttendance.keys.toList()..sort();
  return [for (final w in weeks) _WeekStats(w, students)].where((w) => w.open > 0).toList();
}

String _termLabel() => '${appState.currentTerm} • ${appState.currentSession}';

Widget _statCard(String label, String value, {String? sub}) => Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 11, color: muted, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: ink)),
            if (sub != null) Text(sub, style: const TextStyle(fontSize: 11, color: muted)),
          ],
        ),
      ),
    );

Widget _statGrid(List<Widget> cards) => LayoutBuilder(
      builder: (context, c) {
        final w = (c.maxWidth - 10) / 2;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [for (final card in cards) SizedBox(width: w, child: card)],
        );
      },
    );

Widget _sectionTitle(String t) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Text(t, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
    );

Widget _dataTable(List<String> headers, List<List<String>> rows, {List<String>? footer}) {
  Widget cell(String t, {bool bold = false, bool left = false}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Text(
          t,
          textAlign: left ? TextAlign.left : TextAlign.center,
          style: TextStyle(fontSize: 12, fontWeight: bold ? FontWeight.w800 : FontWeight.w500),
        ),
      );
  TableRow row(List<String> cells, {bool bold = false, Color? color}) => TableRow(
        decoration: color == null ? null : BoxDecoration(color: color),
        children: [for (var i = 0; i < cells.length; i++) cell(cells[i], bold: bold, left: i == 0)],
      );
  return SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 320),
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        border: TableBorder.all(color: Colors.grey.shade300),
        children: [
          row(headers, bold: true, color: const Color(0xFFE8EAF6)),
          for (final r in rows) row(r),
          if (footer != null) row(footer, bold: true, color: const Color(0xFFF1F3F9)),
        ],
      ),
    ),
  );
}

class AttendanceWeekSummaryScreen extends StatelessWidget {
  const AttendanceWeekSummaryScreen({super.key, required this.week});
  final int week;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final st = _WeekStats(week, appState.formMasterRoster);
        return Scaffold(
          appBar: AppBar(title: Text('Week $week Summary')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('${appState.formMasterClass ?? ''} • ${_termLabel()}', style: const TextStyle(color: muted, fontSize: 12)),
              _sectionTitle('Number on roll'),
              _statGrid([
                _statCard('Boys', '${st.boysOnRoll}'),
                _statCard('Girls', '${st.girlsOnRoll}'),
                _statCard('Total on roll', '${st.onRoll}'),
                _statCard('Times school open', '${st.open}', sub: 'days with at least one pupil present'),
              ]),
              _sectionTitle('Daily attendance'),
              _dataTable(
                ['Day', 'Boys', 'Girls', 'Present', 'Absent'],
                [
                  for (final d in _days)
                    [d, '${st.days[d]!.boys}', '${st.days[d]!.girls}', '${st.days[d]!.present}', '${st.days[d]!.absent}'],
                ],
                footer: ['Total', '${st.boys}', '${st.girls}', '${st.total}', '${st.absent}'],
              ),
              _sectionTitle('Result for the week'),
              _statGrid([
                _statCard('Total attendances', '${st.total}', sub: 'Boys ${st.boys} • Girls ${st.girls}'),
                _statCard('Average daily attendance', _num(st.average)),
                _statCard('Average attendance', '${_num(st.percent)}%', sub: 'of ${st.onRoll} on roll'),
                _statCard('Total absences', '${st.absent}'),
              ]),
              const SizedBox(height: 12),
              const Text(
                'Unmarked days are not counted until you save the week. Saving marks every unmarked day as absent, and a day with nobody present is treated as a holiday.',
                style: TextStyle(fontSize: 11, color: muted),
              ),
            ],
          ),
        );
      },
    );
  }
}

class AttendanceTermSummaryScreen extends StatelessWidget {
  const AttendanceTermSummaryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final students = appState.formMasterRoster;
        final weeks = _termWeeks(students);
        final boys = weeks.fold(0, (a, w) => a + w.boys);
        final girls = weeks.fold(0, (a, w) => a + w.girls);
        final total = weeks.fold(0, (a, w) => a + w.total);
        final open = weeks.fold(0, (a, w) => a + w.open);
        final onRoll = students.length;
        final avg = open == 0 ? 0.0 : total / open;
        final pct = (open == 0 || onRoll == 0) ? 0.0 : avg / onRoll * 100;
        return Scaffold(
          appBar: AppBar(title: const Text('Term Summary')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('${appState.formMasterClass ?? ''} • ${_termLabel()}', style: const TextStyle(color: muted, fontSize: 12)),
              _sectionTitle('For the term'),
              _statGrid([
                _statCard('Total attendances for term', '$total'),
                _statCard('Total times school was open', '$open'),
                _statCard('Average attendance for term', _num(avg), sub: '${_num(pct)}% of $onRoll on roll'),
                _statCard('Boys and Girls', '$boys / $girls', sub: 'total attendance of boys / girls'),
              ]),
              _sectionTitle('Weekly totals'),
              weeks.isEmpty
                  ? const Text('No attendance has been saved for this term yet.', style: TextStyle(color: muted))
                  : _dataTable(
                      ['Week', 'Open', 'Boys', 'Girls', 'Total', 'Avg %'],
                      [
                        for (final w in weeks)
                          ['${w.week}', '${w.open}', '${w.boys}', '${w.girls}', '${w.total}', _num(w.percent)],
                      ],
                      footer: ['Term', '$open', '$boys', '$girls', '$total', _num(pct)],
                    ),
              const SizedBox(height: 12),
              const Text(
                'Each term keeps its own register. Switch term in School Setup to see another term.',
                style: TextStyle(fontSize: 11, color: muted),
              ),
            ],
          ),
        );
      },
    );
  }
}

class AttendanceStudentTotalsScreen extends StatelessWidget {
  const AttendanceStudentTotalsScreen({super.key, required this.week});
  final int week;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final students = appState.formMasterRoster;
        final weeks = _termWeeks(students);
        final termOpen = weeks.fold(0, (a, w) => a + w.open);
        int countFor(String adm, int wk) {
          final data = appState.weeklyAttendance[wk]?[adm];
          if (data == null) return 0;
          return data.values.where((v) => v == true).length;
        }

        final rows = <List<String>>[];
        for (var i = 0; i < students.length; i++) {
          final s = students[i];
          final adm = '${s['admission']}';
          final weekTotal = countFor(adm, week);
          final termTotal = appState.weeklyAttendance.keys.fold(0, (a, w) => a + countFor(adm, w));
          final pct = termOpen == 0 ? 0.0 : termTotal / termOpen * 100;
          rows.add([
            '${i + 1}. ${s['name']}',
            _isGirl(s) ? 'F' : (_isBoy(s) ? 'M' : '-'),
            '$weekTotal',
            '$termTotal',
            '${_num(pct)}%',
          ]);
        }
        return Scaffold(
          appBar: AppBar(title: const Text('Student Totals')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('${appState.formMasterClass ?? ''} • ${_termLabel()}', style: const TextStyle(color: muted, fontSize: 12)),
              const SizedBox(height: 10),
              students.isEmpty
                  ? const Text('No students in this class yet.', style: TextStyle(color: muted))
                  : _dataTable(['Student', 'Sex', 'Week $week', 'Term', '% of days'], rows),
              const SizedBox(height: 12),
              Text(
                'Week = attendances in week $week. Term = attendances in the whole term. % of days = term attendances out of $termOpen days school was open.',
                style: const TextStyle(fontSize: 11, color: muted),
              ),
            ],
          ),
        );
      },
    );
  }
}
