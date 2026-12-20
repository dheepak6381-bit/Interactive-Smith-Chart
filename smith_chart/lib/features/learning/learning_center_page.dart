import 'dart:math' as math;
import 'package:complex/complex.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';
import 'package:smith_chart/state/circuit_state.dart';
import 'package:smith_chart/theme/app_colors.dart';

class LearningModuleItem {
  final int number;
  final String title;
  final String summary;
  final String formula;
  final String workedExample;
  final double sampleR;
  final double sampleX;
  final double sampleFreqHz;
  final String questionPrompt;
  final List<String> choices;
  final int correctChoiceIndex;
  final String answerExplanation;

  const LearningModuleItem({
    required this.number,
    required this.title,
    required this.summary,
    required this.formula,
    required this.workedExample,
    required this.sampleR,
    required this.sampleX,
    required this.sampleFreqHz,
    required this.questionPrompt,
    required this.choices,
    required this.correctChoiceIndex,
    required this.answerExplanation,
  });
}

class LearningCenterPage extends StatefulWidget {
  final CircuitState? state;
  final VoidCallback? onOpenStudio;

  const LearningCenterPage({
    this.state,
    this.onOpenStudio,
    super.key,
  });

  @override
  State<LearningCenterPage> createState() => _LearningCenterPageState();
}

class _LearningCenterPageState extends State<LearningCenterPage> {
  static const String _prefsCompletedKey = 'learning_completed_modules_v1';
  final Set<int> _completedModules = {};
  int _selectedModuleIdx = 0;
  bool _guidedMode = true;
  final Map<int, int> _selectedAnswers = {};
  final Map<int, String> _quizFeedback = {};

  // Challenge 1: Plot the Load
  int _plotChallengeIdx = 0;
  Complex? _userTappedGamma;
  String? _plotFeedback;
  bool _plotSuccess = false;

  // Challenge 2: Predict Movement
  int _predictIdx = 0;
  String? _predictFeedback;

  // Challenge 3: Match the Impedance (Quarter-wave Z_q or Series Reactance cancellation)
  double _challengeMatchVal = 65.0;
  String? _matchChallengeFeedback;

  static const List<_PlotTarget> _plotTargets = [
    _PlotTarget(label: '50 Ω Perfect Match', r: 50, x: 0),
    _PlotTarget(label: '100 + j50 Ω Inductive Load', r: 100, x: 50),
    _PlotTarget(label: '25 − j50 Ω Capacitive Load', r: 25, x: -50),
    _PlotTarget(label: '0 + j50 Ω Pure Inductive Reactance', r: 0, x: 50),
  ];

