import 'dart:async';
import 'dart:math' as math;
import 'package:complex/complex.dart';
import 'package:flutter/material.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';
import 'package:smith_chart/models/circuit_element.dart';
import 'package:smith_chart/state/circuit_state.dart';
import 'package:smith_chart/theme/app_colors.dart';

class MatchingStudioPage extends StatefulWidget {
  final CircuitState state;

  const MatchingStudioPage({required this.state, super.key});

  @override
  State<MatchingStudioPage> createState() => _MatchingStudioPageState();
}

class _MatchingStudioPageState extends State<MatchingStudioPage> {
  double _velocityFactor = 1.0;
  double _doubleStubSpacing = 0.125;
  double _qualityFactor = 3.0;
  bool _useCustomTarget = false;
  late TextEditingController _targetRCtrl;
  late TextEditingController _targetXCtrl;

  int _selectedSolutionIndex = 0;
  int _playbackStep = 0;
  Timer? _playTimer;
  bool _isPlaying = false;

  @override
  void initState() {
    super.initState();
    _targetRCtrl = TextEditingController(
      text: widget.state.targetZin.real.toStringAsFixed(1),
    );
    _targetXCtrl = TextEditingController(
      text: widget.state.targetZin.imaginary.toStringAsFixed(1),
    );
  }

  @override
  void dispose() {
    _playTimer?.cancel();
    _targetRCtrl.dispose();
    _targetXCtrl.dispose();
    super.dispose();
  }

  void _stopPlayback() {
    _playTimer?.cancel();
    _playTimer = null;
    if (_isPlaying) {
      setState(() => _isPlaying = false);
    }
  }

