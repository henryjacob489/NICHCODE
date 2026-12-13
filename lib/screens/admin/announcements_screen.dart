import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../providers/app_state.dart';

/// Compose a school notice and choose exactly who may read it: parents,
/// teachers, or both — optionally limited to one class (e.g. WAEC news for
/// SS 3, or fees for a single class).
class AdminAnnouncementsScreen extends StatefulWidget {
  const AdminAnnouncementsScreen({super.key});
  @override
  State<AdminAnnouncementsScreen> createState() => _AdminAnnouncementsScreenState();
}

class _AdminAnnouncementsScreenState extends State<AdminAnnouncementsScreen> {
  final titleCtrl = TextEditingController();
  final bodyCtrl = TextEditingController();
  AnnouncementAudience _audience = AnnouncementAudience.both;
  String _className = '';

  @override
  void dispose() {
    titleCtrl.dispose();
    bodyCtrl.dispose();
    super.dispose();
  }

  void _send() {
    final error = appState.addAnnouncement(
      titleCtrl.text,
      bodyCtrl.text,
      audience: _audience,
      className: _className,
    );
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error), backgroundColor: Colors.red));
      return;
    }
    titleCtrl.clear();
    bodyCtrl.clear();
    setState(() {
      _audience = AnnouncementAudience.both;
      _className = '';
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Sent to ${audienceLabel(_audience).toLowerCase()}.'),
          backgroundColor: teal),
    );
  }

  @override
  Widget build(BuildContext context) {
    final classes = appState.availableClasses;
    return Scaffold(
      appBar: AppBar(title: const Text('Send Announcement')),
      body: ListenableBuilder(
        listenable: appState,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: bodyCtrl,
              decoration: const InputDecoration(labelText: 'Message'),
              maxLines: 3,
            ),
            const SizedBox(height: 16),
            const Text('Who should see it?',
                style: TextStyle(fontWeight: FontWeight.w800, color: ink, fontSize: 13)),
            const SizedBox(height: 8),
            SegmentedButton<AnnouncementAudience>(
              segments: const [
                ButtonSegment(value: AnnouncementAudience.both, label: Text('Everyone')),
                ButtonSegment(value: AnnouncementAudience.parents, label: Text('Parents')),
                ButtonSegment(value: AnnouncementAudience.teachers, label: Text('Teachers')),
              ],
              selected: {_audience},
              onSelectionChanged: (value) => setState(() => _audience = value.first),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey('class-$_className'),
              initialValue: _className,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Class (optional)'),
              items: [
                const DropdownMenuItem(value: '', child: Text('Whole school')),
                ...classes.map((c) => DropdownMenuItem(value: c, child: Text(c))),
              ],
              onChanged: (value) => setState(() => _className = value ?? ''),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _send, child: const Text('Publish announcement')),
            const SizedBox(height: 28),
            const Text('Published announcements',
                style: TextStyle(fontWeight: FontWeight.w800, color: ink)),
            const SizedBox(height: 10),
            if (appState.announcements.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Nothing published yet.', style: TextStyle(color: muted)),
                ),
              ),
            ...appState.announcements.map(_announcementCard),
          ],
        ),
      ),
    );
  }

  Widget _announcementCard(Announcement announcement) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                announcement.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              if (announcement.body.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  announcement.body,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: muted),
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _chip(audienceLabel(announcement.audience), primary),
                  if (announcement.className.isNotEmpty)
                    _chip(announcement.className, teal),
                  _chip(announcement.date, muted),
                ],
              ),
            ],
          ),
        ),
      );

  Widget _chip(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: color),
        ),
      );
}
