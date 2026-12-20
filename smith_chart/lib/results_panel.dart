import 'package:complex/complex.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';
import 'package:smith_chart/models/circuit_element.dart';
import 'package:smith_chart/state/circuit_state.dart';
import 'package:smith_chart/theme/app_colors.dart';
import 'package:smith_chart/theory_generator.dart';
import 'package:smith_chart/ui/glass_panel.dart';
import 'package:smith_chart/ui/tuning_knob.dart';
import 'package:smith_chart/ui/wave_visualizer.dart';

class ResultsPanel extends StatelessWidget {
  final CircuitState state;

  const ResultsPanel({required this.state, super.key});

  @override
  Widget build(BuildContext context) {
    final eval = state.evaluation;
    final ref = eval.reflection;
    final pwr = eval.power;
    final verification = state.verificationReport;

    CircuitElement? bufferElement;
    if (state.elements.length > 1) {
      bufferElement = state.elements.last;
    }

    final vswrVal = ref.vswr.numericValue;
    final Color vswrColor = ref.vswr.isFinite && vswrVal != null
        ? (vswrVal < 1.5
            ? Colors.green[700]!
            : (vswrVal < 3.0 ? Colors.orange[800]! : Colors.red[700]!))
        : Colors.red[700]!;

    final sweepRes = state.isSweepEnabled ? state.sweepResult : null;

    return GlassPanel(
      opacity: 0.85,
      child: ListView(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.analytics, color: AppTheme.primary(context)),
                  const SizedBox(width: 8),
                  Text(
                    'ANALYSIS',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  const Text('Z', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  Switch(
                    value: state.isAdmittanceView,
                    activeThumbColor: AppTheme.warning(context),
                    onChanged: (_) => state.toggleAdmittanceView(),
                  ),
                  const Text('Y', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              const Text('WTG', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.blue)),
              Switch(
                value: !state.isTowardsGenerator,
                activeThumbColor: Colors.orange,
                onChanged: (_) => state.toggleDirection(),
              ),
              const Text('WTL', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.orange)),
            ],
          ),
          if (state.lastWarning != null) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.15),
                border: Border.all(color: Colors.amber.shade700),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.warning_amber, size: 16, color: Colors.amber.shade800),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      state.lastWarning!,
                      style: TextStyle(fontSize: 11, color: Colors.amber.shade900),
                    ),
                  ),
                ],
              ),
            ),
          ],
          Divider(color: AppTheme.borderSubtle(context)),

          if (bufferElement != null) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(color: AppTheme.primary(context).withValues(alpha: 0.35)),
                borderRadius: BorderRadius.circular(12),
                color: AppTheme.primary(context).withValues(alpha: 0.06),
              ),
              child: Column(
                children: [
                  Text(
                    'LIVE TUNE: ${bufferElement.displayName.toUpperCase()}',
                    style: TextStyle(fontSize: 10, color: AppTheme.primary(context), letterSpacing: 1.2),
                  ),
                  const SizedBox(height: 10),
                  TuningKnob(
                    value: bufferElement.value,
                    min: 0.0,
                    max: bufferElement.value * 3.0 > 10.0 ? bufferElement.value * 3.0 : 10.0,
                    label: bufferElement.unit,
                    onDragStart: () => state.pushUndoSnapshot(),
                    onChanged: (val) {
                      bufferElement!.value = val;
                      state.notifyValueChanged();
                    },
                  ),
                ],
              ),
            ),
          ],

          _buildResultTile(
            'Target Input Impedance (Target Zin)',
            ComplexMath.formatRect(state.targetZin, decimals: 2, unit: 'Ω'),
            context: context,
            textColor: Colors.orange[800],
          ),
          _buildResultTile(
            'Current Impedance (Zin)',
            eval.inputImpedance.format(decimals: 2, unit: 'Ω'),
            context: context,
          ),
          _buildResultTile(
            'Normalized Impedance (z = Z/Z0)',
            eval.normalizedInputImpedance.format(decimals: 3, unit: ''),
            context: context,
          ),
          if (state.isAdmittanceView) ...[
            _buildResultTile(
              'Physical Admittance (Y = 1/Z)',
              eval.inputAdmittance.isFinite
                  ? ComplexMath.formatRect(
                      eval.inputAdmittance.value! * const Complex(1000, 0),
                      decimals: 2,
                      unit: 'mS',
                    )
                  : eval.inputAdmittance.format(unit: 'S'),
              textColor: Colors.purple,
              context: context,
            ),
            _buildResultTile(
              'Normalized Admittance (y = Z0/Z)',
              eval.normalizedInputAdmittance.format(decimals: 3, unit: ''),
              textColor: Colors.purple[700],
              context: context,
            ),
          ],

          Row(
            children: [
              Expanded(
                child: _buildResultTile(
                  'VSWR (S)',
                  ref.vswr.format(decimals: 3),
                  textColor: vswrColor,
                  context: context,
                ),
              ),
              Expanded(
                child: _buildResultTile(
                  'Return Loss (RL)',
                  ref.returnLossDb.format(decimals: 2, unit: 'dB'),
                  context: context,
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: _buildResultTile(
                  'S11 Magnitude (dB)',
                  ref.s11Db.format(decimals: 2, unit: 'dB', infinityLabel: '-∞ dB'),
                  context: context,
                ),
              ),
              Expanded(
                child: _buildResultTile(
                  'Reflection Coeff (Γ)',
                  ComplexMath.formatPolar(ref.gamma, magDecimals: 3, angleDecimals: 1),
                  context: context,
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: _buildResultTile(
                  'Distance to Vmax (d_max)',
                  ref.distanceToVmaxLambda.format(decimals: 3, unit: 'λ'),
                  context: context,
                ),
              ),
              Expanded(
                child: _buildResultTile(
                  'Distance to Vmin (d_min)',
                  ref.distanceToVminLambda.format(decimals: 3, unit: 'λ'),
                  context: context,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
              foregroundColor: Theme.of(context).colorScheme.primary,
              side: BorderSide(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3)),
              minimumSize: const Size(double.infinity, 44),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => _showDetailedAnalysis(context),
            icon: const Icon(Icons.auto_stories, size: 18),
            label: const Text('VIEW DETAILED ANALYSIS', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
          ),
          const SizedBox(height: 10),
          if (state.elements.any((e) =>
              e.type == ElementType.transmissionLine ||
              e.type == ElementType.shortStub ||
              e.type == ElementType.openStub))
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green.withValues(alpha: 0.1),
                foregroundColor: Colors.green,
                side: BorderSide(color: Colors.green.withValues(alpha: 0.3)),
                minimumSize: const Size(double.infinity, 44),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () => _showWaveSimulation(context),
              icon: const Icon(Icons.waves, size: 18),
              label: const Text('SIMULATE STANDING WAVE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
            ),

          const SizedBox(height: 20),
          Text(
            'POWER & MISMATCH METRICS',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.primary,
              letterSpacing: 1.4,
            ),
          ),
          Divider(color: AppTheme.borderSubtle(context)),
          Row(
            children: [
              Expanded(
                child: _buildResultTile(
                  'Accepted Power (1−|Γ|²)',
                  pwr.acceptedPowerPercent.format(decimals: 2, unit: '%'),
                  context: context,
                  textColor: (pwr.acceptedPowerPercent.numericValue ?? 0) > 90
                      ? Colors.green
                      : ((pwr.acceptedPowerPercent.numericValue ?? 0) > 70 ? Colors.orange : Colors.red),
                ),
              ),
              Expanded(
                child: _buildResultTile(
                  'Reflected Power (|Γ|²)',
                  pwr.reflectedPowerPercent.format(decimals: 2, unit: '%'),
                  context: context,
                ),
              ),
            ],
          ),
          _buildResultTile(
            'Mismatch Loss (ML)',
            pwr.mismatchLossDb.format(decimals: 3, unit: 'dB'),
            context: context,
          ),
          Text(
            'Note: Accepted power measures power entering the load terminals relative to incident power. '
            'It does not include antenna radiation efficiency or external line/feed losses.',
            style: TextStyle(fontSize: 10, color: Theme.of(context).hintColor, fontStyle: FontStyle.italic),
          ),

          const SizedBox(height: 20),
          Text(
            'SYSTEM CONFIG',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.textSecondary(context), letterSpacing: 1.4),
          ),
          Divider(color: AppTheme.borderSubtle(context)),
          FrequencyInput(state: state),
          _buildSettingInput(
            context,
            'System Z0 (Ω, real positive)',
            state.zo.toString(),
            (val) => state.updateZo(val),
          ),

          const SizedBox(height: 20),
          Text(
            'FREQUENCY SWEEP',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.textSecondary(context), letterSpacing: 1.4),
          ),
          Divider(color: AppTheme.borderSubtle(context)),
          SwitchListTile(
            title: const Text('Enable Sweep'),
            value: state.isSweepEnabled,
            onChanged: (_) => state.toggleSweep(),
            contentPadding: EdgeInsets.zero,
            activeThumbColor: Theme.of(context).colorScheme.primary,
          ),
          if (state.isSweepEnabled) ...[
            SwitchListTile(
              title: const Text('Physical-Length Mode', style: TextStyle(fontSize: 12)),
              subtitle: Text(
                state.physicalSweepMode
                    ? 'Preserves physical length l (βl scales with f)'
                    : 'Educational constant electrical length',
                style: const TextStyle(fontSize: 10),
              ),
              value: state.physicalSweepMode,
              onChanged: (v) => state.setPhysicalSweepMode(v),
              contentPadding: EdgeInsets.zero,
            ),
            Text('Start: ${UnitConverter.formatFrequency(state.sweepStartFreq)}'),
            Slider(
              value: state.sweepStartFreq.clamp(0.1e9, 5.0e9),
              min: 0.1e9,
              max: 5.0e9,
              onChanged: (val) {
                if (val < state.sweepEndFreq) {
                  state.updateSweepRange(val, state.sweepEndFreq);
                }
              },
            ),
            Text('End: ${UnitConverter.formatFrequency(state.sweepEndFreq)}'),
            Slider(
              value: state.sweepEndFreq.clamp(0.1e9, 10.0e9),
              min: 0.1e9,
              max: 10.0e9,
              onChanged: (val) {
                if (val > state.sweepStartFreq) {
                  state.updateSweepRange(state.sweepStartFreq, val);
                }
              },
            ),
            if (sweepRes != null && sweepRes.passbands.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'VSWR ≤ ${state.sweepVswrThreshold.toStringAsFixed(1)} Passband(s):',
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
              ),
              ...sweepRes.passbands.map((b) {
                final clipNote = (b.clippedAtStart || b.clippedAtEnd) ? ' (sweep-limited)' : '';
                return Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    '• ${UnitConverter.formatFrequency(b.startFreqHz)} – ${UnitConverter.formatFrequency(b.endFreqHz)} '
                    '(BW = ${UnitConverter.formatFrequency(b.bandwidthHz)})$clipNote',
                    style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
                  ),
                );
              }),
            ],
          ],

          const SizedBox(height: 20),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            leading: const Icon(Icons.verified_user_outlined, size: 18),
            title: const Text('TRUST & VERIFICATION', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            subtitle: Text(verification.status.label, style: const TextStyle(fontSize: 11)),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Engine Version: ${verification.engineVersion}', style: const TextStyle(fontSize: 11)),
                    Text('Formula Source: ${verification.formulaSource}', style: const TextStyle(fontSize: 11)),
                    if (verification.roundTripImpedanceErrorOhm != null)
                      Text(
                        'Round-trip Z→Γ→Z Error: ${verification.roundTripImpedanceErrorOhm!.toStringAsExponential(2)} Ω',
                        style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
                      ),
                    const SizedBox(height: 6),
                    const Text('Assumptions:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    ...verification.assumptions.map((a) => Text('• $a', style: const TextStyle(fontSize: 10))),
                    const SizedBox(height: 6),
                    const Text('Limitations:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    ...verification.limitations.map((l) => Text('• $l', style: const TextStyle(fontSize: 10))),
                    if (verification.warnings.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      const Text('Warnings:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.orange)),
                      ...verification.warnings.map((w) => Text('• $w', style: const TextStyle(fontSize: 10, color: Colors.orange))),
                    ],
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildResultTile(
    String label,
    String value, {
    Color? textColor,
    required BuildContext context,
  }) {
    final effectiveColor = textColor ?? Theme.of(context).textTheme.bodyLarge?.color ?? Colors.black87;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(color: Colors.grey[600], fontSize: 10, letterSpacing: 0.8),
          ),
          SelectableText(
            value,
            style: TextStyle(
              fontSize: 15,
              fontFamily: 'monospace',
              color: effectiveColor,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingInput(
    BuildContext context,
    String label,
    String currentValue,
    void Function(double) onSubmitted,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: TextFormField(
        key: ValueKey('$label-$currentValue'),
        initialValue: currentValue,
        style: TextStyle(color: Theme.of(context).textTheme.bodyLarge?.color, fontFamily: 'monospace'),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(color: AppTheme.textMuted(context), fontSize: 12),
          enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: AppTheme.border(context))),
          focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: AppTheme.primary(context))),
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        ),
        onFieldSubmitted: (val) {
          final d = double.tryParse(val);
          if (d != null && d > 0) onSubmitted(d);
        },
      ),
    );
  }

  void _showDetailedAnalysis(BuildContext context) {
    final analysis = TheoryGenerator.generateAnalysis(state);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.psychology, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 12),
            const Text('THEORETICAL ANALYSIS', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(child: MarkdownBody(data: analysis)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('CLOSE')),
        ],
      ),
    );
  }

  void _showWaveSimulation(BuildContext context) {
    double totalLengthM = 0;
    double vf = 1.0;
    for (final e in state.elements) {
      if (e is TransmissionLine) {
        vf = e.velocityFactor;
        final lambda = TransmissionLineMath.guidedWavelengthMeters(state.frequency, velocityFactor: e.velocityFactor) ??
            (RfConstants.speedOfLight / state.frequency);
        totalLengthM += e.isElectricalLength ? e.value * lambda : e.value;
      } else if (e is ShortStub) {
        final lambda = TransmissionLineMath.guidedWavelengthMeters(state.frequency, velocityFactor: e.velocityFactor) ??
            (RfConstants.speedOfLight / state.frequency);
        totalLengthM += e.isElectricalLength ? e.value * lambda : e.value;
      } else if (e is OpenStub) {
        final lambda = TransmissionLineMath.guidedWavelengthMeters(state.frequency, velocityFactor: e.velocityFactor) ??
            (RfConstants.speedOfLight / state.frequency);
        totalLengthM += e.isElectricalLength ? e.value * lambda : e.value;
      }
    }
    if (totalLengthM <= 0) {
      totalLengthM = TransmissionLineMath.guidedWavelengthMeters(state.frequency, velocityFactor: vf) ?? 0.3;
    }

    final ref = state.reflectionMetrics;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('STANDING WAVE SIMULATION', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
        content: SizedBox(
          height: 360,
          width: 540,
          child: WaveVisualizer(
            frequency: state.frequency,
            loadRho: ref.magnitude.numericValue ?? 0.0,
            loadTheta: ref.phaseRad.numericValue ?? 0.0,
            lengthMeters: totalLengthM,
            velocityFactor: vf,
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('CLOSE')),
        ],
      ),
    );
  }
}

