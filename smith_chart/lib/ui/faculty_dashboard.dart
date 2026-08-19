import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'package:smith_chart/state/auth_state.dart';
import 'package:smith_chart/ui/profile_page.dart';
import 'package:smith_chart/ui/chat_page.dart';
import 'package:smith_chart/ui/schedule_page.dart';
import 'package:smith_chart/ui/malpractice_page.dart';
import 'package:smith_chart/ui/password_requests_page.dart';
import 'package:smith_chart/ui/avatar_helper.dart';
import 'package:smith_chart/ui/animated_list_tile.dart';
import 'package:smith_chart/ui/hover_card.dart';
import 'dart:convert';
import 'package:smith_chart/utils/file_manager.dart';

class FacultyDashboard extends StatefulWidget {
  final VoidCallback onEnterLab;

  const FacultyDashboard({required this.onEnterLab, super.key});

  @override
  State<FacultyDashboard> createState() => _FacultyDashboardState();
}

class _FacultyDashboardState extends State<FacultyDashboard> {
  String? _selectedStudentId;
  String? _selectedStudentName;
  int _selectedIndex = 0;
  String _searchQuery = '';
  bool _isSelectionMode = false;
  final Set<String> _selectedStudentIds = {};

  Widget _buildTopMetricsRow(bool isMobile) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Wrap(
        spacing: 16,
        runSpacing: 16,
        alignment: WrapAlignment.center,
        children: [
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance.collection('users').where('role', isEqualTo: 'student').snapshots(),
            builder: (ctx, snap) => _buildMetricCard(
              snap.hasData ? "${snap.data!.docs.length}" : "...", 
              "Total Students", Icons.people, Colors.blueAccent, () {}, isMobile
            ),
          ),
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance.collection('schedule').where('type', isEqualTo: 'test').where('isActive', isEqualTo: true).snapshots(),
            builder: (ctx, snap) => _buildMetricCard(
              snap.hasData ? "${snap.data!.docs.length}" : "...", 
              "Active Exams", Icons.assignment_late, Colors.orangeAccent, () => setState(() => _selectedIndex = 1), isMobile
            ),
          ),
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance.collection('malpractice_logs').snapshots(),
            builder: (ctx, snap) => _buildMetricCard(
              snap.hasData ? "${snap.data!.docs.length}" : "...", 
              "Security Logs", Icons.security, Colors.redAccent, () => setState(() => _selectedIndex = 3), isMobile
            ),
          ),
        ],
      ).animate().fadeIn(duration: 500.ms).slideY(begin: -0.1),
    );
  }

  Widget _buildAnalyticsChart() {
    // A simple mock chart representing class average scores over the past 7 days
    final mockScores = [65.0, 70.0, 68.0, 75.0, 80.0, 85.0, 82.0];
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      height: 200,
      margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E2E) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("Class Average Score (Last 7 Assessments)", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 16),
          Expanded(
            child: CustomPaint(
              size: const Size(double.infinity, 200),
              painter: PerformanceChartPainter(
                scores: mockScores,
                barColor: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
        ],
      ),
    ).animate().fadeIn(delay: 200.ms).slideY(begin: 0.1);
  }

  Widget _buildMetricCard(String title, String subtitle, IconData icon, Color color, VoidCallback onTap, bool isMobile) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SizedBox(
          width: isMobile && constraints.maxWidth < 300 ? double.infinity : 250,
          height: 120,
          child: HoverCard(
            title: title,
            subtitle: subtitle,
            icon: icon,
            color: color,
            onTap: onTap,
          ),
        );
      }
    );
  }

  Widget _buildStudentList() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('users').where('role', isEqualTo: 'student').snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        var docs = snapshot.data!.docs;
        if (_searchQuery.isNotEmpty) {
          docs = docs.where((d) => (d.data() as Map<String, dynamic>)['name'].toString().toLowerCase().contains(_searchQuery.toLowerCase())).toList();
        }

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
              child: Row(
                children: [
                  if (!_isSelectionMode)
                    ElevatedButton.icon(
                      icon: const Icon(Icons.checklist),
                      label: const Text("Select"),
                      onPressed: () => setState(() => _isSelectionMode = true),
                    )
                  else ...[
                    ElevatedButton.icon(
                      icon: const Icon(Icons.close),
                      label: const Text("Cancel"),
                      onPressed: () => setState(() {
                        _isSelectionMode = false;
                        _selectedStudentIds.clear();
                      }),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.assignment),
                      label: const Text("Assign Exam"),
                      onPressed: _selectedStudentIds.isEmpty ? null : () {
                        setState(() {
                           _selectedIndex = 1; // Go to schedule tab
                        });
                      },
                    ),
                  ],
                  const Spacer(),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.download),
                    label: const Text("Export CSV"),
                    onPressed: docs.isEmpty ? null : () {
                      final sb = StringBuffer();
                      sb.writeln("Name,Email,ID");
                      for (var doc in docs) {
                        final data = doc.data() as Map<String, dynamic>;
                        sb.writeln("${data['name']},${data['email']},${doc.id}");
                      }
                      FileManager.downloadBytes(utf8.encode(sb.toString()), 'student_roster.csv');
                    },
                  ),
                ],
              ),
            ),
            Expanded(
              child: docs.isEmpty 
                ? const Center(child: Text("No students found."))
                : ListView.builder(
                    itemCount: docs.length,
                    itemBuilder: (context, index) {
                      final data = docs[index].data() as Map<String, dynamic>;
                      final docId = docs[index].id;
                      final isSelected = _selectedStudentId == docId;
                      final isChecked = _selectedStudentIds.contains(docId);
                      
                      Widget tile = AnimatedListTile(
                        title: data['name'] ?? 'Unknown',
                        subtitle: "ID: ${docId.substring(0, 8)}...",
                        isSelected: isSelected,
                        onTap: () {
                          if (_isSelectionMode) {
                            setState(() {
                              if (isChecked) {
                                _selectedStudentIds.remove(docId);
                              } else {
                                _selectedStudentIds.add(docId);
                              }
                            });
                          } else {
                            setState(() {
                              _selectedStudentId = docId;
                              _selectedStudentName = data['name'];
                            });
                          }
                        },
                      );

                      if (_isSelectionMode) {
                        tile = Row(
                          children: [
                            Checkbox(
                              value: isChecked,
                              onChanged: (val) {
                                setState(() {
                                  if (val == true) {
                                    _selectedStudentIds.add(docId);
                                  } else {
                                    _selectedStudentIds.remove(docId);
                                  }
                                });
                              },
                            ),
                            Expanded(child: tile),
                          ],
                        );
                      }

                      return tile.animate().fadeIn(delay: (index * 50).ms).slideX(begin: -0.1);
                    },
                  ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildTimelineItem(Map<String, dynamic> data, bool isLast) {
    final bool isCorrect = data['isCorrect'] ?? false;
    final ts = data['timestamp'] as Timestamp?;
    String dateStr = 'Unknown time';
    if (ts != null) {
      final dt = ts.toDate();
      dateStr = '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    }
    
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isCorrect ? Colors.greenAccent : Colors.redAccent,
                ),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    color: isDark ? Colors.white24 : Colors.black12,
                  ),
                ),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(dateStr, style: TextStyle(color: isDark ? Colors.white54 : Colors.black54, fontSize: 12)),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: isCorrect ? Colors.greenAccent.withValues(alpha: 0.2) : Colors.redAccent.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          isCorrect ? 'SUCCESS' : 'FAILURE',
                          style: TextStyle(
                            color: isCorrect ? Colors.green : Colors.red,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text("Q: ${data['questionText']}", style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
                  const SizedBox(height: 4),
                  Text("Given: ${data['givenValues']}", style: TextStyle(color: isDark ? Colors.white70 : Colors.black87)),
                  Text("Submitted: ${data['submittedAnswer']}", style: TextStyle(color: isDark ? Colors.white70 : Colors.black87)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActivityLog() {
    if (_selectedStudentId == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.insights, size: 80, color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3)),
            const SizedBox(height: 16),
            Text(
              "Select a student to view their timeline.",
              style: TextStyle(color: Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black54, fontSize: 16),
            ),
          ],
        ).animate().fadeIn(duration: 800.ms),
      );
    }

    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: "Activity Timeline"),
              Tab(text: "Saved Designs"),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                // Activity Tab
                StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance.collection('users').doc(_selectedStudentId).collection('activity').orderBy('timestamp', descending: true).snapshots(),
                  builder: (context, snapshot) {
                    if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                    final docs = snapshot.data!.docs;
                    if (docs.isEmpty) return Center(child: Text("$_selectedStudentName has no activity."));

                    return ListView.builder(
                      padding: const EdgeInsets.all(24.0),
                      itemCount: docs.length,
                      itemBuilder: (context, index) {
                        return _buildTimelineItem(docs[index].data() as Map<String, dynamic>, index == docs.length - 1)
                            .animate().fadeIn(delay: (index * 50).ms).slideY(begin: 0.1);
                      },
                    );
                  },
                ),
                // Saved Designs Tab
                StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance.collection('users').doc(_selectedStudentId).collection('designs').orderBy('createdAt', descending: true).snapshots(),
                  builder: (context, snapshot) {
                    if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                    final docs = snapshot.data!.docs;
                    if (docs.isEmpty) return Center(child: Text("$_selectedStudentName has no saved designs."));

                    return ListView.builder(
                      padding: const EdgeInsets.all(24.0),
                      itemCount: docs.length,
                      itemBuilder: (context, index) {
                        final data = docs[index].data() as Map<String, dynamic>;
                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          child: ListTile(
                            leading: const Icon(Icons.cloud_done, color: Colors.blueAccent),
                            title: Text(data['name'] ?? 'Unnamed Circuit', style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text("Saved on: ${data['createdAt'] != null ? (data['createdAt'] as Timestamp).toDate().toString().split('.')[0] : 'Unknown'}"),
                            trailing: const Icon(Icons.visibility, color: Colors.grey),
                          ),
                        ).animate().fadeIn(delay: (index * 50).ms).slideX(begin: 0.1);
                      },
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnnouncementsTab() {
    final titleController = TextEditingController();
    final msgController = TextEditingController();

    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("Post New Announcement", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          TextField(
            controller: titleController,
            decoration: const InputDecoration(labelText: "Title", border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: msgController,
            decoration: const InputDecoration(labelText: "Message", border: OutlineInputBorder()),
            maxLines: 3,
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.primary, foregroundColor: Colors.white),
              onPressed: () async {
                if (titleController.text.isEmpty || msgController.text.isEmpty) return;
                await FirebaseFirestore.instance.collection('announcements').add({
                  'title': titleController.text,
                  'message': msgController.text,
                  'timestamp': FieldValue.serverTimestamp(),
                  'author': Provider.of<AuthState>(context, listen: false).userName,
                });
                titleController.clear();
                msgController.clear();
              },
              child: const Text("Post Announcement"),
            ),
          ),
          const SizedBox(height: 32),
          const Text("Recent Announcements", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance.collection('announcements').orderBy('timestamp', descending: true).snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                final docs = snapshot.data!.docs;
                if (docs.isEmpty) return const Text("No announcements.");
                return ListView.builder(
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final data = docs[index].data() as Map<String, dynamic>;
                    return Card(
                      elevation: 2,
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(16),
                        title: Text(data['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 8.0),
                          child: Text(data['message'] ?? ''),
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete, color: Colors.redAccent),
                          onPressed: () => FirebaseFirestore.instance.collection('announcements').doc(docs[index].id).delete(),
                        ),
                      ),
                    ).animate().fadeIn(delay: (index * 50).ms).slideY(begin: 0.1);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDashboardContent(String userName, bool isDark) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 600;
    final isTablet = screenWidth < 900 && screenWidth >= 600;

    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          TabBar(
            tabs: const [
              Tab(icon: Icon(Icons.analytics), text: "Student Activity"),
              Tab(icon: Icon(Icons.campaign), text: "Announcements"),
            ],
            indicatorColor: Theme.of(context).colorScheme.primary,
            labelColor: Theme.of(context).colorScheme.primary,
            unselectedLabelColor: isDark ? Colors.white54 : Colors.black54,
          ),
          Expanded(
            child: TabBarView(
              children: [
                Column(
                  children: [
                    _buildTopMetricsRow(isMobile),
                    if (!isMobile) _buildAnalyticsChart(),
                    Expanded(
                      child: isMobile 
                          ? (_selectedStudentId == null 
                              ? Column(
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.all(16.0),
                                      child: TextField(
                                        onChanged: (v) => setState(() => _searchQuery = v),
                                        decoration: InputDecoration(
                                          hintText: "Search students...",
                                          prefixIcon: const Icon(Icons.search),
                                          isDense: true,
                                          filled: true,
                                          fillColor: isDark ? Colors.white12 : Colors.black12,
                                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                                        ),
                                      ),
                                    ),
                                    Expanded(child: _buildStudentList()),
                                  ],
                                )
                              : Column(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8.0),
                                      color: Theme.of(context).colorScheme.surface,
                                      child: Row(
                                        children: [
                                          IconButton(
                                            icon: const Icon(Icons.arrow_back),
                                            onPressed: () => setState(() {
                                              _selectedStudentId = null;
                                              _selectedStudentName = null;
                                            }),
                                          ),
                                          Expanded(child: Text("Activity: $_selectedStudentName", style: const TextStyle(fontWeight: FontWeight.bold))),
                                        ],
                                      ),
                                    ),
                                    Expanded(child: _buildActivityLog()),
                                  ],
                                ))
                          : Row(
                              children: [
                                Expanded(
                                  flex: isTablet ? 3 : 2,
                                  child: Container(
                                    constraints: const BoxConstraints(maxWidth: 350),
                                    decoration: BoxDecoration(
                                      border: Border(right: BorderSide(color: isDark ? Colors.white12 : Colors.black12)),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.all(24.0),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              const Text(
                                                "REGISTERED STUDENTS",
                                                style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.2),
                                              ),
                                              const SizedBox(height: 12),
                                              TextField(
                                                onChanged: (v) => setState(() => _searchQuery = v),
                                                decoration: InputDecoration(
                                                  hintText: "Search students...",
                                                  prefixIcon: const Icon(Icons.search),
                                                  isDense: true,
                                                  filled: true,
                                                  fillColor: isDark ? Colors.white12 : Colors.black12,
                                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Expanded(child: Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 16.0),
                                          child: _buildStudentList(),
                                        )),
                                      ],
                                    ),
                                  ),
                                ),
                                Expanded(
                                  flex: isTablet ? 5 : 4,
                                  child: _buildActivityLog(),
                                ),
                              ],
                            ),
                    ),
                  ],
                ),
                _buildAnnouncementsTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final userName = Provider.of<AuthState>(context).userName ?? 'Faculty';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    Widget content;
    switch (_selectedIndex) {
      case 0:
        content = _buildDashboardContent(userName, isDark);
        break;
      case 1:
        content = SchedulePage(targetStudentIds: _selectedStudentIds.isNotEmpty ? _selectedStudentIds.toList() : null);
        break;
      case 2:
        content = const ChatPage();
        break;
      case 3:
        content = const MalpracticeLogsPage();
        break;
      case 4:
        content = const PasswordRequestsPage();
        break;
      default:
        content = _buildDashboardContent(userName, isDark);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Faculty Portal - Welcome $userName', style: const TextStyle(fontWeight: FontWeight.bold)),
        elevation: 0,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.science),
            label: const Text("OPEN LAB"),
            onPressed: widget.onEnterLab,
          ),
          const SizedBox(width: 16),
          Consumer<AuthState>(
             builder: (context, auth, _) => InkWell(
                 onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfilePage())),
                 borderRadius: BorderRadius.circular(16),
                 child: Padding(
                   padding: const EdgeInsets.symmetric(horizontal: 8.0),
                   child: AvatarHelper.getAvatar(auth.avatarId, size: 36),
                 ),
             ),
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: "Logout",
            onPressed: () => Provider.of<AuthState>(context, listen: false).logout(),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: _selectedIndex,
            onDestinationSelected: (int index) {
              setState(() {
                _selectedIndex = index;
              });
            },
            labelType: NavigationRailLabelType.all,
            backgroundColor: isDark ? const Color(0xFF1E1E2E) : const Color(0xFFF1F5F9),
            indicatorColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
            selectedIconTheme: IconThemeData(color: Theme.of(context).colorScheme.primary),
            selectedLabelTextStyle: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold),
            unselectedLabelTextStyle: TextStyle(color: isDark ? Colors.white54 : Colors.black54),
            destinations: [
              const NavigationRailDestination(
                icon: Icon(Icons.dashboard_outlined),
                selectedIcon: Icon(Icons.dashboard),
                label: Text('Dashboard'),
              ),
              const NavigationRailDestination(
                icon: Icon(Icons.calendar_month_outlined),
                selectedIcon: Icon(Icons.calendar_month),
                label: Text('Schedule'),
              ),
              const NavigationRailDestination(
                icon: Icon(Icons.chat_bubble_outline),
                selectedIcon: Icon(Icons.chat),
                label: Text('Chat'),
              ),
              NavigationRailDestination(
                icon: StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance.collection('malpractice_logs').snapshots(),
                  builder: (context, snapshot) {
                    final count = snapshot.hasData ? snapshot.data!.docs.length : 0;
                    return Badge(
                      isLabelVisible: count > 0,
                      label: Text('$count'),
                      child: const Icon(Icons.security_outlined),
                    );
                  },
                ),
                selectedIcon: const Icon(Icons.security),
                label: const Text('Security'),
              ),
              NavigationRailDestination(
                icon: StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance.collection('password_requests').where('status', isEqualTo: 'pending').snapshots(),
                  builder: (context, snapshot) {
                    final count = snapshot.hasData ? snapshot.data!.docs.length : 0;
                    return Badge(
                      isLabelVisible: count > 0,
                      label: Text('$count'),
                      child: const Icon(Icons.key_outlined),
                    );
                  },
                ),
                selectedIcon: const Icon(Icons.key),
                label: const Text('Passwords'),
              ),
            ],
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: KeyedSubtree(
                key: ValueKey<int>(_selectedIndex),
                child: content,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class PerformanceChartPainter extends CustomPainter {
  final List<double> scores; // Dummy or real scores (e.g. out of 100)
  final Color barColor;

  PerformanceChartPainter({required this.scores, required this.barColor});

  @override
  void paint(Canvas canvas, Size size) {
    if (scores.isEmpty) return;

    final paint = Paint()
      ..color = barColor
      ..style = PaintingStyle.fill;
      
    final linePaint = Paint()
      ..color = Colors.grey.withValues(alpha: 0.3)
      ..strokeWidth = 1;

    // Draw baseline
    canvas.drawLine(Offset(0, size.height), Offset(size.width, size.height), linePaint);

    final barWidth = (size.width / scores.length) * 0.6;
    final spacing = (size.width / scores.length) * 0.4;

    for (int i = 0; i < scores.length; i++) {
      final score = scores[i].clamp(0.0, 100.0); // Assuming 0-100 scale
      final barHeight = (score / 100) * size.height;
      final x = i * (barWidth + spacing) + spacing / 2;
      final y = size.height - barHeight;

      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, barWidth, barHeight),
        const Radius.circular(4),
      );

      canvas.drawRRect(rect, paint);
    }
  }

  @override
  bool shouldRepaint(covariant PerformanceChartPainter oldDelegate) {
    return oldDelegate.scores != scores || oldDelegate.barColor != barColor;
  }
}
