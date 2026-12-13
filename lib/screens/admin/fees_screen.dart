import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../providers/app_state.dart';

class AdminFeesTrackerScreen extends StatefulWidget {
  const AdminFeesTrackerScreen({super.key});
  @override
  State<AdminFeesTrackerScreen> createState() => _AdminFeesTrackerScreenState();
}

class _AdminFeesTrackerScreenState extends State<AdminFeesTrackerScreen> {
  String filter = 'Owing'; // Owing, Paid, All

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final all = appState.roster;
        final owing = all.where((s) => s['feesStatus'] == 'Owing').length;
        final shown = all.where((s) => filter == 'All' || s['feesStatus'] == filter).toList();
        return Scaffold(
          appBar: AppBar(title: const Text('Fees Tracker')),
          body: ListView(padding: const EdgeInsets.all(20), children: [
            Text('$owing of ${all.length} students owing', style: const TextStyle(fontWeight: FontWeight.w800, color: ink, fontSize: 16)),
            const SizedBox(height: 4),
            const Text('Mark a student Paid or Owing. Defaulters can be sent to their Form Master.', style: TextStyle(color: muted, fontSize: 12)),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'Owing', label: Text('Owing')),
                ButtonSegment(value: 'Paid', label: Text('Paid')),
                ButtonSegment(value: 'All', label: Text('All')),
              ],
              selected: {filter},
              onSelectionChanged: (v) => setState(() => filter = v.first),
            ),
            const SizedBox(height: 12),
            if (shown.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No students in this view.'))),
            ...shown.map((d) {
              final isOwing = d['feesStatus'] == 'Owing';
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Icon(isOwing ? Icons.warning : Icons.check_circle, color: isOwing ? Colors.red : teal),
                  title: Text(d['name'].toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('${d['admission']} • ${d['class']} • ${d['feesStatus']}'),
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) {
                      if (v == 'notify') {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Notice for ${d['name']} queued for the Form Master (sent once the backend is connected).')));
                      } else {
                        appState.setFeesStatus(d['admission'].toString(), v);
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: 'Paid', child: Text('Mark Paid')),
                      const PopupMenuItem(value: 'Owing', child: Text('Mark Owing')),
                      if (isOwing) const PopupMenuItem(value: 'notify', child: Text('Notify Form Master')),
                    ],
                  ),
                ),
              );
            }),
          ]),
        );
      },
    );
  }
}
