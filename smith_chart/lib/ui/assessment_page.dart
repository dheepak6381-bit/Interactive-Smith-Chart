import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:smith_chart/state/auth_state.dart';
import 'package:smith_chart/state/circuit_state.dart';
import 'package:smith_chart/ui/examples_page.dart';
import 'package:smith_chart/ui/glass_panel.dart';
import 'package:smith_chart/main.dart' show SmithChartHomeScreen;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class RFQuestion {
  final String intro;
  final String question;
  final List<String> options;
  final int correctIndex;

  RFQuestion({
    required this.intro,
    required this.question,
    required this.options,
    required this.correctIndex,
  });
}

class AssessmentPage extends StatefulWidget {
  const AssessmentPage({super.key});

  @override
  State<AssessmentPage> createState() => _AssessmentPageState();
}

class _AssessmentPageState extends State<AssessmentPage> {
  final List<RFQuestion> _allQuestions = [
    RFQuestion(
      intro: "Impedance (Z) is the combined effect of resistance and reactance. In RF, we aim for 50Ω.",
      question: "If a load is purely resistive and exactly 50Ω, where is it located on the Smith Chart?",
      options: ["The very center", "The outer edge", "The bottom pole", "The top pole"],
      correctIndex: 0,
    ),
    RFQuestion(
      intro: "VSWR tells us how much power is reflected. A VSWR of 1.0 means no reflections (perfect match).",
      question: "Which VSWR value indicates the worst possible match?",
      options: ["1.0", "2.0", "5.0", "Infinity"],
      correctIndex: 3,
    ),
    RFQuestion(
      intro: "Transmission lines rotate the impedance around the chart without changing the VSWR magnitude.",
      question: "If you add a transmission line, the impedance moves along a circle of constant...?",
      options: ["Resistance", "Reactance", "VSWR", "Inductance"],
      correctIndex: 2,
    ),
    RFQuestion(
      intro: "Stubs are shunt elements. Parallel elements are easier to visualize as Admittance (Y).",
      question: "Adding a 'Shunt Stub' primarily changes which component of the load?",
      options: ["Resistance", "Conductance", "Susceptance", "Magnitude"],
      correctIndex: 2,
    ),
    RFQuestion(
      intro: "The reflection coefficient (Gamma) is a complex number from 0 to 1.",
      question: "If the load is a Short Circuit (0Ω), what is the magnitude of the reflection coefficient?",
      options: ["0.0", "0.5", "1.0", "-1.0"],
      correctIndex: 2,
    ),
    RFQuestion(
      intro: "Complex numbers in RF are written as Z = R + jX.",
      question: "If the imaginary part (X) is positive, the load is categorized as...?",
      options: ["Inductive", "Capacitive", "Resistive", "Reflective"],
      correctIndex: 0,
    ),
    RFQuestion(
      intro: "The center of the Smith Chart represents the 'System Impedance' (Zo).",
      question: "What is the standard System Impedance used in most RF communication systems?",
      options: ["75Ω", "50Ω", "120Ω", "300Ω"],
      correctIndex: 1,
    ),
    RFQuestion(
      intro: "Wavelength (λ) determines the physical length of stubs and lines.",
      question: "Moving 0.25λ on a transmission line results in a rotation of how many degrees on the Smith Chart?",
      options: ["90°", "180°", "360°", "45°"],
      correctIndex: 1,
    ),
    RFQuestion(
      intro: "Return Loss (RL) is vs VSWR. RL = -20 log|Γ|.",
      question: "Which Return Loss value represents a better match?",
      options: ["5 dB", "10 dB", "20 dB", "0 dB"],
      correctIndex: 2,
    ),
    RFQuestion(
      intro: "The constant resistance circles all pass through the open-circuit point.",
      question: "Where is the Open Circuit (Z = ∞) point on the Smith Chart?",
      options: ["Left side", "Right side", "Center", "Top"],
      correctIndex: 1,
    ),
    RFQuestion(
      intro: "Shunt Capacitors move the position clockwise on a constant conductance circle.",
      question: "Adding a Capacitor in parallel (shunt) to a load...?",
      options: ["Adds Inductance", "Adds Capacitance", "Cancels Inductive Reactance", "Increases VSWR always"],
      correctIndex: 2,
    ),
    RFQuestion(
      intro: "A λ/4 (Quarter-wave) transformer can match a resistive load to a line.",
      question: "What is the primary role of a Quarter-Wave Transformer?",
      options: ["Phase shifting", "Impedance Inversion", "Power Amplification", "Frequency Doubling"],
      correctIndex: 1,
    ),
    RFQuestion(
      intro: "A Smith Chart is a polar plot of the reflection coefficient.",
      question: "The center of the Smith Chart represents what reflection coefficient (Gamma) magnitude?",
      options: ["0", "0.5", "1", "Infinity"],
      correctIndex: 0,
    ),
    RFQuestion(
      intro: "Admittance (Y) is the inverse of Impedance (Z). Y = G + jB.",
      question: "On the Smith Chart, where is the point of zero Admittance (Y = 0)?",
      options: ["Left side (Short)", "Right side (Open)", "Center", "Top"],
      correctIndex: 1,
    ),
    RFQuestion(
      intro: "Moving towards the generator means moving away from the load.",
      question: "Which direction corresponds to 'Wavelengths Toward Generator' (WTG) on the Smith Chart?",
      options: ["Clockwise", "Counter-Clockwise", "Inwards", "Outwards"],
      correctIndex: 0,
    ),
  ];

  List<RFQuestion> _selectedQuestions = [];
  int _currentIndex = 0;
  int _score = 0;
  bool _showIntro = true;
  bool _isLoading = true;
  bool _isFinished = false;

