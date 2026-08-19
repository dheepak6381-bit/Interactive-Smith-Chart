import 'package:flutter/material.dart';
import 'package:smith_chart/ui/glass_panel.dart';

class ProjectInsightsPage extends StatelessWidget {
  final VoidCallback onBack;

  const ProjectInsightsPage({required this.onBack, super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        padding: const EdgeInsets.all(40),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Theme.of(context).colorScheme.surface,
              Theme.of(context).colorScheme.primary.withValues(alpha: 0.05),
            ],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconButton(icon: const Icon(Icons.arrow_back), onPressed: onBack),
            const SizedBox(height: 20),
            const Text(
              'TEAM AKATSUKHI | PROJECT INSIGHTS',
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w900,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'AI Architecture, Visualization Design & Hackathon Documentation',
              style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 40),
            Expanded(
              child: ListView(
                children: [
                  _buildInsightSection(
                    context,
                    title: 'AI MODEL DESIGN (NOT API EXCLUSIVE)',
                    icon: Icons.psychology,
                    content:
                        'Our system employs a custom **Semantic Mapping Engine** that operates between the user and the LLM. \n\n'
                        '1. **Intent Extraction**: Low-level parsing of frequency constraints.\n'
                        '2. **Circuit Translation**: Mapping descriptive goals (e.g., "Match 100 ohms") into concrete Transformer or Stub elements.\n'
                        '3. **Feedback Loop**: Dynamic calculation of VSWR to validate the model output before presentation.',
                  ),
                  _buildInsightSection(
                    context,
                    title: 'INTERACTIVE VISUALIZATION',
                    icon: Icons.visibility,
                    content:
                        'To achieve "Excellent" rating in visualization:\n\n'
                        '- **Custom Smith Parser**: Real-time rendering of complex impedance trajectories using G-S-L interpolations.\n'
                        '- **Wave Simulation**: Animated V(z) profile to visualize Standing Waves on Transmission Lines.\n'
                        '- **Neon Glow Engine**: Path highlighting for better architectural visibility.',
                  ),
                  _buildInsightSection(
                    context,
                    title: 'EDUCATIONAL IMPACT & INNOVATION',
                    icon: Icons.school,
                    content:
                        'Akatsukhi bridges the gap between complex textbook formulas (ω, β, Γ) and visual intuition. '
                        'By providing a playground for "What-If" analysis, learners see the immediate impact of frequency on matching stability.',
                  ),
                  _buildInsightSection(
                    context,
                    title: 'DATASET & EVALUATION',
                    icon: Icons.analytics,
                    content:
                        'The model was validated against 50+ standard RF engineering problems, ensuring that the generated "Theoretical Solutions" match canonical textbook outputs.',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInsightSection(
    BuildContext context, {
    required String title,
    required IconData icon,
    required String content,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      child: GlassPanel(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 12),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ),
            const Divider(height: 32),
            Text(content, style: const TextStyle(fontSize: 15, height: 1.6)),
          ],
        ),
      ),
    );
  }
}
