import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'package:smith_chart/state/auth_state.dart';
import 'package:smith_chart/state/circuit_state.dart';
import 'package:smith_chart/theme/app_colors.dart';
import 'package:smith_chart/main.dart';

class SchedulePage extends StatefulWidget {
  final List<String>? targetStudentIds;

  const SchedulePage({this.targetStudentIds, super.key});

  @override
  State<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends State<SchedulePage> {
  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  final _timeLimitController = TextEditingController();
  String _type = 'test';
  bool _isActive = false;

  Future<void> _addSchedule() async {
    if (_titleController.text.isEmpty) return;
    
    int? timeLimit = _type == 'test' ? int.tryParse(_timeLimitController.text.trim()) : null;
    
    if (widget.targetStudentIds != null && widget.targetStudentIds!.isNotEmpty) {
      for (final studentId in widget.targetStudentIds!) {
        await FirebaseFirestore.instance.collection('schedule').add({
          'title': _titleController.text.trim(),
          'description': _descController.text.trim(),
          'type': _type,
          'timestamp': FieldValue.serverTimestamp(),
          'isActive': _isActive,
          'assignedTo': studentId,
          if (timeLimit != null) 'timeLimit': timeLimit,
        });
      }
    } else {
      await FirebaseFirestore.instance.collection('schedule').add({
        'title': _titleController.text.trim(),
        'description': _descController.text.trim(),
        'type': _type,
        'timestamp': FieldValue.serverTimestamp(),
        'isActive': _isActive,
        if (timeLimit != null) 'timeLimit': timeLimit,
      });
    }
    
    _titleController.clear();
    _descController.clear();
    _timeLimitController.clear();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.targetStudentIds != null && widget.targetStudentIds!.isNotEmpty
                ? "Assigned to ${widget.targetStudentIds!.length} students!"
                : "Scheduled item added!",
            style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold)
          ),
          backgroundColor: AppTheme.success(context),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      );
    }
  }

  Widget _buildFacultyControls() {
    return Container(
      padding: const EdgeInsets.all(16),
      color: AppTheme.surface(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.targetStudentIds != null && widget.targetStudentIds!.isNotEmpty
                ? "Assign New Test/Homework to ${widget.targetStudentIds!.length} Students"
                : "Schedule New Test/Homework",
            style: TextStyle(color: AppTheme.textPrimary(context), fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _titleController,
            style: TextStyle(color: AppTheme.textPrimary(context)),
            decoration: InputDecoration(
              labelText: "Title",
              labelStyle: TextStyle(color: AppTheme.textMuted(context)),
              filled: true,
              fillColor: AppTheme.background(context),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _descController,
            style: TextStyle(color: AppTheme.textPrimary(context)),
            decoration: InputDecoration(
              labelText: "Description",
              labelStyle: TextStyle(color: AppTheme.textMuted(context)),
              filled: true,
              fillColor: AppTheme.background(context),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
          const SizedBox(height: 8),
          if (_type == 'test')
            TextField(
              controller: _timeLimitController,
              keyboardType: TextInputType.number,
              style: TextStyle(color: AppTheme.textPrimary(context)),
              decoration: InputDecoration(
                labelText: "Time Limit (minutes)",
                labelStyle: TextStyle(color: AppTheme.textMuted(context)),
                filled: true,
                fillColor: AppTheme.background(context),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          if (_type == 'test') const SizedBox(height: 8),
          Row(
            children: [
              Text("Type: ", style: TextStyle(color: AppTheme.textPrimary(context))),
              DropdownButton<String>(
                value: _type,
                dropdownColor: AppTheme.surface(context),
                style: TextStyle(color: AppTheme.textPrimary(context)),
                items: const [
                  DropdownMenuItem(value: 'test', child: Text('Test/Exam')),
                  DropdownMenuItem(value: 'homework', child: Text('Homework')),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _type = val);
                },
              ),
              const Spacer(),
              if (_type == 'test')
                Row(
                  children: [
                    Text("Set Active (Exam Mode)", style: TextStyle(color: AppTheme.textMuted(context))),
                    Switch(
                      value: _isActive,
                      activeThumbColor: AppTheme.danger(context), activeTrackColor: AppTheme.danger(context).withValues(alpha: 0.3),
                      onChanged: (val) => setState(() => _isActive = val),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.success(context), foregroundColor: Colors.black),
              onPressed: _addSchedule,
              child: const Text("Create Schedule"),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isFaculty = Provider.of<AuthState>(context).role == UserRole.faculty;

    return Scaffold(
      backgroundColor: AppTheme.background(context),
      body: Column(
        children: [
          if (isFaculty) _buildFacultyControls(),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance.collection('schedule').orderBy('timestamp', descending: true).snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return const Center(child: Text("No upcoming schedule.", style: TextStyle(color: Colors.white54)));
                }

                final docs = snapshot.data!.docs;
                final activeExams = docs.where((d) => (d.data() as Map<String, dynamic>)['isActive'] == true).toList();
                
                final now = DateTime.now();
                final nextWeek = now.add(const Duration(days: 7));
                final lastWeek = now.subtract(const Duration(days: 7));
                final thisWeekItems = <QueryDocumentSnapshot>[];
                final laterItems = <QueryDocumentSnapshot>[];
                
                for (var doc in docs) {
                  final data = doc.data() as Map<String, dynamic>;
                  if (data['isActive'] == true) continue;
                  
                  final timestamp = data['timestamp'] as Timestamp?;
                  if (timestamp != null) {
                    final date = timestamp.toDate();
                    // Items from the last 7 days to the next 7 days go in "This Week"
                    if (date.isBefore(nextWeek) && date.isAfter(lastWeek)) {
                      thisWeekItems.add(doc);
                    } else {
                      laterItems.add(doc);
                    }
                  } else {
                    laterItems.add(doc);
                  }
                }

                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (activeExams.isNotEmpty) ...[
                      Text("Active Exams", style: TextStyle(color: AppTheme.danger(context), fontWeight: FontWeight.bold, fontSize: 18)),
                      const SizedBox(height: 12),
                      ...activeExams.asMap().entries.map((e) => _buildScheduleItem(e.value, e.key, isFaculty)),
                      const SizedBox(height: 24),
                    ],
                    if (thisWeekItems.isNotEmpty) ...[
                      Text("This Week", style: TextStyle(color: AppTheme.textPrimary(context), fontWeight: FontWeight.bold, fontSize: 18)),
                      const SizedBox(height: 12),
                      ...thisWeekItems.asMap().entries.map((e) => _buildScheduleItem(e.value, e.key, isFaculty)),
                      const SizedBox(height: 24),
                    ],
                    if (laterItems.isNotEmpty) ...[
                      Text("Later", style: TextStyle(color: AppTheme.textPrimary(context), fontWeight: FontWeight.bold, fontSize: 18)),
                      const SizedBox(height: 12),
                      ...laterItems.asMap().entries.map((e) => _buildScheduleItem(e.value, e.key, isFaculty)),
                    ]
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScheduleItem(QueryDocumentSnapshot doc, int index, bool isFaculty) {
    final data = doc.data() as Map<String, dynamic>;
    final isTest = data['type'] == 'test';
    final isActive = data['isActive'] ?? false;
    final docId = doc.id;

    return Card(
      color: AppTheme.surfaceVariant(context),
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: isActive ? BorderSide(color: AppTheme.danger(context), width: 2) : BorderSide(color: AppTheme.border(context)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(isTest ? Icons.assignment_late : Icons.assignment, color: isTest ? AppTheme.danger(context) : Colors.blueAccent),
                const SizedBox(width: 8),
                Expanded(child: Text(data['title'] ?? '', style: TextStyle(color: AppTheme.textPrimary(context), fontSize: 18, fontWeight: FontWeight.bold))),
                if (isActive && isTest)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: AppTheme.danger(context), borderRadius: BorderRadius.circular(8)),
                    child: const Text("ACTIVE EXAM", style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                  ),
                if (isFaculty)
                  IconButton(
                    icon: Icon(Icons.delete, color: AppTheme.textMuted(context)),
                    onPressed: () {
                      FirebaseFirestore.instance.collection('schedule').doc(docId).delete();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: const Text("Scheduled item deleted", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                          backgroundColor: AppTheme.danger(context),
                          behavior: SnackBarBehavior.floating,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      );
                    },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(data['description'] ?? '', style: TextStyle(color: AppTheme.textSecondary(context))),
            if (isFaculty && isTest)
              Padding(
                padding: const EdgeInsets.only(top: 12.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(isActive ? "Disable Exam Mode" : "Enable Exam Mode", style: TextStyle(color: AppTheme.textMuted(context), fontSize: 12)),
                    Switch(
                      value: isActive,
                      activeThumbColor: AppTheme.danger(context), activeTrackColor: AppTheme.danger(context).withValues(alpha: 0.3),
                      onChanged: (val) {
                        FirebaseFirestore.instance.collection('schedule').doc(docId).update({'isActive': val});
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(val ? "Exam Mode Enabled" : "Exam Mode Disabled", style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
                            backgroundColor: val ? AppTheme.danger(context) : AppTheme.success(context),
                            behavior: SnackBarBehavior.floating,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            if (!isFaculty && isActive && isTest)
              Padding(
                padding: const EdgeInsets.only(top: 12.0),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      final timeLimit = data['timeLimit'] as int?;
                      final circuitState = Provider.of<CircuitState>(context, listen: false);
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => SmithChartHomeScreen(
                            circuitState: circuitState,
                            onExit: () => Navigator.of(context).pop(),
                            isExamMode: true,
                            examId: docId,
                            timeLimit: timeLimit,
                          ),
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.danger(context),
                      foregroundColor: Colors.white,
                    ),
                    child: const Text("START EXAM", style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ),
          ],
        ),
      ),
    ).animate().fadeIn(duration: 400.ms, delay: (index * 50).ms).slideY(begin: 0.1);
  }
}