  @override
  void initState() {
    super.initState();
    _loadQuestions();
  }

  Future<void> _loadQuestions() async {
    final user = FirebaseAuth.instance.currentUser;
    List<String> answeredQuestions = [];

    if (user != null) {
      try {
        final query = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('activity')
            .get()
            .timeout(const Duration(seconds: 2));
        answeredQuestions = query.docs
            .map((doc) => doc.data()['question'] as String? ?? "")
            .toList();
      } catch (e) {
        debugPrint("Error fetching activity: $e");
      }
    }

    // Filter out answered questions to ensure NO REPETITION
    final available = _allQuestions.where((q) => !answeredQuestions.contains(q.question)).toList();
    
    if (available.isEmpty) {
      if (mounted) {
        setState(() {
          _score = 5;
          _isFinished = true;
          _isLoading = false;
        });
      }
      return;
    }

    available.shuffle();
    
    // Pick up to 5 questions
    final count = available.length < 5 ? available.length : 5;
    
    if (mounted) {
      setState(() {
        _selectedQuestions = available.take(count).toList();
        _isLoading = false;
      });
    }
  }

  void _handleAnswer(int index) {
    if (_selectedQuestions.isEmpty || _currentIndex >= _selectedQuestions.length) return;
    
    final currentQ = _selectedQuestions[_currentIndex];
    final isCorrect = index == currentQ.correctIndex;
    
    if (isCorrect) {
      _score++;
    }

    // Log activity in background without blocking UI flow
    unawaited(
      Provider.of<AuthState>(context, listen: false)
          .logAssessmentActivity(
            currentQ.question,
            currentQ.options[index],
            currentQ.options[currentQ.correctIndex],
            isCorrect,
          )
          .catchError((e) => debugPrint("Error logging activity: $e")),
    );

    if (_currentIndex < _selectedQuestions.length - 1) {
      setState(() {
        _currentIndex++;
        _showIntro = true;
      });
    } else {
      setState(() {
        _isFinished = true;
      });
    }
  }

  Widget _buildResultView() {
    final bool passed = _score >= (_selectedQuestions.length * 0.6).ceil() || _selectedQuestions.isEmpty;
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Center(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: GlassPanel(
              child: Padding(
                padding: const EdgeInsets.all(40.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      passed ? Icons.verified : Icons.error_outline,
                      color: passed ? const Color(0xFF00FF88) : Colors.redAccent,
                      size: 80,
                    ),
                    const SizedBox(height: 24),
                    Text(
                      passed ? "ASSESSMENT PASSED" : "RETRY RECOMMENDED",
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 24,
                        letterSpacing: 1.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _selectedQuestions.isEmpty 
                          ? "You have completed all available questions! Excellent work."
                          : "You got $_score out of ${_selectedQuestions.length} correct.",
                      style: const TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 40),
                    if (passed)
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF00FF88),
                          foregroundColor: const Color(0xFF0F172A),
                          padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 20),
                        ),
                        onPressed: () {
                          final auth = Provider.of<AuthState>(context, listen: false);
                          auth.completeAssessment(_score);
                          if (Navigator.canPop(context)) {
                            Navigator.pop(context);
                          }
                        },
                        child: const Text("CONTINUE TO HOME DASHBOARD", style: TextStyle(fontWeight: FontWeight.bold)),
                      )
                    else ...[
                      const Text(
                        "You did not pass the assessment. Please complete the interactive tutorial to gain access.",
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white54, fontSize: 13, height: 1.6),
                      ),
                      const SizedBox(height: 32),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF6200EE),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 20),
                        ),
                        onPressed: () {
                          final auth = Provider.of<AuthState>(context, listen: false);
                          auth.completeAssessment(_score, passed: false);

                          final circuitState = Provider.of<CircuitState>(context, listen: false);
                          if (Navigator.canPop(context)) {
                            Navigator.pop(context);
                          } else {
                            Navigator.of(context).pushReplacement(
                              MaterialPageRoute(
                                builder: (_) => ExamplesPage(
                                  state: circuitState,
                                  onBack: () => Navigator.of(context).pop(),
                                  onApply: () {},
                                ),
                              ),
                            );
                          }
                        },
                        child: const Text("GO TO INTERACTIVE TUTORIAL"),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Color(0xFF0F172A),
        body: Center(child: CircularProgressIndicator(color: Color(0xFF00FF88))),
      );
    }

    if (_isFinished || _selectedQuestions.isEmpty) {
      return _buildResultView();
    }

    final q = _selectedQuestions[_currentIndex];
    final totalQ = _selectedQuestions.length;

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: GlassPanel(
              child: Padding(
                padding: const EdgeInsets.all(32.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LinearProgressIndicator(
                      value: (_currentIndex + 1) / totalQ,
                      backgroundColor: Colors.white10,
                      color: const Color(0xFF00FF88),
                    ),
                    const SizedBox(height: 32),
                    Text(
                      "LEVEL CHECK: QUESTION ${_currentIndex + 1}/$totalQ",
                      style: const TextStyle(
                        color: Color(0xFF00FF88),
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (_showIntro) ...[
                      const Text(
                        "CONCEPT INTRODUCTION",
                        style: TextStyle(
                          color: Colors.white70,
                          fontWeight: FontWeight.bold,
                          fontSize: 10,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        q.intro,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 32),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF6200EE),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                        ),
                        onPressed: () => setState(() => _showIntro = false),
                        child: const Text("I UNDERSTAND, SHOW QUESTION"),
                      ),
                    ] else ...[
                      Text(
                        q.question,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 32),
                      ...List.generate(q.options.length, (i) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12.0),
                          child: InkWell(
                            onTap: () => _handleAnswer(i),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.white10),
                              ),
                              child: Text(
                                q.options[i],
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