  void _togglePlayback(int maxSteps) {
    if (_isPlaying) {
      _stopPlayback();
      return;
    }
    if (maxSteps <= 0) return;
    if (_playbackStep >= maxSteps) {
      setState(() => _playbackStep = 0);
    }
    setState(() => _isPlaying = true);
    _playTimer = Timer.periodic(const Duration(milliseconds: 950), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_playbackStep < maxSteps) {
        setState(() => _playbackStep++);
      } else {
        timer.cancel();
        setState(() => _isPlaying = false);
      }
    });
  }

  List<CircuitElement> _convertSpecs(
    List<RfElementSpec> specs,
    double freqHz,
  ) {
    final out = <CircuitElement>[];
    for (int i = 0; i < specs.length; i++) {
      final s = specs[i];
      final uid = '${s.kind.name}_${DateTime.now().microsecondsSinceEpoch}_$i';
      switch (s.kind) {
        case RfElementKind.transmissionLine:
          out.add(TransmissionLine(
            id: uid,
            length: s.value,
            velocityFactor: s.velocityFactor,
            isElectricalLength: s.isElectricalLength,
            designFrequencyHz: freqHz,
            characteristicImpedance: s.characteristicImpedance,
          ));
          break;
        case RfElementKind.shortStub:
          out.add(ShortStub(
            id: uid,
            length: s.value,
            velocityFactor: s.velocityFactor,
            isElectricalLength: s.isElectricalLength,
            designFrequencyHz: freqHz,
            characteristicImpedance: s.characteristicImpedance,
          ));
          break;
        case RfElementKind.openStub:
          out.add(OpenStub(
            id: uid,
            length: s.value,
            velocityFactor: s.velocityFactor,
            isElectricalLength: s.isElectricalLength,
            designFrequencyHz: freqHz,
            characteristicImpedance: s.characteristicImpedance,
          ));
          break;
        case RfElementKind.seriesInductor:
          out.add(SeriesInductor(id: uid, inductance: s.value));
          break;
        case RfElementKind.seriesCapacitor:
          out.add(SeriesCapacitor(id: uid, capacitance: s.value));
          break;
        case RfElementKind.shuntInductor:
          out.add(ShuntInductor(id: uid, inductance: s.value));
          break;
        case RfElementKind.shuntCapacitor:
          out.add(ShuntCapacitor(id: uid, capacitance: s.value));
          break;
        default:
          break;
      }
    }
    return out;
  }

  String _formatSpec(RfElementSpec e) {
    switch (e.kind) {
      case RfElementKind.transmissionLine:
        final zPart = e.characteristicImpedance != null
            ? ' @ Z0=${e.characteristicImpedance!.toStringAsFixed(2)} Ω'
            : '';
        return 'Series TL: ${e.value.toStringAsFixed(4)} λ$zPart (VF=${e.velocityFactor.toStringAsFixed(2)})';
      case RfElementKind.shortStub:
        return 'Shunt Short Stub: ${e.value.toStringAsFixed(4)} λ';
      case RfElementKind.openStub:
        return 'Shunt Open Stub: ${e.value.toStringAsFixed(4)} λ';
      case RfElementKind.seriesInductor:
        return 'Series Inductor: ${e.value.toStringAsFixed(3)} nH';
      case RfElementKind.seriesCapacitor:
        return 'Series Capacitor: ${e.value.toStringAsFixed(3)} pF';
      case RfElementKind.shuntInductor:
        return 'Shunt Inductor: ${e.value.toStringAsFixed(3)} nH';
      case RfElementKind.shuntCapacitor:
        return 'Shunt Capacitor: ${e.value.toStringAsFixed(3)} pF';
      default:
        return '${e.kind.name}: ${e.value.toStringAsFixed(3)}';
    }
  }

  String _locusExplanation(RfElementSpec e) {
    switch (e.kind) {
      case RfElementKind.transmissionLine:
        final zStr = e.characteristicImpedance != null
            ? 'the line characteristic impedance Z0_line=${e.characteristicImpedance!.toStringAsFixed(1)} Ω'
            : 'system Z0';
        return 'Rotates clockwise around constant-|Γ| circle relative to $zStr (phase advance βl = 2π·l/λ toward generator).';
      case RfElementKind.shortStub:
        return 'Adds pure shunt susceptance jB in parallel; moves point along constant-conductance (g) circle on the Y-chart.';
      case RfElementKind.openStub:
        return 'Adds pure shunt susceptance jB from an open stub; moves point along constant-conductance (g) circle on the Y-chart.';
      case RfElementKind.seriesInductor:
        return 'Adds +jωL series reactance; real part r stays constant while normalized reactance +x increases clockwise along constant-r circle.';
      case RfElementKind.seriesCapacitor:
        return 'Adds −j/(ωC) series reactance; real part r stays constant while normalized reactance x moves counter-clockwise along constant-r circle.';
      case RfElementKind.shuntCapacitor:
        return 'Adds +jωC shunt susceptance; normalized conductance g stays constant while susceptance +b increases along constant-g circle.';
      case RfElementKind.shuntInductor:
        return 'Adds −j/(ωL) shunt susceptance; normalized conductance g stays constant while susceptance b decreases along constant-g circle.';
      default:
        return 'Transforms complex impedance/admittance toward the matching target.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final load = widget.state.elements.firstWhere(
      (e) => e is LoadElement,
      orElse: () => LoadElement(value: widget.state.zo, imaginaryValue: 0),
    ) as LoadElement;
    final evalLoad = load.evaluateLoad(widget.state.frequency);
    final zLoad =
        evalLoad.impedance.isFinite ? evalLoad.impedance.value! : Complex(load.value, load.imaginaryValue);
    final z0 = widget.state.zo;
    final fHz = widget.state.frequency;

    final targetR = double.tryParse(_targetRCtrl.text.trim()) ?? z0;
    final targetX = double.tryParse(_targetXCtrl.text.trim()) ?? 0.0;
    final Complex? customTarget = _useCustomTarget && targetR > 0
        ? Complex(targetR, targetX)
        : null;

    final results = <(String, MatchingResult)>[
      if (customTarget != null) ...[
        (
          'Custom Target L-Section',
          MatchingSolver.solveCustomTarget(
            zLoad: zLoad,
            targetZin: customTarget,
            z0: z0,
            frequencyHz: fHz,
          )
        ),
        (
          'Pi-Network (Target Zin)',
          MatchingSolver.solvePiNetwork(
            zLoad: zLoad,
            z0: z0,
            frequencyHz: fHz,
            qualityFactor: _qualityFactor,
            targetZin: customTarget,
          )
        ),
        (
          'T-Network (Target Zin)',
          MatchingSolver.solveTNetwork(
            zLoad: zLoad,
            z0: z0,
            frequencyHz: fHz,
            qualityFactor: _qualityFactor,
            targetZin: customTarget,
          )
        ),
      ] else ...[
        (
          'L-Section (Lumped L/C)',
          MatchingSolver.solveLSection(
              zLoad: zLoad, z0: z0, frequencyHz: fHz),
        ),
        (
          'Single Shunt Short Stub',
          MatchingSolver.solveSingleStub(
            zLoad: zLoad,
            z0: z0,
            frequencyHz: fHz,
            openStub: false,
            velocityFactor: _velocityFactor,
          ),
        ),
        (
          'Single Shunt Open Stub',
          MatchingSolver.solveSingleStub(
            zLoad: zLoad,
            z0: z0,
            frequencyHz: fHz,
            openStub: true,
            velocityFactor: _velocityFactor,
          ),
        ),
        (
          'Double Shunt Short Stub',
          MatchingSolver.solveDoubleStub(
            zLoad: zLoad,
            z0: z0,
            frequencyHz: fHz,
            stubSpacingLambda: _doubleStubSpacing,
            openStub: false,
            velocityFactor: _velocityFactor,
          ),
        ),
        (
          'Quarter-Wave Transformer',
          MatchingSolver.solveQuarterWave(
            zLoad: zLoad,
            z0: z0,
            frequencyHz: fHz,
            velocityFactor: _velocityFactor,
          ),
        ),
        (
          'Pi-Network (Q=${_qualityFactor.toStringAsFixed(1)})',
          MatchingSolver.solvePiNetwork(
            zLoad: zLoad,
            z0: z0,
            frequencyHz: fHz,
            qualityFactor: _qualityFactor,
          ),
        ),
        (
          'T-Network (Q=${_qualityFactor.toStringAsFixed(1)})',
          MatchingSolver.solveTNetwork(
            zLoad: zLoad,
            z0: z0,
            frequencyHz: fHz,
            qualityFactor: _qualityFactor,
          ),
        ),
      ],
    ];

    final allSolutions = <(String, MatchingSolution)>[];
    for (final (groupTitle, res) in results) {
      for (final sol in res.solutions) {
        allSolutions.add((groupTitle, sol));
      }
    }

    final safeSelectedIdx = allSolutions.isEmpty
        ? -1
        : _selectedSolutionIndex.clamp(0, allSolutions.length - 1);
    final selectedEntry =
        safeSelectedIdx >= 0 ? allSolutions[safeSelectedIdx] : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Matching Network Studio'),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 980;
          final leftControls = _buildControlsAndSolutionsList(
            context,
            zLoad: zLoad,
            z0: z0,
            fHz: fHz,
            customTarget: customTarget,
            results: results,
            allSolutions: allSolutions,
            selectedIdx: safeSelectedIdx,
          );
          final rightInspector = selectedEntry == null
              ? _buildEmptyInspector(context)
              : _buildStepPlaybackInspector(
                  context,
                  groupTitle: selectedEntry.$1,
                  sol: selectedEntry.$2,
                  zLoad: zLoad,
                  z0: z0,
                  fHz: fHz,
                  targetImpedance: customTarget ?? Complex(z0, 0.0),
                );

          if (isWide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: math.min(460, constraints.maxWidth * 0.44),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: leftControls,
                  ),
                ),
                VerticalDivider(width: 1, color: AppTheme.border(context)),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: rightInspector,
                  ),
                ),
              ],
            );
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                leftControls,
                const SizedBox(height: 16),
                rightInspector,
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildControlsAndSolutionsList(
    BuildContext context, {
    required Complex zLoad,
    required double z0,
    required double fHz,
    required Complex? customTarget,
    required List<(String, MatchingResult)> results,
    required List<(String, MatchingSolution)> allSolutions,
    required int selectedIdx,
  }) {
    final normLoad = ImpedanceValue.fromComplex(zLoad).normalize(z0);
    final normStr = normLoad.isFinite
        ? '${normLoad.value!.real.toStringAsFixed(3)} ${normLoad.value!.imaginary >= 0 ? '+' : '-'} j${normLoad.value!.imaginary.abs().toStringAsFixed(3)}'
        : 'Singular';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Given Parameters',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textPrimary(context),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Z_L = ${zLoad.real.toStringAsFixed(2)} ${zLoad.imaginary >= 0 ? '+' : '-'} j${zLoad.imaginary.abs().toStringAsFixed(2)} Ω  |  z_L = $normStr\n'
                  'Z0 = ${z0.toStringAsFixed(1)} Ω  •  f = ${(fHz / 1e6).toStringAsFixed(2)} MHz',
                  style: TextStyle(
                    fontSize: 13,
                    fontFamily: 'monospace',
                    color: AppTheme.textSecondary(context),
                  ),
                ),
                const Divider(height: 20),
                Text(
                  'Velocity Factor (VF): ${_velocityFactor.toStringAsFixed(2)}',
                  style: const TextStyle(fontSize: 12),
                ),
                Slider(
                  value: _velocityFactor,
                  min: 0.50,
                  max: 1.0,
                  divisions: 50,
                  onChanged: (v) => setState(() => _velocityFactor = v),
                ),
                Text(
                  'Double-Stub Spacing: ${_doubleStubSpacing.toStringAsFixed(3)} λ',
                  style: const TextStyle(fontSize: 12),
                ),
                Slider(
                  value: _doubleStubSpacing,
                  min: 0.08,
                  max: 0.375,
                  divisions: 59,
                  onChanged: (v) => setState(() => _doubleStubSpacing = v),
                ),
                Text(
                  'Pi / T Loaded Quality Factor Q: ${_qualityFactor.toStringAsFixed(1)}',
                  style: const TextStyle(fontSize: 12),
                ),
                Slider(
                  value: _qualityFactor,
                  min: 0.5,
                  max: 10.0,
                  divisions: 95,
                  onChanged: (v) => setState(() => _qualityFactor = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text(
                    'Custom Complex Target Zin',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Matches Z_in → R_T + jX_T directly. For conjugate match to source Z_S, enter Z_S*.',
                    style: TextStyle(fontSize: 11),
                  ),
                  value: _useCustomTarget,
                  onChanged: (v) => setState(() {
                    _useCustomTarget = v;
                    _selectedSolutionIndex = 0;
                    _playbackStep = 0;
                    _stopPlayback();
                  }),
                ),
                if (_useCustomTarget) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _targetRCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: const InputDecoration(
                            labelText: 'Target R_T (Ω)',
                            isDense: true,
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _targetXCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true, signed: true),
                          decoration: const InputDecoration(
                            labelText: 'Target X_T (Ω)',
                            isDense: true,
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final entry in results)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          entry.$1,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          entry.$2.status.name,
                          style: const TextStyle(fontSize: 10),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    entry.$2.message,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary(context),
                    ),
                  ),
                  if (entry.$2.solutions.isNotEmpty) const Divider(height: 16),
                  for (final sol in entry.$2.solutions)
                    Builder(builder: (context) {
                      final globalIdx = allSolutions.indexWhere((pair) =>
                          identical(pair.$2, sol) ||
                          (pair.$1 == entry.$1 && pair.$2.label == sol.label));
                      final isSelected = globalIdx == selectedIdx;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppTheme.primary(context).withValues(alpha: 0.12)
                              : AppTheme.surfaceVariant(context),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isSelected
                                ? AppTheme.primary(context)
                                : AppTheme.borderSubtle(context),
                            width: isSelected ? 1.5 : 1.0,
                          ),
                        ),
                        child: ListTile(
                          dense: true,
                          onTap: () {
                            _stopPlayback();
                            setState(() {
                              _selectedSolutionIndex = globalIdx;
                              _playbackStep = sol.elements.length;
                            });
                          },
                          title: Text(
                            sol.label,
                            style: const TextStyle(
                                fontWeight: FontWeight.w600, fontSize: 13),
                          ),
                          subtitle: Text(
                            'Z_in = ${sol.verifiedInputImpedance.isFinite ? "${sol.verifiedInputImpedance.value!.real.toStringAsFixed(2)}${sol.verifiedInputImpedance.value!.imaginary >= 0 ? "+" : "-"}j${sol.verifiedInputImpedance.value!.imaginary.abs().toStringAsFixed(2)} Ω" : "Singular"} • '
                            'Err = ${sol.residualGammaMag.toStringAsExponential(2)}',
                            style: const TextStyle(fontSize: 11),
                          ),
                          trailing: FilledButton(
                            onPressed: () {
                              if (customTarget != null) {
                                widget.state.updateTargetZin(
                                    customTarget.real, customTarget.imaginary);
                              } else {
                                widget.state.updateTargetZin(z0, 0.0);
                              }
                              widget.state.replaceMatchingNetwork(
                                _convertSpecs(sol.elements, fHz),
                              );
                              Navigator.of(context).pop();
                            },
                            child: const Text('Apply'),
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildEmptyInspector(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(Icons.info_outline,
                size: 40, color: AppTheme.textMuted(context)),
            const SizedBox(height: 12),
            Text(
              'No Verified Matching Candidate for Selected Parameters',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: AppTheme.textPrimary(context),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              'Adjust Q, double-stub spacing, load resistance (R_L > 0 required for stub/quarter-wave matching), or choose another topology.',
              style: TextStyle(color: AppTheme.textSecondary(context)),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStepPlaybackInspector(
    BuildContext context, {
    required String groupTitle,
    required MatchingSolution sol,
    required Complex zLoad,
    required double z0,
    required double fHz,
    required Complex targetImpedance,
  }) {
    final fullSpecs = <RfElementSpec>[
      RfElementSpec(
        id: 'load',
        kind: RfElementKind.load,
        value: zLoad.real,
        imaginaryValue: zLoad.imaginary,
      ),
      ...sol.elements,
    ];
    final eval = NetworkSolver.evaluate(
      elements: fullSpecs,
      frequencyHz: fHz,
      systemZ0: z0,
      physicalSweepMode: false,
    );

    final maxSteps = sol.elements.length;
    final clampedStep = _playbackStep.clamp(0, maxSteps);
    final gammaPoints = <Complex>[
      for (final g in eval.gammaSteps) g ?? ComplexMath.zero,
    ];
    final currentImpedance = clampedStep < eval.impedanceSteps.length
        ? eval.impedanceSteps[clampedStep]
        : eval.inputImpedance;
    final currentAdmittance = currentImpedance.toAdmittance();
    final targetGamma = ReflectionCalculator.impedanceToGamma(
      ImpedanceValue.fromComplex(targetImpedance),
      z0,
    );

    // Evaluate frequency response across 0.6*f0 .. 1.4*f0 with physical length fixed
    final physicalSpecs = <RfElementSpec>[
      fullSpecs.first,
      for (final e in sol.elements)
        RfElementSpec(
          id: e.id,
          kind: e.kind,
          value: e.value,
          imaginaryValue: e.imaginaryValue,
          velocityFactor: e.velocityFactor,
          isElectricalLength: e.isElectricalLength,
          designFrequencyHz: fHz,
          characteristicImpedance: e.characteristicImpedance,
          attenuationDbPerMeter: e.attenuationDbPerMeter,
        ),
    ];
    final sweep = FrequencySweepEngine.run(
      elements: physicalSpecs,
      systemZ0: z0,
      startFreqHz: fHz * 0.6,
      endFreqHz: fHz * 1.4,
      points: 81,
      isLogScale: false,
      physicalLengthMode: true,
      designFrequencyHz: fHz,
      thresholdVswr: 2.0,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.play_circle_outline,
                        color: AppTheme.primary(context)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Step-by-Step Trajectory & Playback: $groupTitle',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ),
                    Chip(
                      label: Text('Step $clampedStep / $maxSteps'),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () {
                        _stopPlayback();
                        setState(() => _playbackStep = 0);
                      },
                      icon: const Icon(Icons.replay, size: 16),
                      label: const Text('Reset'),
                    ),
                    OutlinedButton.icon(
                      onPressed: clampedStep > 0
                          ? () {
                              _stopPlayback();
                              setState(() => _playbackStep = clampedStep - 1);
                            }
                          : null,
                      icon: const Icon(Icons.skip_previous, size: 16),
                      label: const Text('Back'),
                    ),
                    FilledButton.icon(
                      onPressed: () => _togglePlayback(maxSteps),
                      icon: Icon(_isPlaying ? Icons.pause : Icons.play_arrow,
                          size: 16),
                      label: Text(_isPlaying ? 'Pause' : 'Play'),
                    ),
                    OutlinedButton.icon(
                      onPressed: clampedStep < maxSteps
                          ? () {
                              _stopPlayback();
                              setState(() => _playbackStep = clampedStep + 1);
                            }
                          : null,
                      icon: const Icon(Icons.skip_next, size: 16),
                      label: const Text('Next'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (ctx, box) {
                    final chartSide = box.maxWidth < 480 ? 220.0 : 250.0;
                    final chart = Center(
                      child: SizedBox(
                        width: chartSide,
                        height: chartSide,
                        child: CustomPaint(
                          painter: _MatchingTrajectoryPainter(
                            gammaPoints: gammaPoints,
                            activeStep: clampedStep,
                            targetGamma: targetGamma ?? ComplexMath.zero,
                            primaryColor: AppTheme.primary(context),
                            accentColor: AppTheme.warning(context),
                            gridColor: AppTheme.border(context),
                          ),
                        ),
                      ),
                    );
                    final stepDetails = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          clampedStep == 0
                              ? 'Starting Point (Load Z_L)'
                              : 'After Component #$clampedStep: ${_formatSpec(sol.elements[clampedStep - 1])}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          clampedStep == 0
                              ? 'Initial load impedance before adding any matching network elements.'
                              : _locusExplanation(sol.elements[clampedStep - 1]),
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.45,
                            color: AppTheme.textSecondary(context),
                          ),
                        ),
                        const Divider(height: 16),
                        _kvRow(
                          'Z_step',
                          currentImpedance.isFinite
                              ? '${currentImpedance.value!.real.toStringAsFixed(2)} ${currentImpedance.value!.imaginary >= 0 ? "+" : "-"} j${currentImpedance.value!.imaginary.abs().toStringAsFixed(2)} Ω'
                              : (currentImpedance.isOpen ? '∞ (Open)' : '0 (Short)'),
                        ),
                        _kvRow(
                          'Y_step',
                          currentAdmittance.isFinite
                              ? '${(currentAdmittance.value!.real * 1000).toStringAsFixed(2)} ${(currentAdmittance.value!.imaginary * 1000) >= 0 ? "+" : "-"} j${(currentAdmittance.value!.imaginary * 1000).abs().toStringAsFixed(2)} mS'
                              : 'Singular',
                        ),
                        _kvRow(
                          'Final Verified Z_in',
                          sol.verifiedInputImpedance.isFinite
                              ? '${sol.verifiedInputImpedance.value!.real.toStringAsFixed(2)} ${sol.verifiedInputImpedance.value!.imaginary >= 0 ? "+" : "-"} j${sol.verifiedInputImpedance.value!.imaginary.abs().toStringAsFixed(2)} Ω'
                              : 'Singular',
                        ),
                        _kvRow(
                          'Residual Error',
                          sol.residualGammaMag.toStringAsExponential(2),
                        ),
                        if (sol.notes.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              sol.notes,
                              style: TextStyle(
                                fontSize: 11,
                                color: AppTheme.textMuted(context),
                              ),
                            ),
                          ),
                      ],
                    );
                    if (box.maxWidth < 560) {
                      return Column(
                        children: [
                          chart,
                          const SizedBox(height: 12),
                          stepDetails,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        chart,
                        const SizedBox(width: 16),
                        Expanded(child: stepDetails),
                      ],
                    );
                  },
                ),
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
                  'Matched Network Frequency Response (Physical Sweep: 0.6f0 – 1.4f0)',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: AppTheme.textPrimary(context),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  sweep.passbands.isEmpty
                      ? 'VSWR ≤ 2.0 passband not crossed cleanly within 0.6f0 – 1.4f0.'
                      : 'VSWR ≤ 2.0 bandwidth: ${(sweep.totalPassbandBandwidthHz / 1e6).toStringAsFixed(2)} MHz across ${sweep.passbands.length} band(s).',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondary(context),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 150,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _MiniS11SweepPainter(
                      samples: sweep.samples,
                      designFreqHz: fHz,
                      lineColor: AppTheme.primary(context),
                      gridColor: AppTheme.border(context),
                      textColor: AppTheme.textMuted(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _kvRow(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: const TextStyle(fontSize: 12)),
          Flexible(
            child: Text(
              v,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MatchingTrajectoryPainter extends CustomPainter {
  final List<Complex> gammaPoints;
  final int activeStep;
  final Complex targetGamma;
  final Color primaryColor;
  final Color accentColor;
  final Color gridColor;

  const _MatchingTrajectoryPainter({
    required this.gammaPoints,
    required this.activeStep,
    required this.targetGamma,
    required this.primaryColor,
    required this.accentColor,
    required this.gridColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.44;
    final grid = Paint()
      ..color = gridColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    canvas.drawCircle(center, radius, grid);
    canvas.drawLine(
      Offset(center.dx - radius, center.dy),
      Offset(center.dx + radius, center.dy),
      grid,
    );
    // r = 1 circle & g = 1 circle
    canvas.drawCircle(
      Offset(center.dx + radius * 0.5, center.dy),
      radius * 0.5,
      Paint()
        ..color = gridColor.withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke,
    );
    canvas.drawCircle(
      Offset(center.dx - radius * 0.5, center.dy),
      radius * 0.5,
      Paint()
        ..color = gridColor.withValues(alpha: 0.4)
        ..style = PaintingStyle.stroke,
    );

    Offset toOffset(Complex g) => Offset(
          center.dx + g.real.clamp(-1.05, 1.05) * radius,
          center.dy - g.imaginary.clamp(-1.05, 1.05) * radius,
        );

    // Target marker
    final targetPt = toOffset(targetGamma);
    canvas.drawCircle(
      targetPt,
      6,
      Paint()
        ..color = const Color(0xFF059669)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    // Trajectory up to activeStep
    final maxIdx = activeStep.clamp(0, gammaPoints.length - 1);
    for (int i = 0; i < gammaPoints.length - 1; i++) {
      final p1 = toOffset(gammaPoints[i]);
      final p2 = toOffset(gammaPoints[i + 1]);
      final activeSeg = i < maxIdx;
      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = activeSeg ? accentColor : gridColor.withValues(alpha: 0.45)
          ..strokeWidth = activeSeg ? 2.5 : 1.2,
      );
    }

    // Points
    for (int i = 0; i < gammaPoints.length; i++) {
      final pt = toOffset(gammaPoints[i]);
      final isCurrent = i == maxIdx;
      final isLoad = i == 0;
      canvas.drawCircle(
        pt,
        isCurrent ? 6.5 : 4.0,
        Paint()
          ..color = isCurrent
              ? accentColor
              : (isLoad ? primaryColor : primaryColor.withValues(alpha: 0.65)),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MatchingTrajectoryPainter oldDelegate) {
    return oldDelegate.activeStep != activeStep ||
        oldDelegate.gammaPoints.length != gammaPoints.length ||
        oldDelegate.targetGamma != targetGamma;
  }
}

class _MiniS11SweepPainter extends CustomPainter {
  final List<SweepSample> samples;
  final double designFreqHz;
  final Color lineColor;
  final Color gridColor;
  final Color textColor;

  const _MiniS11SweepPainter({
    required this.samples,
    required this.designFreqHz,
    required this.lineColor,
    required this.gridColor,
    required this.textColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (samples.length < 2) return;
    const padL = 36.0;
    const padB = 20.0;
    const padT = 8.0;
    const padR = 10.0;
    final w = math.max(10.0, size.width - padL - padR);
    final h = math.max(10.0, size.height - padT - padB);

    final fMin = samples.first.frequencyHz;
    final fMax = samples.last.frequencyHz;
    final fSpan = math.max(1.0, fMax - fMin);

    final axisPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;

    // dB range [-40, 0]
    for (final db in [0.0, -10.0, -20.0, -30.0, -40.0]) {
      final y = padT + ((0.0 - db) / 40.0) * h;
      canvas.drawLine(Offset(padL, y), Offset(padL + w, y), axisPaint);
      final tp = TextPainter(
        text: TextSpan(
            text: '${db.toInt()}',
            style: TextStyle(fontSize: 9, color: textColor)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(2, y - 6));
    }

    // Design frequency vertical line
    final xDesign = padL + ((designFreqHz - fMin) / fSpan).clamp(0.0, 1.0) * w;
    canvas.drawLine(
      Offset(xDesign, padT),
      Offset(xDesign, padT + h),
      Paint()
        ..color = const Color(0xFF059669).withValues(alpha: 0.6)
        ..strokeWidth = 1.4,
    );

    final path = Path();
    bool started = false;
    for (final s in samples) {
      final x = padL + ((s.frequencyHz - fMin) / fSpan) * w;
      final double db = s.s11Db.isFinite
          ? s.s11Db.value!.clamp(-40.0, 0.0)
          : (s.s11Db.isInfinite ? -40.0 : 0.0);
      final y = padT + ((0.0 - db) / 40.0) * h;
      if (!started) {
        path.moveTo(x, y);
        started = true;
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant _MiniS11SweepPainter oldDelegate) => true;
}
