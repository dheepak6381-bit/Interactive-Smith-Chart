import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:smith_chart/theme/app_colors.dart';
import 'package:smith_chart/ui/glass_panel.dart';

class PasswordRequestsPage extends StatelessWidget {
  const PasswordRequestsPage({super.key});

  @override
  Widget build(BuildContext context) {

    return Scaffold(
      backgroundColor: AppTheme.background(context),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('password_requests')
            .orderBy('timestamp', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(child: CircularProgressIndicator(color: AppTheme.success(context)));
          }
          if (snapshot.hasError) {
            return Center(child: Text("Error: ${snapshot.error}", style: TextStyle(color: AppTheme.danger(context))));
          }
          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return Center(child: Text("No password reset requests.", style: TextStyle(color: AppTheme.textMuted(context), fontSize: 18)));
          }

          final docs = snapshot.data!.docs;

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final data = docs[index].data() as Map<String, dynamic>;
              final email = data['email'] ?? 'Unknown Email';
              final status = data['status'] ?? 'pending';
              final timestamp = data['timestamp'] as Timestamp?;
              final timeStr = timestamp != null 
                  ? "${timestamp.toDate().year}-${timestamp.toDate().month.toString().padLeft(2, '0')}-${timestamp.toDate().day.toString().padLeft(2, '0')} ${timestamp.toDate().hour.toString().padLeft(2, '0')}:${timestamp.toDate().minute.toString().padLeft(2, '0')}"
                  : 'Just now';
                  
              final isPending = status == 'pending';

              return Padding(
                padding: const EdgeInsets.only(bottom: 12.0),
                child: GlassPanel(
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    leading: Icon(
                      isPending ? Icons.warning_amber_rounded : Icons.check_circle,
                      color: isPending ? Colors.orangeAccent : Colors.greenAccent,
                      size: 32,
                    ),
                    title: Text(email, style: TextStyle(color: AppTheme.textPrimary(context), fontWeight: FontWeight.bold)),
                    subtitle: Text("Requested at: $timeStr", style: TextStyle(color: AppTheme.textSecondary(context))),
                    trailing: isPending 
                        ? ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.success(context),
                              foregroundColor: Colors.black,
                            ),
                            onPressed: () async {
                              // Mark as resolved in Firestore
                              await FirebaseFirestore.instance.collection('password_requests').doc(docs[index].id).update({
                                'status': 'resolved',
                              });
                            },
                            child: const Text("Mark Resolved"),
                          )
                        : Text("Resolved", style: TextStyle(color: AppTheme.success(context), fontWeight: FontWeight.bold)),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
