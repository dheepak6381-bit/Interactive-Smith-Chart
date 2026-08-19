import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'package:smith_chart/state/circuit_state.dart';
import 'package:smith_chart/models/circuit_element.dart';
import 'package:smith_chart/ui/glass_panel.dart';
import 'package:smith_chart/ui/tuning_knob.dart';
import 'package:smith_chart/theory_generator.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import 'package:smith_chart/ui/wave_visualizer.dart';

class ResultsPanel extends StatelessWidget {
  final CircuitState state;

  const ResultsPanel({required this.state, super.key});

  @override
  Widget build(BuildContext context) {
    final zIn = state.inputImpedance;
    final yIn = state.admittance;
    final gamma = state.reflectionCoefficient;
    final vswr = state.vswr;
    final returnLoss = state.returnLoss;

    // Find last tunable element
    CircuitElement? bufferElement;
    if (state.elements.length > 1) {
      bufferElement = state.elements.last;
    }

    return GlassPanel(
      opacity: 0.8, // More opaque usage for Light Theme
      child: ListView(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.analytics, color: Color(0xFF0055FF)),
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
              // View Toggle
              Row(
                children: [
                  const Text(
                    "Z",
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                  Switch(
                    value: state.isAdmittanceView,
                    activeThumbColor: const Color(0xFFD50055),
                    onChanged: (val) => state.toggleAdmittanceView(),
                  ),
                  const Text(
                    "Y",
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Direction Toggle (WTG/WTL)
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              const Text(
                "WTG",
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.blue),
              ),
              Switch(
                value: !state.isTowardsGenerator,
                activeThumbColor: Colors.orange,
                onChanged: (_) => state.toggleDirection(),
              ),
              const Text(
                "WTL",
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.orange),
              ),
            ],
          ),
          const Divider(color: Colors.black12),

          // 1. LIVE TUNING
          if (bufferElement != null) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 20),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(
                  color: const Color(0xFFD50055).withValues(alpha: 0.3),
                ),
                borderRadius: BorderRadius.circular(12),
                color: const Color(0xFFD50055).withValues(alpha: 0.05),
              ),
              child: Column(
                children: [
                  Text(
                    "LIVE TUNE: ${bufferElement.displayName.toUpperCase()}",
                    style: const TextStyle(
                      fontSize: 10,
                      color: Color(0xFFD50055),
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TuningKnob(
                    value: bufferElement.value,
                    min: 0.0,
                    max: bufferElement.value * 3.0 > 10.0
                        ? bufferElement.value * 3.0
                        : 10.0,
                    label: bufferElement.unit,
                    onDragStart: () {
                      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
                      state.pushUndoSnapshot();
                    },
                    onChanged: (val) {
                      bufferElement!.value = val;
                      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
                      state.notifyListeners();
                    },
                  ),
                ],
              ),
            ),
          ],


          // 3. VSWR & RL
          _buildResultTile(
            'Target Input Impedance (Target Zin)',
            '${state.targetZin.real.toStringAsFixed(2)} ${state.targetZin.imaginary >= 0 ? "+" : "-"} j${state.targetZin.imaginary.abs().toStringAsFixed(2)} Ω',
            context: context,
            textColor: Colors.orange[800],
          ),
          
          _buildResultTile(
            'Current Impedance (Zin)',
            '${zIn.real.toStringAsFixed(2)} ${zIn.imaginary >= 0 ? "+" : "-"} j${zIn.imaginary.abs().toStringAsFixed(2)} Ω',
            context: context,
          ),
          if (state.isAdmittanceView)
            _buildResultTile(
              'Admittance (Yin)',
              '${(yIn.real * 1000).toStringAsFixed(1)} ${yIn.imaginary >= 0 ? "+" : "-"} j${(yIn.imaginary.abs() * 1000).toStringAsFixed(1)} mS',
              textColor: Colors.purple,
              context: context,
            ),

          Row(
            children: [
              Expanded(
                child: _buildResultTile(
                  'VSWR (S)',
                  vswr >= 999 ? "∞" : vswr.toStringAsFixed(2),
                  textColor: vswr < 1.5
                      ? Colors.green[700]
                      : (vswr < 3.0 ? Colors.orange[800] : Colors.red[700]),
                  context: context,
                ),
              ),
              Expanded(
                child: _buildResultTile(
                  'Return Loss (RL)',
                  '${returnLoss.toStringAsFixed(2)} dB',
                  context: context,
                ),
              ),
            ],
          ),