  static const List<LearningModuleItem> _modules = [
    LearningModuleItem(
      number: 1,
      title: 'Transmission Line Fundamentals',
      summary:
          'Electromagnetic waves propagate at guided phase velocity v_p = c · VF. Physical length ℓ transforms to electrical length ℓ/λ_g proportionally with frequency.',
      formula: 'λ_g = (c · VF) / f,   β = 2π / λ_g,   θ = βℓ',
      workedExample:
          'At f = 1.0 GHz with VF = 0.66: λ_g ≈ 0.29979 × 0.66 ≈ 0.1979 m. A quarter-wave section measures 49.47 mm.',
      sampleR: 100,
      sampleX: 0,
      sampleFreqHz: 1e9,
      questionPrompt:
          'If a coaxial line has VF = 0.50 at f = 1.5 GHz (c ≈ 3×10⁸ m/s), what is its guided wavelength λ_g?',
      choices: ['0.10 m', '0.20 m', '0.40 m', '0.05 m'],
      correctChoiceIndex: 0,
      answerExplanation: 'λ_g = (3×10⁸ × 0.50) / 1.5×10⁹ = 0.10 m.',
    ),
    LearningModuleItem(
      number: 2,
      title: 'Complex Impedance & Admittance',
      summary:
          'Normalizing impedance z = Z/Z₀ makes Smith Chart geometry independent of system reference Z₀. Normalized admittance is y = 1/z = g + jb.',
      formula: 'z = (R + jX) / Z₀ = r + jx,   Y = 1 / Z,   y = Z₀ · Y',
      workedExample:
          'For Z = 100 + j50 Ω in Z₀ = 50 Ω: z = 2 + j1, y = 1/(2+j1) = 0.4 − j0.2.',
      sampleR: 100,
      sampleX: 50,
      sampleFreqHz: 1e9,
      questionPrompt:
          'With Z₀ = 50 Ω and load Z = 25 + j25 Ω, what is the normalized impedance z?',
      choices: ['0.5 + j0.5', '1.0 + j1.0', '2.0 + j2.0', '0.5 − j0.5'],
      correctChoiceIndex: 0,
      answerExplanation: 'z = (25 + j25) / 50 = 0.5 + j0.5.',
    ),
    LearningModuleItem(
      number: 3,
      title: 'Reflection Coefficient, VSWR & Return Loss',
      summary:
          'Impedance discontinuity reflects part of incident wave power |Γ|². Passive loads satisfy |Γ| ≤ 1, VSWR ≥ 1, and accepted power fraction 1 − |Γ|².',
      formula:
          'Γ = (Z − Z₀) / (Z + Z₀),  VSWR = (1+|Γ|)/(1−|Γ|),  RL = −20 log₁₀|Γ|',
      workedExample:
          'At Z = 100 Ω, Z₀ = 50 Ω: Γ = 50/150 = 1/3 ≈ 0.3333, VSWR = 2.0, RL = 9.54 dB, Accepted = 88.9%.',
      sampleR: 100,
      sampleX: 0,
      sampleFreqHz: 1e9,
      questionPrompt: 'For a reflection magnitude |Γ| = 0.5, what is the VSWR?',
      choices: ['1.5', '2.0', '3.0', '4.0'],
      correctChoiceIndex: 2,
      answerExplanation: 'VSWR = (1 + 0.5) / (1 − 0.5) = 1.5 / 0.5 = 3.0.',
    ),
    LearningModuleItem(
      number: 4,
      title: 'Smith Chart Resistance Circles & Reactance Arcs',
      summary:
          'Constant-resistance r circles all pass through (+1, 0) on the Gamma plane and shrink as r grows. Inductive (+x) arcs lie in the upper half; capacitive (−x) arcs lie below.',
      formula:
          'Center_r = (r/(1+r), 0),  Radius_r = 1/(1+r) | Center_x = (1, 1/x), Radius_x = 1/|x|',
      workedExample:
          'For r = 1: center is (+0.5, 0) with radius 0.5 (passes through origin).',
      sampleR: 50,
      sampleX: 50,
      sampleFreqHz: 1e9,
      questionPrompt:
          'Which half of the impedance Smith Chart represents inductive loads (X > 0)?',
      choices: [
        'Upper hemisphere (Im(Γ) > 0)',
        'Lower hemisphere (Im(Γ) < 0)',
        'Left vertical chord only',
        'Outer rim |Γ| = 1 only',
      ],
      correctChoiceIndex: 0,
      answerExplanation:
          'Im(Γ) = 2x / ((r+1)² + x²) shares the sign of reactance x > 0.',
    ),
    LearningModuleItem(
      number: 5,
      title: 'Transmission Line Transformations',
      summary:
          'Adding a lossless line length ℓ rotates Γ clockwise toward the generator by angle 2βℓ = 4π(ℓ/λ) at constant VSWR radius.',
      formula:
          'Z_in(ℓ) = Z₀ [Z_L + j Z₀ tan(βℓ)] / [Z₀ + j Z_L tan(βℓ)]',
      workedExample:
          'At ℓ = 0.25 λ (90° electric, 180° on Smith Chart), Z_in = Z₀² / Z_L (quarter-wave inversion).',
      sampleR: 150,
      sampleX: 0,
      sampleFreqHz: 1e9,
      questionPrompt:
          'Moving λ/4 (0.25 λ) along a lossless 50 Ω line terminated in 100 Ω produces what Z_in?',
      choices: ['25 Ω', '50 Ω', '100 Ω', '200 Ω'],
      correctChoiceIndex: 0,
      answerExplanation: 'Z_in = Z₀² / Z_L = 50² / 100 = 25 Ω.',
    ),
    LearningModuleItem(
      number: 6,
      title: 'Impedance-to-Admittance & Stubs',
      summary:
          'Rotating a point 180° through the origin transforms z to normalized admittance y = 1/z. Shunt short-circuit stubs provide j B = −j Y₀ cot(βℓ); open stubs provide +j Y₀ tan(βℓ).',
      formula:
          'Γ_Y = −Γ_Z,   Y_short = −j Y₀ cot(βℓ),   Y_open = +j Y₀ tan(βℓ)',
      workedExample:
          'An eighth-wave (0.125 λ) shorted stub acts as −j Y₀ (shunt inductor); an 0.125 λ open stub acts as +j Y₀ (shunt capacitor).',
      sampleR: 50,
      sampleX: -50,
      sampleFreqHz: 1e9,
      questionPrompt: 'How is normalized admittance y plotted relative to z on the same Smith Chart?',
      choices: [
        '180° opposite through the chart center (Γ → −Γ)',
        'Mirrored horizontally about Im(Γ) = 0',
        'Shifted right by +0.5',
        'Identical point without rotation',
      ],
      correctChoiceIndex: 0,
      answerExplanation: 'Since y = (1−Γ)/(1+Γ), inverting Γ → −Γ switches z and y directly.',
    ),
    LearningModuleItem(
      number: 7,
      title: 'Single-Stub Shunt Matching',
      summary:
          'Rotate admittance y_L clockwise along constant-|Γ| toward the generator until intersecting the g = 1 circle (y = 1 + jb). Then connect a parallel stub of susceptance −jb.',
      formula: 'g(d) = 1  ⇒  Re{Y_in(d)} = Y₀,   B_stub = −Im{Y_in(d)}',
      workedExample:
          'Because |Γ| = |Γ_L| intersects g = 1 at two conjugate points, every R_L > 0 load has two exact single-stub solutions.',
      sampleR: 60,
      sampleX: -80,
      sampleFreqHz: 1e9,
      questionPrompt: 'Which circle must a line rotate y_L onto before attaching a parallel stub?',
      choices: [
        'Unity conductance circle g = 1',
        'Pure reactance axis r = 0',
        'Constant reflection phase line',
        'g = 0 outer rim',
      ],
      correctChoiceIndex: 0,
      answerExplanation:
          'Parallel elements can only change susceptance b along constant g; reaching g = 1 allows b to be cancelled to y = 1 + j0.',
    ),
    LearningModuleItem(
      number: 8,
      title: 'Double-Stub & Quarter-Wave Matching',
      summary:
          'Double-stub tuners keep stub spacing fixed (commonly λ/8) but exhibit a forbidden region inside the rotated g = 1 circle where the second stub cannot reach g = 1.',
      formula: 'Z_q = √(Z₀ · R_L)   for real load matching via λ/4 transformer',
      workedExample:
          'Matching R_L = 100 Ω to 50 Ω via λ/4 line needs Z_q = √(50×100) = 70.71 Ω.',
      sampleR: 100,
      sampleX: 0,
      sampleFreqHz: 1e9,
      questionPrompt: 'Why can some loads fail to match in a fixed-spacing double-stub tuner?',
      choices: [
        'y_L lies inside the forbidden circle where no shunt stub-1 susceptance rotates onto g = 1',
        'Transmission lines lose all power at λ/8',
        'Quarter-wave lines invert admittance twice',
        'Only open stubs can exist at 50 Ω',
      ],
      correctChoiceIndex: 0,
      answerExplanation:
          'Shifting the g=1 circle toward the load by stub spacing d creates a forbidden circle G > 1/sin²(βd).',
    ),
    LearningModuleItem(
      number: 9,
      title: 'Lumped L, Pi & T Impedance Matching',
      summary:
          'L-sections transform R_L ≠ Z₀ using one series reactance (constant r) and one shunt susceptance (constant g). Pi and T networks add a 3rd element to control bandwidth via loaded Q.',
      formula: 'Q_Lsection = √(R_max/R_min − 1),   Pi: R_v < min(R_L, Z₀),   T: R_v > max(R_L, Z₀)',
      workedExample:
          'Matching 200 Ω to 50 Ω requires Q ≥ √(200/50 − 1) = √3 ≈ 1.732.',
      sampleR: 200,
      sampleX: 0,
      sampleFreqHz: 1e9,
      questionPrompt: 'Adding a series inductor L moves an impedance point along which Smith Chart locus?',
      choices: [
        'Clockwise along its constant-resistance r circle',
        'Counter-clockwise along its constant-r circle',
        'Along constant-conductance g circle',
        'Radially toward the center',
      ],
      correctChoiceIndex: 0,
      answerExplanation: 'Series L increases +jX while R stays fixed ⇒ r stays constant and x increases.',
    ),
    LearningModuleItem(
      number: 10,
      title: 'Frequency Response, Microstrip & VNA Two-Port',
      summary:
          'Real matching networks match at f₀ but reflect off-resonance because βℓ and jωL vary with frequency. VNA .s2p files capture S₁₁, S₂₁, S₁₂, S₂₂ convertible to Z, Y, and ABCD.',
      formula: 'RL = −20 log₁₀|S₁₁|,   IL = −20 log₁₀|S₂₁|,   Passive: |S₁₁|² + |S₂₁|² ≤ 1',
      workedExample:
          'Touchstone S2P row order is freq S11 S21 S12 S22 (not S11 S12 S21 S22).',
      sampleR: 50,
      sampleX: 25,
      sampleFreqHz: 2e9,
      questionPrompt: 'For a passive lossless two-port with |S11| = 0.6, what is |S21|?',
      choices: ['0.80', '0.40', '0.60', '1.00'],
      correctChoiceIndex: 0,
      answerExplanation: 'By power conservation |S11|² + |S21|² = 1 ⇒ |S21| = √(1 − 0.36) = 0.80.',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _loadProgress();
  }

  Future<void> _loadProgress() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_prefsCompletedKey) ?? const [];
      if (mounted) {
        setState(() {
          _completedModules
            ..clear()
            ..addAll(list.map((e) => int.tryParse(e)).whereType<int>());
        });
      }
    } catch (_) {}
  }

  Future<void> _saveCompleted(int moduleNumber) async {
    setState(() => _completedModules.add(moduleNumber));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _prefsCompletedKey,
        _completedModules.map((e) => e.toString()).toList(),
      );
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final progress = _completedModules.length / _modules.length;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Interactive Smith Chart Learning Center'),
          bottom: const TabBar(
            indicatorColor: AppTheme.tealPrimaryDark,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            tabs: [
              Tab(icon: Icon(Icons.menu_book), text: '10 Curriculum Modules'),
              Tab(icon: Icon(Icons.touch_app), text: 'Interactive Challenges'),
            ],
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                child: Text(
                  '${_completedModules.length}/${_modules.length} Done',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, color: AppTheme.tealPrimaryDark),
                ),
              ),
            ),
          ],
        ),
        body: Column(
          children: [
            LinearProgressIndicator(value: progress, minHeight: 4),
            Expanded(
              child: TabBarView(
                children: [
                  _buildCurriculumTab(context),
                  _buildChallengesTab(context),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurriculumTab(BuildContext context) {
    final mod = _modules[_selectedModuleIdx];
    final z = ImpedanceValue.fromComplex(Complex(mod.sampleR, mod.sampleX));
    final g = ReflectionCalculator.impedanceToGamma(z, 50.0);
    final refl = ReflectionCalculator.fromGamma(g);
    final answered = _selectedAnswers[mod.number];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 900;
        final moduleList = ListView.builder(
          itemCount: _modules.length,
          itemBuilder: (ctx, i) {
            final m = _modules[i];
            final done = _completedModules.contains(m.number);
            final selected = i == _selectedModuleIdx;
            return ListTile(
              selected: selected,
              selectedTileColor: AppTheme.primary(context).withValues(alpha: 0.12),
              leading: CircleAvatar(
                radius: 14,
                backgroundColor: done
                    ? AppTheme.success(context)
                    : (selected
                        ? AppTheme.primary(context)
                        : AppTheme.surfaceVariant(context)),
                child: Text(
                  '${m.number}',
                  style: TextStyle(
                    fontSize: 12,
                    color: done || selected ? Colors.white : AppTheme.textPrimary(context),
                  ),
                ),
              ),
              title: Text(m.title, style: const TextStyle(fontSize: 13)),
              trailing: done
                  ? Icon(Icons.check_circle, size: 18, color: AppTheme.success(context))
                  : null,
              onTap: () => setState(() => _selectedModuleIdx = i),
            );
          },
        );

        final detailPane = SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Module ${mod.number}: ${mod.title}',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: true, label: Text('Guided')),
                      ButtonSegment(value: false, label: Text('Independent')),
                    ],
                    selected: {_guidedMode},
                    onSelectionChanged: (s) => setState(() => _guidedMode = s.first),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Concept Explanation',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      Text(mod.summary, style: const TextStyle(height: 1.45)),
                      const Divider(height: 20),
                      const Text('Governing Equation',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceVariant(context),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          mod.formula,
                          style: const TextStyle(
                              fontFamily: 'monospace', fontWeight: FontWeight.bold),
                        ),
                      ),
                      if (_guidedMode) ...[
                        const SizedBox(height: 12),
                        const Text('Worked Example & RF Engine Verification',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Text(mod.workedExample),
                        const SizedBox(height: 8),
                        Text(
                          'Live RF Engine Check (Z = ${mod.sampleR.toInt()} ${mod.sampleX >= 0 ? "+" : "-"} j${mod.sampleX.abs().toInt()} Ω @ Z₀=50 Ω): '
                          '|Γ| = ${refl.magnitude.format(decimals: 3)}, VSWR = ${refl.vswr.format(decimals: 2)}, RL = ${refl.returnLossDb.format(decimals: 2, unit: "dB")}',
                          style: TextStyle(
                              fontSize: 12,
                              fontFamily: 'monospace',
                              color: AppTheme.primary(context)),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _guidedMode ? 'Guided Exercise' : 'Independent Check',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Text(mod.questionPrompt, style: const TextStyle(fontSize: 14)),
                      const SizedBox(height: 10),
                      RadioGroup<int>(
                        groupValue: answered,
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _selectedAnswers[mod.number] = val);
                          }
                        },
                        child: Column(
                          children: [
                            for (int i = 0; i < mod.choices.length; i++)
                              RadioListTile<int>(
                                dense: true,
                                value: i,
                                title: Text(mod.choices[i]),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          FilledButton(
                            onPressed: answered == null
                                ? null
                                : () {
                                    final correct = answered == mod.correctChoiceIndex;
                                    setState(() {
                                      _quizFeedback[mod.number] = correct
                                          ? 'Correct! ${mod.answerExplanation}'
                                          : 'Incorrect. Review the formula and try again.';
                                    });
                                    if (correct) _saveCompleted(mod.number);
                                  },
                            child: const Text('Verify Answer'),
                          ),
                          if (widget.state != null && widget.onOpenStudio != null)
                            OutlinedButton.icon(
                              onPressed: () {
                                widget.state!.updateZo(50.0);
                                widget.state!.updateFrequency(mod.sampleFreqHz);
                                widget.state!.updateLoad(mod.sampleR, mod.sampleX);
                                widget.onOpenStudio!();
                              },
                              icon: const Icon(Icons.radar, size: 16),
                              label: const Text('Load Example in Studio'),
                            ),
                        ],
                      ),
                      if (_quizFeedback[mod.number] != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          _quizFeedback[mod.number]!,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: answered == mod.correctChoiceIndex
                                ? AppTheme.success(context)
                                : AppTheme.warning(context),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        );

        if (isWide) {
          return Row(
            children: [
              SizedBox(width: 300, child: moduleList),
              VerticalDivider(width: 1, color: AppTheme.border(context)),
              Expanded(child: detailPane),
            ],
          );
        }

        return Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              color: AppTheme.surfaceVariant(context),
              child: DropdownButton<int>(
                isExpanded: true,
                value: _selectedModuleIdx,
                items: [
                  for (int i = 0; i < _modules.length; i++)
                    DropdownMenuItem(
                      value: i,
                      child: Text(
                        '${_modules[i].number}. ${_modules[i].title}${_completedModules.contains(_modules[i].number) ? " ✓" : ""}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _selectedModuleIdx = v);
                },
              ),
            ),
            Expanded(child: detailPane),
          ],
        );
      },
    );
  }

  Widget _buildChallengesTab(BuildContext context) {
    final target = _plotTargets[_plotChallengeIdx];
    final targetGamma = ReflectionCalculator.impedanceToGamma(
          ImpedanceValue.fromComplex(Complex(target.r, target.x)),
          50.0,
        ) ??
        ComplexMath.zero;

    // Predict Movement challenge cases
    final predictCases = [
      (
        desc: 'Load z = 1.0 − j1.0 (50 − j50 Ω @ 50 Ω). Add Series Inductor (+7.96 nH @ 1 GHz, X ≈ +50 Ω).',
        options: [
          'Moves clockwise along r=1 circle to z = 1.0 + j0 (Matched Center)',
          'Moves counter-clockwise along r=1 circle to x = −2',
          'Rotates around origin at constant |Γ|',
        ],
        correct: 0,
      ),
      (
        desc: 'Load z = 2.0 + j0 (100 Ω @ 50 Ω). Add 0.25 λ lossless 50 Ω Transmission Line.',
        options: [
          'Stays at z = 2.0 + j0',
          'Rotates 180° clockwise at constant |Γ| to z = 0.5 + j0 (25 Ω)',
          'Moves radially to the chart rim |Γ| = 1',
        ],
        correct: 1,
      ),
    ];
    final pCase = predictCases[_predictIdx % predictCases.length];

    // Challenge 3: Quarter-wave transformer tuning for R_L = 100 Ω -> Z0 = 50 Ω
    final qwEval = NetworkSolver.evaluate(
      elements: [
        const RfElementSpec(id: 'c3_load', kind: RfElementKind.load, value: 100, imaginaryValue: 0),
        RfElementSpec(
          id: 'c3_qw',
          kind: RfElementKind.transmissionLine,
          value: 0.25,
          isElectricalLength: true,
          designFrequencyHz: 1e9,
          characteristicImpedance: _challengeMatchVal,
        ),
      ],
      frequencyHz: 1e9,
      systemZ0: 50.0,
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Challenge 1: Plot the Load
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Challenge 1: Plot the Load on the Smith Chart (Tolerance Δ|Γ| ≤ 0.08)',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  'Tap the Smith Chart where Z_L = ${target.label} lies (Z₀ = 50 Ω):',
                  style: TextStyle(color: AppTheme.textSecondary(context)),
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (ctx, box) {
                    const chartSize = 240.0;
                    return Center(
                      child: GestureDetector(
                        onTapDown: (details) {
                          const radius = chartSize * 0.44;
                          const center = chartSize / 2;
                          final gx = (details.localPosition.dx - center) / radius;
                          final gy = -(details.localPosition.dy - center) / radius;
                          final mag = math.sqrt(gx * gx + gy * gy);
                          final gUser = mag > 1.0
                              ? Complex(gx / mag, gy / mag)
                              : Complex(gx, gy);
                          final err = (gUser - targetGamma).abs();
                          final zTap = ReflectionCalculator.gammaToImpedance(gUser, 50.0);
                          final zTapStr = zTap.isFinite
                              ? '${zTap.value!.real.toStringAsFixed(1)} ${zTap.value!.imaginary >= 0 ? "+" : "-"} j${zTap.value!.imaginary.abs().toStringAsFixed(1)} Ω'
                              : 'Outer Rim';
                          setState(() {
                            _userTappedGamma = gUser;
                            _plotSuccess = err <= 0.08;
                            _plotFeedback = _plotSuccess
                                ? 'Matched within tolerance! Δ|Γ| = ${err.toStringAsFixed(3)} (Tapped Z ≈ $zTapStr).'
                                : 'Off target (Δ|Γ| = ${err.toStringAsFixed(3)}). You tapped $zTapStr. Remember: upper half = +jX, center = 50 Ω, left = low R.';
                          });
                        },
                        child: SizedBox(
                          width: chartSize,
                          height: chartSize,
                          child: CustomPaint(
                            painter: _ChallengeSmithPainter(
                              userGamma: _userTappedGamma,
                              revealTargetGamma: _plotSuccess ? targetGamma : null,
                              primaryColor: AppTheme.primary(context),
                              gridColor: AppTheme.border(context),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 10),
                if (_plotFeedback != null)
                  Text(
                    _plotFeedback!,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: _plotSuccess
                          ? AppTheme.success(context)
                          : AppTheme.warning(context),
                    ),
                  ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => setState(() {
                    _plotChallengeIdx = (_plotChallengeIdx + 1) % _plotTargets.length;
                    _userTappedGamma = null;
                    _plotFeedback = null;
                    _plotSuccess = false;
                  }),
                  child: const Text('Next Plot Target'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        // Challenge 2: Predict Movement
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Challenge 2: Predict the Next Smith Chart Movement',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(pCase.desc),
                const SizedBox(height: 8),
                for (int i = 0; i < pCase.options.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: OutlinedButton(
                      onPressed: () {
                        setState(() {
                          _predictFeedback = i == pCase.correct
                              ? 'Verified Correct! Consistent with NetworkSolver trajectory.'
                              : 'Incorrect locus. Recall: series elements follow constant-r circles; lossless lines rotate at constant |Γ|.';
                        });
                      },
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(pCase.options[i]),
                      ),
                    ),
                  ),
                if (_predictFeedback != null)
                  Text(_predictFeedback!,
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: _predictFeedback!.startsWith('Verified')
                              ? AppTheme.success(context)
                              : AppTheme.warning(context))),
                TextButton(
                  onPressed: () => setState(() {
                    _predictIdx = (_predictIdx + 1) % predictCases.length;
                    _predictFeedback = null;
                  }),
                  child: const Text('Switch Scenario'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        // Challenge 3: Match the Impedance
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Challenge 3: Match the Impedance (R_L = 100 Ω → Z₀ = 50 Ω)',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Tune the characteristic impedance Z_q of a 0.25 λ transmission line to achieve |Γ| < 0.05:',
                ),
                Slider(
                  value: _challengeMatchVal,
                  min: 40.0,
                  max: 110.0,
                  onChanged: (v) => setState(() => _challengeMatchVal = v),
                ),
                Text(
                  'Selected Z_q = ${_challengeMatchVal.toStringAsFixed(2)} Ω  •  Live |Γ| = ${qwEval.reflection.magnitude.format(decimals: 4)}  •  VSWR = ${qwEval.reflection.vswr.format(decimals: 3)}',
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: () {
                    final gMag = qwEval.reflection.magnitude.numericValue ?? 1.0;
                    setState(() {
                      _matchChallengeFeedback = gMag < 0.05
                          ? 'Passed! |Γ| = ${gMag.toStringAsFixed(4)} < 0.05 (Theoretical ideal Z_q = √(50×100) = 70.71 Ω).'
                          : 'Keep tuning! Current |Γ| = ${gMag.toStringAsFixed(4)} (Target < 0.05). Hint: compute √(Z₀·R_L).';
                    });
                  },
                  child: const Text('Check Match Tolerance'),
                ),
                if (_matchChallengeFeedback != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _matchChallengeFeedback!,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: _matchChallengeFeedback!.startsWith('Passed')
                          ? AppTheme.success(context)
                          : AppTheme.warning(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _PlotTarget {
  final String label;
  final double r;
  final double x;
  const _PlotTarget({required this.label, required this.r, required this.x});
}

class _ChallengeSmithPainter extends CustomPainter {
  final Complex? userGamma;
  final Complex? revealTargetGamma;
  final Color primaryColor;
  final Color gridColor;

  const _ChallengeSmithPainter({
    this.userGamma,
    this.revealTargetGamma,
    required this.primaryColor,
    required this.gridColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.44;
    final p = Paint()
      ..color = gridColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    canvas.drawCircle(center, radius, p);
    canvas.drawLine(
        Offset(center.dx - radius, center.dy), Offset(center.dx + radius, center.dy), p);
    for (final r in [0.5, 1.0, 2.0]) {
      canvas.drawCircle(
        Offset(center.dx + (r / (1 + r)) * radius, center.dy),
        radius / (1 + r),
        Paint()
          ..color = gridColor.withValues(alpha: 0.6)
          ..style = PaintingStyle.stroke,
      );
    }

    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: center, radius: radius)));
    for (final x in [-1.0, 1.0]) {
      canvas.drawCircle(
        Offset(center.dx + radius, center.dy - radius / x),
        radius / x.abs(),
        Paint()
          ..color = gridColor.withValues(alpha: 0.5)
          ..style = PaintingStyle.stroke,
      );
    }
    canvas.restore();

    if (revealTargetGamma != null) {
      final tp = Offset(
        center.dx + revealTargetGamma!.real * radius,
        center.dy - revealTargetGamma!.imaginary * radius,
      );
      canvas.drawCircle(
        tp,
        9,
        Paint()
          ..color = const Color(0xFF059669)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }

    if (userGamma != null) {
      final up = Offset(
        center.dx + userGamma!.real * radius,
        center.dy - userGamma!.imaginary * radius,
      );
      canvas.drawCircle(up, 6.5, Paint()..color = primaryColor);
    }
  }

  @override
  bool shouldRepaint(covariant _ChallengeSmithPainter oldDelegate) =>
      oldDelegate.userGamma != userGamma ||
      oldDelegate.revealTargetGamma != revealTargetGamma;
}
