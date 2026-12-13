import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../providers/app_state.dart';
import '../../domain/responsibility.dart';

class RoleManagementScreen extends StatefulWidget {
  final ResponsibilityType type;
  final String scope;

  const RoleManagementScreen({super.key, required this.type, required this.scope});

  @override
  State<RoleManagementScreen> createState() => _RoleManagementScreenState();
}

class _RoleManagementScreenState extends State<RoleManagementScreen> {
  String? selectedClassFilter; // null means "All Classes"

  @override
  Widget build(BuildContext context) {
    // 1. Fetch students belonging to this role (e.g., Red House)
    var members = appState.getStudentsByRoleScope(widget.type, widget.scope);

    // 2. Apply the class filter if one is selected
    if (selectedClassFilter != null) {
      members = members.where((s) => s['class'] == selectedClassFilter).toList();
    }

    return Scaffold(
      appBar: AppBar(title: Text('${widget.type.label}: ${widget.scope}')),
      body: Column(
        children: [
          // --- SUMMARY HEADER ---
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            color: ink,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Total Members', style: TextStyle(color: Colors.white70, fontSize: 12)),
                Text('${members.length}', style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900)),
              ],
            ),
          ),

          // --- CLASS FILTER ---
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              children: [
                const Icon(Icons.filter_list, color: primary),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String?>(
                    initialValue: selectedClassFilter,
                    decoration: const InputDecoration(labelText: 'Filter by Class', isDense: true),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('All Classes')),
                      ...appState.availableClasses.map((c) => DropdownMenuItem(value: c, child: Text(c))),
                    ],
                    onChanged: (v) => setState(() => selectedClassFilter = v),
                  ),
                ),
              ],
            ),
          ),

          // --- MEMBERS LIST ---
          Expanded(
            child: members.isEmpty
                ? Center(child: Text('No students assigned to this ${widget.type.scopeLabel} yet.', style: const TextStyle(color: muted)))
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: members.length,
                    itemBuilder: (context, index) {
                      final student = members[index];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: const Color(0xFFEEF0FF),
                            child: Text(student['name'][0], style: const TextStyle(color: primary, fontWeight: FontWeight.bold)),
                          ),
                          title: Text(student['name'], style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text('${student['class']} | Adm: ${student['admission']}'),
                          trailing: IconButton(
                            icon: const Icon(Icons.remove_circle_outline, color: Colors.red),
                            tooltip: 'Remove from ${widget.scope}',
                            onPressed: () {
                              final err = appState.removeStudentFromRoleScope(student['admission'].toString(), widget.type, widget.scope);
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                content: Text(err ?? '${student['name']} removed from ${widget.scope}'),
                                backgroundColor: err == null ? teal : Colors.red,
                              ));
                              setState(() {});
                            },
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      
      // --- ADD MEMBER BUTTON ---
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddMemberDialog,
        backgroundColor: primary,
        icon: const Icon(Icons.person_add),
        label: Text('Add to ${widget.scope}'),
      ),
    );
  }

  void _showAddMemberDialog() {
    // Show students who are NOT already in this scope
    final availableStudents = appState.roster.where((s) {
      if (widget.type == ResponsibilityType.houseMaster) return s['house'] != widget.scope;
      if (widget.type == ResponsibilityType.socialClubMaster) return s['socialClub'] != widget.scope;
      if (widget.type == ResponsibilityType.hostelMaster) return s['hostel'] != widget.scope;
      return true;
    }).toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          maxChildSize: 0.9,
          builder: (_, controller) {
            return Column(
              children: [
                const Padding(
                  padding: EdgeInsets.all(16.0),
                  child: Text('Select Student to Add', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ),
                Expanded(
                  child: ListView.builder(
                    controller: controller,
                    itemCount: availableStudents.length,
                    itemBuilder: (context, index) {
                      final student = availableStudents[index];
                      return ListTile(
                        title: Text(student['name']),
                        subtitle: Text('${student['class']} • Current House: ${student['house']}'),
                        trailing: const Icon(Icons.add_circle, color: teal),
                        onTap: () {
                          final messenger = ScaffoldMessenger.of(context);
                          final err = appState.assignStudentToRoleScope(
                              student['admission'].toString(), widget.type, widget.scope);
                          Navigator.pop(ctx);
                          setState(() {});
                          messenger.showSnackBar(SnackBar(
                            content: Text(err ?? '${student['name']} added to ${widget.scope}'),
                            backgroundColor: err == null ? teal : Colors.red,
                          ));
                        },
                      );
                    },
                  ),
                ),
              ],
            );
          }
        );
      }
    );
  }
}