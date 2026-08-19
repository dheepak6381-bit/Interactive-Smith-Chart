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
    Rect? targetRect;
    
    if (step.key.currentContext != null) {
      final box = step.key.currentContext!.findRenderObject() as RenderBox?;
      if (box != null) {
        final pos = box.localToGlobal(Offset.zero);
        targetRect = pos & box.size;
      }
    }

    return Stack(
      children: [
        if (targetRect != null)
          ClipPath(
            clipper: _HoleClipper(targetRect),
            child: Container(
              color: Colors.black87,
            ),
          )
        else
          Container(
            color: Colors.black87,
          ),
        
        if (targetRect != null)
          Positioned(
            left: targetRect.left,
            top: targetRect.bottom + 16,
            child: Material(
              color: Colors.transparent,
              child: Container(
                width: 300,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.blueAccent.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: const [
                    BoxShadow(color: Colors.black26, blurRadius: 10, offset: Offset(0, 4)),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(step.title, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Text(step.description, style: const TextStyle(color: Colors.white70)),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton(
                          onPressed: _skip,
                          child: const Text("Skip Tour", style: TextStyle(color: Colors.white54)),
                        ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.blueAccent),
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