          _buildResultTile(
            'Reflection Coeff (Γ or ρ)',
            '${gamma.abs().toStringAsFixed(3)} ∠ ${(gamma.argument() * 180 / math.pi).toStringAsFixed(1)}°',
            context: context,
          ),
          Row(
            children: [
              Expanded(
                child: _buildResultTile(
                  'Distance to Vmax (d_max)',
                  '${state.distanceToVoltageMax.toStringAsFixed(3)} λ',
                  context: context,
                ),
              ),
              Expanded(
                child: _buildResultTile(
                  'Distance to Vmin (d_min)',
                  '${state.distanceToVoltageMin.toStringAsFixed(3)} λ',
                  context: context,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(
                context,
              ).colorScheme.primary.withValues(alpha: 0.1),
              foregroundColor: Theme.of(context).colorScheme.primary,
              side: BorderSide(
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
              ),
              minimumSize: const Size(double.infinity, 45),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () => _showDetailedAnalysis(context),
            icon: const Icon(Icons.auto_stories, size: 18),
            label: const Text(
              "VIEW DETAILED ANALYSIS",
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
            ),
          ),
          const SizedBox(height: 12),
          // Wave Simulation Button
          if (state.elements.any(
            (e) =>
                e.type == ElementType.transmissionLine ||
                e.type == ElementType.shortStub ||
                e.type == ElementType.openStub,
          ))
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green.withValues(alpha: 0.1),
                foregroundColor: Colors.green,
                side: BorderSide(color: Colors.green.withValues(alpha: 0.3)),
                minimumSize: const Size(double.infinity, 45),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: () => _showWaveSimulation(context),
              icon: const Icon(Icons.waves, size: 18),
              label: const Text(
                "SIMULATE STANDING WAVE",
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
              ),
            ),
          const SizedBox(height: 24),
          Text(
            'POWER & EFFICIENCY',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.primary,
              letterSpacing: 1.5,
            ),
          ),
          const Divider(color: Colors.black12),
          Row(
            children: [
              Expanded(
                child: _buildResultTile(
                  'Efficiency (η)',
                  '${state.transmissionEfficiency.toStringAsFixed(1)} %',
                  context: context,
                  textColor: state.transmissionEfficiency > 90
                      ? Colors.green
                      : (state.transmissionEfficiency > 70
                            ? Colors.orange
                            : Colors.red),
                ),
              ),
              Expanded(
                child: _buildResultTile(
                  'Mismatch Loss (ML)',
                  '${state.mismatchLoss.toStringAsFixed(2)} dB',
                  context: context,
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              "Maximizing efficiency reduces reflected power back to the source.",
              style: TextStyle(
                fontSize: 10,
                color: Theme.of(context).hintColor,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),

          const SizedBox(height: 24),
          Text(
            'SYSTEM CONFIG',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: Colors.grey[700],
              letterSpacing: 1.5,
            ),
          ),
          const Divider(color: Colors.black12),
          FrequencyInput(state: state),
          _buildSettingInput(
            context,
            'System Zo (Ω)',
            state.zo.toString(),
            (val) => state.updateZo(val),
          ),
          const SizedBox(height: 24),
          Text(
            'FREQUENCY SWEEP',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: Colors.grey[700],
              letterSpacing: 1.5,
            ),
          ),
          const Divider(color: Colors.black12),
          SwitchListTile(
            title: const Text('Enable Sweep'),
            value: state.isSweepEnabled,
            onChanged: (val) => state.toggleSweep(),
            contentPadding: EdgeInsets.zero,
            activeThumbColor: Theme.of(context).colorScheme.primary,
          ),
          if (state.isSweepEnabled) ...[
            Text('Start: ${(state.sweepStartFreq / 1e9).toStringAsFixed(2)} GHz'),
            Slider(
              value: state.sweepStartFreq,
              min: 0.1 * 1e9,
              max: 5.0 * 1e9,
              onChanged: (val) {
                if (val < state.sweepEndFreq) {
                  state.updateSweepRange(val, state.sweepEndFreq);
                }
              },
            ),
            Text('End: ${(state.sweepEndFreq / 1e9).toStringAsFixed(2)} GHz'),
            Slider(
              value: state.sweepEndFreq,
              min: 0.1 * 1e9,
              max: 10.0 * 1e9,
              onChanged: (val) {
                if (val > state.sweepStartFreq) {
                  state.updateSweepRange(state.sweepStartFreq, val);
                }
              },
            ),
            if (state.bandwidthVswr2 > 0)
              _buildResultTile(
                'VSWR < 2 Bandwidth',
                '${(state.bandwidthVswr2 / 1e6).toStringAsFixed(2)} MHz',
                context: context,
              ),
          ],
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
    final effectiveColor =
        textColor ??
        Theme.of(context).textTheme.bodyLarge?.color ??
        Colors.black87;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Colors.grey[600],
              fontSize: 10,
              letterSpacing: 1.1,
            ),
          ),
          SelectableText(
            value,
            style: TextStyle(
              fontSize: 18,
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
    Function(double) onSubmitted,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: TextFormField(
        initialValue: currentValue,
        style: TextStyle(
          color: Theme.of(context).textTheme.bodyLarge?.color,
          fontFamily: 'monospace',
        ),
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: Colors.grey),
          enabledBorder: OutlineInputBorder(
            borderSide: BorderSide(color: Colors.grey[300]!),
          ),
          focusedBorder: const OutlineInputBorder(
            borderSide: BorderSide(color: Color(0xFF0055FF)),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 8,
          ),
        ),
        onFieldSubmitted: (val) {
          final d = double.tryParse(val);
          if (d != null) onSubmitted(d);
        },
      ),
    );
  }

  void _showDetailedAnalysis(BuildContext context) {
    final analysis = TheoryGenerator.generateAnalysis(state);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).dialogTheme.backgroundColor,
        surfaceTintColor: Colors.transparent,
        title: Row(
          children: [
            Icon(
              Icons.psychology,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 12),
            const Text(
              "THEORETICAL ANALYSIS",
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: SizedBox(
          width: 500,
          child: SingleChildScrollView(
            child: MarkdownBody(
              data: analysis,
              styleSheet: MarkdownStyleSheet(
                h1: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.primary,
                ),
                h2: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.secondary,
                ),
                h3: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                p: const TextStyle(height: 1.5),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("CLOSE"),
          ),
        ],
      ),
    );
  }

  void _showWaveSimulation(BuildContext context) {
    double totalLength = 0;
    for (var e in state.elements) {
      if (e is TransmissionLine || e is ShortStub || e is OpenStub) {
        totalLength += e.value;
      }
    }
    if (totalLength == 0) totalLength = 0.1;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        title: const Text(
          "PRO-LEVEL STANDING WAVE SIMULATION",
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
        ),
        content: SizedBox(
          height: 300,
          width: 500,
          child: Column(
            children: [
              Expanded(
                child: WaveVisualizer(
                  frequency: state.frequency,
                  loadRho: state.reflectionCoefficient.abs(),
                  loadTheta: state.reflectionCoefficient.argument(),
                  lengthMeters: totalLength,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                "Visualizing real-time EM field propagation and reflections.",
                style: TextStyle(fontSize: 10, fontStyle: FontStyle.italic),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("CLOSE"),
          ),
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
    _controller = TextEditingController(
      text: _formatFreq(widget.state.frequency),
    );
  }

  String _formatFreq(double hz) {
    return (hz / 1e9).toStringAsFixed(3);
  }

  @override
  void didUpdateWidget(FrequencyInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    final currentText = _formatFreq(widget.state.frequency);
    // Only update if the value actually changed from external source
    // and we aren't currently editing it.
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
            style: TextStyle(
              color: Theme.of(context).textTheme.bodyLarge?.color,
              fontFamily: 'monospace',
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Frequency (GHz)',
              labelStyle: const TextStyle(color: Colors.grey, fontSize: 12),
              enabledBorder: OutlineInputBorder(
                borderSide: BorderSide(color: Colors.grey[300]!),
                borderRadius: BorderRadius.circular(8),
              ),
              focusedBorder: OutlineInputBorder(
                borderSide: BorderSide(color: Theme.of(context).colorScheme.primary),
                borderRadius: BorderRadius.circular(8),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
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
              _buildPresetChip("433 MHz", 0.433),
              _buildPresetChip("915 MHz", 0.915),
              _buildPresetChip("2.4 GHz", 2.44),
              _buildPresetChip("5.8 GHz", 5.8),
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
