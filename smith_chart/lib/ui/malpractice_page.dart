import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:smith_chart/theme/app_colors.dart';

class MalpracticeLogsPage extends StatelessWidget {
  const MalpracticeLogsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background(context),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance.collection('malpractice_logs').orderBy('timestamp', descending: true).snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return Center(child: Text("No malpractice logged! The exams are secure.", style: TextStyle(color: AppTheme.textMuted(context), fontSize: 16)));
          }

          final docs = snapshot.data!.docs;
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final data = docs[index].data() as Map<String, dynamic>;
              final timestamp = data['timestamp'] as Timestamp?;
              String timeStr = "Unknown time";
              if (timestamp != null) {
                final dt = timestamp.toDate();
                timeStr = "${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}";
              }

              return Card(
                color: AppTheme.surfaceVariant(context),
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: AppTheme.danger(context), width: 1),
                ),
                child: ListTile(
                  leading: Icon(Icons.warning_amber_rounded, color: AppTheme.danger(context), size: 36),
                  title: Text(data['studentName'] ?? 'Unknown Student', style: TextStyle(color: AppTheme.textPrimary(context), fontWeight: FontWeight.bold)),
                  subtitle: Text(data['action'] ?? 'Unknown Action', style: TextStyle(color: AppTheme.textSecondary(context))),
                  trailing: Text(timeStr, style: TextStyle(color: AppTheme.danger(context), fontSize: 12)),
                ),
              ).animate().fadeIn(duration: 400.ms, delay: (index * 50).ms).slideY(begin: 0.1);
            },
          );
        },
      ),
    );
  }
}
