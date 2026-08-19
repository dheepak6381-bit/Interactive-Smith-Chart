import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'package:smith_chart/state/auth_state.dart';
import 'package:smith_chart/theme/app_colors.dart';
class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final TextEditingController _messageController = TextEditingController();

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    final auth = Provider.of<AuthState>(context, listen: false);
    final role = auth.role == UserRole.faculty ? 'faculty' : 'student';

    await FirebaseFirestore.instance.collection('doubts').add({
      'text': text,
      'authorName': auth.userName ?? 'Unknown',
      'role': role,
      'timestamp': FieldValue.serverTimestamp(),
    });

    _messageController.clear();
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthState>(context);

    return Scaffold(
      backgroundColor: AppTheme.background(context),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance.collection('doubts').orderBy('timestamp', descending: true).snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return Center(child: CircularProgressIndicator(color: AppTheme.success(context)));
                }
                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return Center(child: Text("No doubts asked yet. Be the first to ask!", style: TextStyle(color: AppTheme.textMuted(context))));
                }

                final docs = snapshot.data!.docs;
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(16),
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final data = docs[index].data() as Map<String, dynamic>;
                    final isMyMessage = data['authorName'] == auth.userName;
                    final msgRole = data['role'] ?? 'student';
                    final isFacultyMsg = msgRole == 'faculty';

                    return Align(
                      alignment: isMyMessage ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: isMyMessage ? AppTheme.success(context).withValues(alpha: 0.2) : AppTheme.surfaceVariant(context),
                          borderRadius: BorderRadius.circular(16).copyWith(
                            bottomRight: isMyMessage ? const Radius.circular(0) : const Radius.circular(16),
                            bottomLeft: isMyMessage ? const Radius.circular(16) : const Radius.circular(0),
                          ),
                          border: Border.all(
                            color: isFacultyMsg ? Colors.purpleAccent : (isMyMessage ? AppTheme.success(context) : Colors.transparent),
                            width: 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "${data['authorName']}${isFacultyMsg ? ' (Faculty)' : ''}",
                              style: TextStyle(
                                color: isFacultyMsg ? Colors.purpleAccent : AppTheme.textSecondary(context),
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              data['text'] ?? '',
                              style: TextStyle(color: AppTheme.textPrimary(context), fontSize: 16),
                            ),
                          ],
                        ),
                      ),
                    ).animate().fadeIn(duration: 300.ms).slideX(begin: isMyMessage ? 0.2 : -0.2);
                  },
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.all(16),
            color: AppTheme.surface(context),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _messageController,
                    style: TextStyle(color: AppTheme.textPrimary(context)),
                    decoration: InputDecoration(
                      hintText: "Type your doubt...",
                      hintStyle: TextStyle(color: AppTheme.textMuted(context)),
                      filled: true,
                      fillColor: AppTheme.background(context),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    ),
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),
                const SizedBox(width: 8),
                CircleAvatar(
                  backgroundColor: AppTheme.success(context),
                  child: IconButton(
                    icon: Icon(Icons.send, color: AppTheme.surface(context)),
                    onPressed: _sendMessage,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
