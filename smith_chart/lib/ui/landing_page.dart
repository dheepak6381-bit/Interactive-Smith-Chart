import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:smith_chart/ui/hover_card.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'package:smith_chart/state/auth_state.dart';
import 'package:smith_chart/ui/profile_page.dart';
import 'package:smith_chart/ui/chat_page.dart';
import 'package:smith_chart/ui/schedule_page.dart';

class LandingPage extends StatelessWidget {
  final VoidCallback onStartEngineering;
  final VoidCallback onStartExam;
  final VoidCallback onStartTutorials;
  final VoidCallback onViewHistory;

  const LandingPage({
    required this.onStartEngineering,
    required this.onStartExam,
    required this.onStartTutorials,
    required this.onViewHistory,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final userName = Provider.of<AuthState>(context).userName ?? 'Student';

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(Icons.person, color: Theme.of(context).colorScheme.primary),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfilePage())),
          ),
          IconButton(
            icon: Icon(Icons.logout, color: Theme.of(context).colorScheme.primary),
            onPressed: () => Provider.of<AuthState>(context, listen: false).logout(),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: Stack(
        children: [
          // Background Glow
          Positioned(
            top: -150,
            left: MediaQuery.of(context).size.width / 2 - 200,
            child: Container(
              width: 400,
              height: 400,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ).animate(onPlay: (c) => c.repeat(reverse: true)).scaleXY(end: 1.2, duration: 3.seconds),
          
          // Background Equipment Art
          Positioned(
            top: 100,
            left: 50,
            child: Opacity(
              opacity: isDark ? 0.05 : 0.03,
              child: Transform.rotate(
                angle: -0.5,
                child: const Icon(Icons.architecture, size: 300),
              ),
            ),
          ).animate(onPlay: (c) => c.repeat(reverse: true)).rotate(end: 0.02, duration: 4.seconds),
          Positioned(
            bottom: -50,
            right: -20,
            child: Opacity(
              opacity: isDark ? 0.05 : 0.03,
              child: Transform.rotate(
                angle: 0.2,
                child: const Icon(Icons.square_foot, size: 400),
              ),
            ),
          ).animate(onPlay: (c) => c.repeat(reverse: true)).slideY(end: -0.05, duration: 5.seconds),
          Positioned(
            top: MediaQuery.of(context).size.height * 0.4,
            left: MediaQuery.of(context).size.width * 0.65,
            child: Opacity(
              opacity: isDark ? 0.03 : 0.02,
              child: Transform.rotate(
                angle: 0.8,
                child: const Icon(Icons.compass_calibration, size: 250),
              ),
            ),
          ).animate(onPlay: (c) => c.repeat(reverse: true)).rotate(end: 0.05, duration: 6.seconds),

          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 40.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Active Exam Banner
                    StreamBuilder<QuerySnapshot>(
                      stream: FirebaseFirestore.instance.collection('schedule').where('isActive', isEqualTo: true).where('type', isEqualTo: 'test').limit(1).snapshots(),
                      builder: (context, snapshot) {
                        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) return const SizedBox.shrink();
                        final testData = snapshot.data!.docs.first.data() as Map<String, dynamic>;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 32),
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: Colors.redAccent.withValues(alpha: 0.1),
                            border: Border.all(color: Colors.redAccent, width: 2),
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(color: Colors.redAccent.withValues(alpha: 0.2), blurRadius: 20, spreadRadius: 5),
                            ],
                          ),
                          child: Column(
                            children: [
                              const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 32),
                                  SizedBox(width: 12),
                                  Text("ACTIVE EXAM IN PROGRESS", style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 22, letterSpacing: 2)),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(testData['title'] ?? 'Exam', style: TextStyle(color: isDark ? Colors.white : Colors.black87, fontSize: 18, fontWeight: FontWeight.w500)),
                              const SizedBox(height: 24),
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.redAccent, 
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                                  textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                ),
                                onPressed: onStartExam,
                                icon: const Icon(Icons.security),
                                label: const Text("ENTER EXAM MODE (ANTI-CHEAT ON)"),
                              ).animate(onPlay: (c) => c.repeat(reverse: true)).scaleXY(end: 1.05, duration: 800.ms),
                            ],
                          ),
                        ).animate().fadeIn(duration: 500.ms).slideY(begin: -0.2);
                      },
                    ),

                    // Personalized Header
                    Text(
                      "Welcome back, $userName!",
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ).animate().fadeIn(duration: 800.ms).slideY(begin: -0.1),
                    const SizedBox(height: 8),
                    Text(
                      "What would you like to learn today?",
                      style: TextStyle(
                        fontSize: 18,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                    ).animate().fadeIn(duration: 800.ms, delay: 200.ms).slideY(begin: -0.1),
                    const SizedBox(height: 60),

                    // Main Action Cards
                    Wrap(
                      spacing: 32,
                      runSpacing: 32,
                      alignment: WrapAlignment.center,
                      children: [
                        _buildLandingCard(
                          context,
                          title: 'ENGINEERING LAB',
                          subtitle: 'Advanced design & verification',
                          icon: Icons.architecture,
                          color: Theme.of(context).colorScheme.primary,
                          onTap: onStartEngineering,
                        ),
                        _buildLandingCard(
                          context,
                          title: 'INTERACTIVE TUTORIALS',
                          subtitle: 'Learn Smith Chart by example',
                          icon: Icons.auto_stories,
                          color: Theme.of(context).colorScheme.secondary,
                          onTap: onStartTutorials,
                        ),
                        _buildLandingCard(
                          context,
                          title: 'DOUBT CLEARING',
                          subtitle: 'Chat directly with Faculty',
                          icon: Icons.chat_bubble_outline,
                          color: Colors.blueAccent,
                          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChatPage())),
                        ),
                        _buildLandingCard(
                          context,
                          title: 'SCHEDULE & EXAMS',
                          subtitle: 'View upcoming tests & homework',
                          icon: Icons.calendar_month,
                          color: Colors.orangeAccent,
                          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SchedulePage())),
                        ),
                        _buildLandingCard(
                          context,
                          title: 'AI SESSION HISTORY',
                          subtitle: 'Review solved lab problems',
                          icon: Icons.history,
                          color: Colors.purpleAccent,
                          onTap: onViewHistory,
                        ),
                      ],
                    ).animate().fadeIn(duration: 800.ms, delay: 400.ms).slideY(begin: 0.1),

                    const SizedBox(height: 80),
                    Text(
                      '© 2026 Akatsuki | RF Excellence',
                      style: TextStyle(
                        color: Theme.of(context).hintColor.withValues(alpha: 0.5),
                        fontSize: 12,
                        letterSpacing: 2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLandingCard(
    BuildContext context, {
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return HoverCard(
      title: title,
      subtitle: subtitle,
      icon: icon,
      color: color,
      onTap: onTap,
    );
  }
}
