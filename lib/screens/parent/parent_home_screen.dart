import 'dart:io';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../../core/announcement_ticker.dart';
import '../../core/theme.dart';
import '../../data/parent_service.dart';
import '../../models/portal_models.dart';
import '../../services/pdf_service.dart';
import '../auth/login_selection_screen.dart';

/// The parent's home: their children, published results, the exam timetable and
/// school notices. Read-only, online, and limited to their own children.
class ParentHomeScreen extends StatefulWidget {
  const ParentHomeScreen({super.key});
  @override
  State<ParentHomeScreen> createState() => _ParentHomeScreenState();
}

class _ParentHomeScreenState extends State<ParentHomeScreen> {
  int _tab = 0;
  int _childIndex = 0;
  bool _loading = true;
  List<PortalResult> _results = const [];
  AttendanceSummary? _attendance;
  List<PortalNotice> _notices = const [];
  List<PortalNotification> _notifications = const [];
  int get _unreadCount => _notifications.where((n) => !n.read).length;
  List<PortalTimetable> _timetables = const [];

  ParentChild? get _child =>
      parentService.children.isEmpty ? null : parentService.children[_childIndex];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final child = _child;
    if (child == null) {
      setState(() => _loading = false);
      return;
    }
    setState(() => _loading = true);
    final results = await parentService.results(child.admissionNo);
    final attendance = await parentService.attendance(child.admissionNo);
    final notices = await parentService.notices();
    final timetables = await parentService.timetables(child.admissionNo);
    final notifications = await parentService.notifications();
    if (!mounted) return;
    setState(() {
      _results = results;
      _attendance = attendance;
      _notices = notices;
      _timetables = timetables;
      _notifications = notifications;
      _loading = false;
    });
  }

  void _selectChild(int index) {
    setState(() => _childIndex = index);
    _load();
  }

  void _signOut() {
    parentService.logout();
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginSelectionScreen()),
      (route) => false,
    );
  }

  Future<void> _changePassword() async {
    final current = TextEditingController();
    final next = TextEditingController();
    final messenger = ScaffoldMessenger.of(context);
    final error = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Change password'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: current,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Current password', isDense: true),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: next,
                obscureText: true,
                decoration: const InputDecoration(
                    labelText: 'New password (6+ characters)', isDense: true),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            onPressed: _showNotificationsSheet,
            icon: Badge(
              isLabelVisible: _unreadCount > 0,
              label: Text('$_unreadCount'),
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final failure = await parentService.changePassword(
                current: current.text,
                next: next.text,
              );
              if (ctx.mounted) Navigator.pop(ctx, failure);
            },
            child: const Text('Change'),
          ),
        ],
      ),
    );
    current.dispose();
    next.dispose();
    if (error == null) {
      messenger.showSnackBar(const SnackBar(content: Text('Password changed.')));
    } else {
      messenger.showSnackBar(SnackBar(content: Text(error)));
    }
    if (mounted) setState(() {});
  }

  Future<File?> _saveResultPdf(PortalResult result) async {
    final child = _child;
    if (child == null) return null;
    final bytes = await generateStudentResultPdf(
      schoolName: parentService.schoolName,
      studentName: child.name,
      className: result.className,
      session: result.session,
      term: result.term,
      average: result.average,
      position: result.position,
      scores: [
        for (final s in result.subjects)
          StudentScoreEntry(
            subject: s.subject,
            total: s.total,
            grade: s.grade,
            remark: s.remark,
          ),
      ],
    );
    final dir = await getApplicationDocumentsDirectory();
    final safeName = '${child.name}_${result.term}_${result.session}'
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final file = File('${dir.path}${Platform.pathSeparator}$safeName.pdf');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  Future<void> _download(PortalResult result) async {
    final file = await _saveResultPdf(result);
    if (!mounted || file == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Result PDF saved: ${file.path}')),
    );
  }

  Future<void> _share(PortalResult result) async {
    final file = await _saveResultPdf(result);
    if (!mounted || file == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('PDF ready to share: ${file.path}')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final child = _child;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Parent Dashboard', style: TextStyle(fontSize: 16)),
            Text(
              parentService.schoolName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: muted),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'password') _changePassword();
              if (value == 'logout') _signOut();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'password', child: Text('Change password')),
              PopupMenuItem(value: 'logout', child: Text('Sign out')),
            ],
          ),
        ],
      ),
      body: child == null
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No child is linked to this account yet. Ask the school to link your child.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted),
                ),
              ),
            )
          : Column(
              children: [
                if (parentService.mustChangePassword)
                  Container(
                    width: double.infinity,
                    color: const Color(0xFFFFF4E5),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'You are using the temporary password. Change it now.',
                            style: TextStyle(fontSize: 11, color: Colors.deepOrange),
                          ),
                        ),
                        TextButton(onPressed: _changePassword, child: const Text('Change')),
                      ],
                    ),
                  ),
                if (parentService.children.length > 1)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: DropdownButtonFormField<int>(
                      key: ValueKey('child-$_childIndex'),
                      initialValue: _childIndex,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Viewing',
                        prefixIcon: Icon(Icons.child_care),
                        isDense: true,
                      ),
                      items: [
                        for (var i = 0; i < parentService.children.length; i++)
                          DropdownMenuItem(
                            value: i,
                            child: Text(
                              '${parentService.children[i].name} • ${parentService.children[i].className}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) => _selectChild(value ?? 0),
                    ),
                  ),
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : IndexedStack(
                          index: _tab,
                          children: [
                            _homeTab(child),
                            _resultsTab(),
                            _timetableTab(),
                            _noticesTab(),
                          ],
                        ),
                ),
              ],
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (value) => setState(() => _tab = value),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_rounded), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.assessment_rounded), label: 'Results'),
          NavigationDestination(icon: Icon(Icons.event_note_rounded), label: 'Timetable'),
          NavigationDestination(icon: Icon(Icons.campaign_rounded), label: 'Notices'),
        ],
      ),
    );
  }

  Widget _homeTab(ParentChild child) {
    final latest = _results.isEmpty ? null : _results.first;
    final nextPaper = _timetables.isEmpty || _timetables.first.entries.isEmpty
        ? null
        : _timetables.first.entries.first;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: ink,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Welcome, ${parentService.parentName}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 4),
                Text(
                  '${parentService.children.length} child${parentService.children.length == 1 ? '' : 'ren'} linked • ${child.className}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFEEF0FF),
                child: Icon(Icons.person, color: primary),
              ),
              title: Text(child.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text('${child.className} • ${child.admissionNo}',
                  maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
          const SizedBox(height: 16),
          _sectionTitle('Attendance'),
          if (_attendance == null || _attendance!.totalDays == 0)
            _emptyCard('No attendance records have been published yet.')
          else
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    _stat('Total days', '${_attendance!.totalDays}'),
                    _stat('Present', '${_attendance!.presentDays}'),
                    _stat('Absent', '${_attendance!.absentDays}'),
                    _stat('Rate', '${_attendance!.attendanceRate.toStringAsFixed(1)}%'),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 16),
          _sectionTitle('Latest result'),
          if (latest == null)
            _emptyCard('No result has been published yet.')
          else
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${latest.term} • ${latest.session}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 16,
                      runSpacing: 8,
                      children: [
                        _stat('Average', latest.average.toStringAsFixed(1)),
                        _stat('Position', latest.position > 0 ? '${latest.position}' : '-'),
                        _stat('Subjects', '${latest.subjects.length}'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 16),
          _sectionTitle('Next examination'),
          if (nextPaper == null)
            _emptyCard('No examination timetable has been published yet.')
          else
            Card(
              child: ListTile(
                leading: const Icon(Icons.event, color: teal),
                title: Text(nextPaper.subject,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  '${_prettyDate(nextPaper.date)} • ${nextPaper.startTime} - ${nextPaper.endTime}'
                  '${nextPaper.venue.isEmpty ? '' : ' • ${nextPaper.venue}'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          const SizedBox(height: 16),
          _sectionTitle('Latest notice'),
          if (_notices.isEmpty)
            _emptyCard('No announcements yet.')
          else
            // Slides in, rotates through the latest notices, and scrolls long messages.
            AnnouncementTicker(
              items: [
                for (final n in _notices.take(6))
                  TickerItem(title: n.title, body: n.body),
              ],
            ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _resultsTab() {
    if (_results.isEmpty) {
      return _emptyPage('No results have been published for this child yet.');
    }
    final latest = _results.first;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (latest.subjects.isNotEmpty) ...[
          _subjectPerformanceChartCard(latest),
          const SizedBox(height: 12),
        ],
        for (final result in _results) _resultCard(result),
        const SizedBox(height: 16),
      ],
    );
  }

  String _shortSubjectName(String subject) {
    final trimmed = subject.trim();
    if (trimmed.length <= 7) return trimmed;
    final words = trimmed.split(RegExp(r'\s+'));
    if (words.length >= 2) {
      return words
          .take(3)
          .map((w) => w.length <= 3 ? w : w.substring(0, 3))
          .join(' ');
    }
    return '${trimmed.substring(0, 6)}.';
  }

  Widget _subjectPerformanceChartCard(PortalResult latest) {
    final subjects = latest.subjects;
    final chartWidth = (subjects.length * 56.0).clamp(280.0, 1400.0);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Subject Performance',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      color: ink,
                      fontSize: 14,
                    ),
                  ),
                ),
                Text(
                  '${latest.term} • ${latest.session}',
                  style: const TextStyle(fontSize: 11, color: muted),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 210,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: chartWidth,
                  child: BarChart(
                    BarChartData(
                      alignment: BarChartAlignment.spaceAround,
                      maxY: 100,
                      minY: 0,
                      barTouchData: BarTouchData(
                        touchTooltipData: BarTouchTooltipData(
                          getTooltipItem: (group, groupIndex, rod, rodIndex) {
                            final s = subjects[group.x.toInt()];
                            return BarTooltipItem(
                              '${s.subject}\n${s.total}/100 (${s.grade})',
                              const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 11,
                              ),
                            );
                          },
                        ),
                      ),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 28,
                            interval: 25,
                            getTitlesWidget: (value, meta) => Text(
                              '${value.toInt()}',
                              style: const TextStyle(fontSize: 10, color: muted),
                            ),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 32,
                            getTitlesWidget: (value, meta) {
                              final idx = value.toInt();
                              if (idx < 0 || idx >= subjects.length) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  _shortSubjectName(subjects[idx].subject),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: ink,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        horizontalInterval: 25,
                        getDrawingHorizontalLine: (_) => const FlLine(
                          color: Color(0xFFE8ECF4),
                          strokeWidth: 1,
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      barGroups: [
                        for (var i = 0; i < subjects.length; i++)
                          BarChartGroupData(
                            x: i,
                            barRods: [
                              BarChartRodData(
                                toY: subjects[i].total.toDouble(),
                                width: 18,
                                color: subjects[i].grade.startsWith('F')
                                    ? Colors.red
                                    : teal,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(6),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _resultCard(PortalResult result) => Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 14),
          title: Text('${result.term} • ${result.session}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
          subtitle: Text(
            'Average ${result.average.toStringAsFixed(1)}'
            '${result.position > 0 ? ' • Position ${result.position}' : ''}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: muted),
          ),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
          children: [
            for (final subject in result.subjects)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(subject.subject,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                    Text('${subject.total}/100',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: (subject.grade.startsWith('F') ? Colors.red : teal)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        subject.grade,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: subject.grade.startsWith('F') ? Colors.red : teal,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (result.remarks.values.any((v) => v.trim().isNotEmpty)) ...[
              const Divider(),
              for (final entry in result.remarks.entries)
                if (entry.value.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '${entry.key == 'form_master' ? "Form Master's remark" : "Principal's remark"}: ${entry.value}',
                      style: const TextStyle(fontSize: 11, color: muted),
                    ),
                  ),
            ],
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _download(result),
                    icon: const Icon(Icons.picture_as_pdf, size: 16),
                    label: const Text('Download PDF'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _share(result),
                    icon: const Icon(Icons.share, size: 16),
                    label: const Text('Share'),
                  ),
                ),
              ],
            ),
          ],
        ),
      );

  Widget _timetableTab() {
    if (_timetables.isEmpty) {
      return _emptyPage('No examination timetable has been published for this class.');
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final timetable in _timetables)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(timetable.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontWeight: FontWeight.w900, fontSize: 15, color: ink)),
                      ),
                      if (timetable.version > 1)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: teal.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Text('Updated',
                              style: TextStyle(
                                  fontSize: 10, fontWeight: FontWeight.w800, color: teal)),
                        ),
                    ],
                  ),
                  Text('${timetable.session} • ${timetable.term}',
                      style: const TextStyle(fontSize: 11, color: muted)),
                  if (timetable.instructions.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(timetable.instructions,
                        style: const TextStyle(fontSize: 11, fontStyle: FontStyle.italic)),
                  ],
                  const Divider(height: 18),
                  for (final paper in timetable.entries) _paperRow(paper),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _paperRow(PortalPaper paper) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 74,
              child: Text(
                _prettyDate(paper.date),
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: primary),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(paper.subject,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  Text(
                    '${paper.startTime} - ${paper.endTime}'
                    '${paper.venue.isEmpty ? '' : ' • ${paper.venue}'}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: muted),
                  ),
                  if (paper.notes.isNotEmpty)
                    Text(paper.notes,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, fontStyle: FontStyle.italic)),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _noticesTab() {
    if (_notices.isEmpty) return _emptyPage('No announcements from the school yet.');
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final notice in _notices)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(notice.title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                  if (notice.body.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(notice.body,
                        maxLines: 6,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: muted)),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (notice.className.isNotEmpty)
                        Text(notice.className,
                            style: const TextStyle(fontSize: 10, color: teal)),
                      Text(_prettyDateTime(notice.createdAt),
                          style: const TextStyle(fontSize: 10, color: muted)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 16),
      ],
    );
  }

  Future<void> _markNotificationRead(PortalNotification item, StateSetter setSheetState) async {
    if (item.read) return;
    setState(() {
      _notifications = [
        for (final n in _notifications) n.id == item.id ? n.copyWith(read: true) : n,
      ];
    });
    setSheetState(() {});
    await parentService.markNotificationRead(item.id);
  }

  Future<void> _markAllNotificationsRead(StateSetter setSheetState) async {
    if (_unreadCount == 0) return;
    setState(() {
      _notifications = [for (final n in _notifications) n.copyWith(read: true)];
    });
    setSheetState(() {});
    await parentService.markAllNotificationsRead();
  }

  void _showNotificationsSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          minChildSize: 0.35,
          maxChildSize: 0.9,
          builder: (_, scrollController) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 12, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Notifications',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: ink),
                      ),
                    ),
                    if (_unreadCount > 0)
                      TextButton(
                        onPressed: () => _markAllNotificationsRead(setSheetState),
                        child: const Text('Mark all read'),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: _notifications.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'No notifications yet.',
                            style: TextStyle(color: muted),
                          ),
                        ),
                      )
                    : ListView.separated(
                        controller: scrollController,
                        padding: const EdgeInsets.all(16),
                        itemCount: _notifications.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, index) {
                          final item = _notifications[index];
                          final icon = switch (item.kind) {
                            'result' => Icons.assessment_rounded,
                            'timetable' => Icons.event_note_rounded,
                            _ => Icons.campaign_rounded,
                          };
                          return Card(
                            color: item.read ? null : const Color(0xFFF0F9FF),
                            child: ListTile(
                              onTap: () => _markNotificationRead(item, setSheetState),
                              leading: CircleAvatar(
                                backgroundColor: (item.read ? muted : teal).withValues(alpha: 0.12),
                                child: Icon(icon, size: 18, color: item.read ? muted : teal),
                              ),
                              title: Text(
                                item.title,
                                style: TextStyle(
                                  fontWeight: item.read ? FontWeight.w600 : FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (item.body.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      item.body,
                                      style: const TextStyle(fontSize: 12, color: muted),
                                    ),
                                  ],
                                  const SizedBox(height: 4),
                                  Text(
                                    _prettyDateTime(item.createdAt),
                                    style: const TextStyle(fontSize: 10, color: muted),
                                  ),
                                ],
                              ),
                              trailing: item.read
                                  ? null
                                  : Container(
                                      width: 8,
                                      height: 8,
                                      decoration: const BoxDecoration(
                                        color: teal,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(title,
            style: const TextStyle(fontWeight: FontWeight.w900, color: ink, fontSize: 14)),
      );

  Widget _emptyCard(String message) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(message, style: const TextStyle(color: muted, fontSize: 12)),
        ),
      );

  Widget _emptyPage(String message) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(message, textAlign: TextAlign.center, style: const TextStyle(color: muted)),
        ),
      );

  Widget _stat(String label, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: ink)),
          Text(label, style: const TextStyle(fontSize: 11, color: muted)),
        ],
      );

  String _prettyDate(String iso) {
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return iso;
    return '${parsed.day}/${parsed.month}/${parsed.year}';
  }

  String _prettyDateTime(String iso) {
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return iso;
    final local = parsed.toLocal();
    return '${local.day}/${local.month}/${local.year} '
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }
}