class FrequencyInput extends StatefulWidget {
  final CircuitState state;
  const FrequencyInput({required this.state, super.key});

  @override
  State<FrequencyInput> createState() => _FrequencyInputState();
}

class _FrequencyInputState extends State<FrequencyInput> {
  late TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _formatFreq(widget.state.frequency));
  }

  String _formatFreq(double hz) => (hz / 1e9).toStringAsFixed(3);

  @override
  void didUpdateWidget(FrequencyInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    final currentText = _formatFreq(widget.state.frequency);
    if (_controller.text != currentText && !FocusScope.of(context).hasFocus) {
      _controller.text = currentText;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final val = double.tryParse(_controller.text);
    if (val != null && val > 0) {
      widget.state.updateFrequency(val * 1e9);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            style: TextStyle(color: Theme.of(context).textTheme.bodyLarge?.color, fontFamily: 'monospace'),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Frequency (GHz)',
              labelStyle: TextStyle(color: AppTheme.textMuted(context), fontSize: 12),
              enabledBorder: OutlineInputBorder(
                borderSide: BorderSide(color: AppTheme.border(context)),
                borderRadius: BorderRadius.circular(8),
              ),
              focusedBorder: OutlineInputBorder(
                borderSide: BorderSide(color: Theme.of(context).colorScheme.primary),
                borderRadius: BorderRadius.circular(8),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              suffixIcon: IconButton(
                icon: const Icon(Icons.check_circle, color: Colors.green),
                onPressed: _submit,
              ),
            ),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              _buildPresetChip('433 MHz', 0.433),
              _buildPresetChip('915 MHz', 0.915),
              _buildPresetChip('2.4 GHz', 2.44),
              _buildPresetChip('5.8 GHz', 5.8),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPresetChip(String label, double freqGHz) {
    return ActionChip(
      label: Text(label, style: const TextStyle(fontSize: 10)),
      onPressed: () {
        widget.state.updateFrequency(freqGHz * 1e9);
        _controller.text = freqGHz.toStringAsFixed(3);
      },
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
    );
  }
}
