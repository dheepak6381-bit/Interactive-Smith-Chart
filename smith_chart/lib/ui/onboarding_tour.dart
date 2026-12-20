import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class OnboardingStep {
  final GlobalKey key;
  final String title;
  final String description;

  OnboardingStep({
    required this.key,
    required this.title,
    required this.description,
  });
}

class OnboardingTour extends StatefulWidget {
  final List<OnboardingStep> steps;
  final VoidCallback onComplete;

  const OnboardingTour({
    required this.steps,
    required this.onComplete,
    super.key,
  });

  @override
  State<OnboardingTour> createState() => _OnboardingTourState();
}

class _OnboardingTourState extends State<OnboardingTour> {
  int _currentStep = 0;

  @override
  void initState() {
    super.initState();
    _markSeen();
  }

  Future<void> _markSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('hasSeenOnboarding', true);
  }

  void _nextStep() {
    if (_currentStep < widget.steps.length - 1) {
      setState(() {
        _currentStep++;
      });
    } else {
      widget.onComplete();
    }
  }

  void _skip() {
    widget.onComplete();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.steps.isEmpty) return const SizedBox.shrink();

    final step = widget.steps[_currentStep];
    final screen = MediaQuery.of(context).size;
    Rect? targetRect;

    if (step.key.currentContext != null) {
      final box = step.key.currentContext!.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize) {
        final pos = box.localToGlobal(Offset.zero);
        targetRect = pos & box.size;
      }
    }

    final cardWidth = (screen.width - 32).clamp(240.0, 320.0);
    final rawLeft = targetRect?.left ?? (screen.width - cardWidth) / 2;
    final clampedLeft = rawLeft.clamp(16.0, (screen.width - cardWidth - 16).clamp(16.0, screen.width));

    double cardTop;
    if (targetRect == null) {
      cardTop = (screen.height - 200).clamp(64.0, screen.height) / 2;
    } else if (targetRect.bottom + 210 <= screen.height) {
      cardTop = targetRect.bottom + 16;
    } else if (targetRect.top - 210 >= 56) {
      cardTop = targetRect.top - 200;
    } else {
      cardTop = (screen.height - 210).clamp(72.0, screen.height) / 2;
    }

    return Stack(
      children: [
        if (targetRect != null)
          ClipPath(
            clipper: _HoleClipper(targetRect),
            child: Container(
              color: Colors.black.withValues(alpha: 0.78),
            ),
          )
        else
          Container(
            color: Colors.black.withValues(alpha: 0.78),
          ),
        Positioned(
          left: clampedLeft,
          top: cardTop,
          child: Material(
            color: Colors.transparent,
            child: Container(
              width: cardWidth,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF102A43),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF0F766E), width: 1.5),
                boxShadow: const [
                  BoxShadow(color: Colors.black38, blurRadius: 12, offset: Offset(0, 4)),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(step.title, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text(step.description, style: const TextStyle(color: Color(0xFFD9E2EC), fontSize: 13)),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton(
                        onPressed: _skip,
                        child: const Text("Skip Tour", style: TextStyle(color: Color(0xFF9FB3C8))),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0F766E),
                          foregroundColor: Colors.white,
                        ),
                        onPressed: _nextStep,
                        child: Text(_currentStep < widget.steps.length - 1 ? "Next" : "Done"),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HoleClipper extends CustomClipper<Path> {
  final Rect hole;
  _HoleClipper(this.hole);

  @override
  Path getClip(Size size) {
    final path = Path()..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final holePath = Path()..addRRect(RRect.fromRectAndRadius(hole.inflate(8), const Radius.circular(8)));
    return Path.combine(PathOperation.difference, path, holePath);
  }

  @override
  bool shouldReclip(_HoleClipper oldClipper) => hole != oldClipper.hole;
}
