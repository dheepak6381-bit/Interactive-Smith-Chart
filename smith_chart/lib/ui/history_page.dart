import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'glass_panel.dart';

class HistoryPage extends StatefulWidget {
  final VoidCallback onBack;
  const HistoryPage({required this.onBack, super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  final List<Map<String, dynamic>> _messages = [];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final history = prefs.getStringList('chat_history');
    if (history != null && history.isNotEmpty) {
      setState(() {
        for (var item in history) {
          try {
            final map = jsonDecode(item);
            _messages.add({'text': map['text'], 'isUser': map['isUser']});
          } catch (e) { /* ignore */ }
        }
      });
    }
  }

  Future<void> _deleteHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('chat_history');
    setState(() {
      _messages.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isMobile = MediaQuery.of(context).size.width < 600;
    
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 1.5,
            colors: isDark
                ? [const Color(0xFF1A1A2E), const Color(0xFF0F0F1A)]
                : [const Color(0xFFFFFFFF), const Color(0xFFE0E0E5)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // AppBar
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                color: Colors.black.withValues(alpha: 0.8),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      onPressed: widget.onBack,
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'SESSION & DESIGN HISTORY',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 2,
                        color: Colors.white,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.delete_forever, color: Colors.redAccent),
                      onPressed: _deleteHistory,
                      tooltip: 'Clear History',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              
              // Messages
              Expanded(
                child: _messages.isEmpty
                    ? Center(
                        child: Text(
                          "No session history found.",
                          style: TextStyle(color: Theme.of(context).hintColor),
                        ),
                      )
                    : ListView.builder(
                        padding: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 40, vertical: 20),
                        itemCount: _messages.length,
                        itemBuilder: (context, index) {
                          final msg = _messages[index];
                          final isUser = msg['isUser'] == true;
                          
                          return Align(
                            alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 16),
                              constraints: BoxConstraints(
                                maxWidth: isMobile ? MediaQuery.of(context).size.width * 0.85 : MediaQuery.of(context).size.width * 0.6,
                              ),
                              child: GlassPanel(
                                opacity: isUser ? 0.3 : 0.1,
                                child: Padding(
                                  padding: const EdgeInsets.all(16.0),
                                  child: MarkdownBody(
                                    data: msg['text'] ?? '',
                                    styleSheet: MarkdownStyleSheet(
                                      p: TextStyle(
                                        color: isUser
                                            ? Theme.of(context).colorScheme.primary
                                            : Theme.of(context).textTheme.bodyLarge?.color,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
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
}
