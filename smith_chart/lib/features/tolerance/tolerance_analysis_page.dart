import 'package:flutter/material.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';
import 'package:smith_chart/state/circuit_state.dart';

class ToleranceAnalysisPage extends StatefulWidget {
  final CircuitState state;

  const ToleranceAnalysisPage({required this.state, super.key});

  @override
  State<ToleranceAnalysisPage> createState() => _ToleranceAnalysisPageState();
}

class _ToleranceAnalysisPageState extends State<ToleranceAnalysisPage> {
  double _rTol = 1.0;
  double _lTol = 5.0;
  double _cTol = 5.0;
  double _lenTol = 2.0;
  double _vfTol = 1.0;
  double _z0Tol = 2.0;
  double _targetVswr = 2.0;
  int _trials = 500;
  final int _seed = 42;
  ToleranceResult? _result;

  void _run() {
    final s = widget.state;
    final specs = s.elements.map((e) => e.toSpec(fallbackDesignFreqHz: s.frequency)).toList();
    setState(() {
      _result = ToleranceAnalyzer.runMonteCarlo(
        elements: specs,
        frequencyHz: s.frequency,
        systemZ0: s.zo,
        config: ToleranceConfig(
          trials: _trials,
          seed: _seed,
          resistorTolerancePct: _rTol,
          inductorTolerancePct: _lTol,
          capacitorTolerancePct: _cTol,
          lengthTolerancePct: _lenTol,
          velocityFactorTolerancePct: _vfTol,
          lineZ0TolerancePct: _z0Tol,
          targetMaxVswr: _targetVswr,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('Tolerance & Robustness Analysis')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Monte Carlo Parameters (Uniform ±Tol%)', style: TextStyle(fontWeight: FontWeight.bold)),
                  _slider('Resistor Tolerance', _rTol, 0, 20, '%', (v) => setState(() => _rTol = v)),
                  _slider('Inductor Tolerance', _lTol, 0, 20, '%', (v) => setState(() => _lTol = v)),
                  _slider('Capacitor Tolerance', _cTol, 0, 20, '%', (v) => setState(() => _cTol = v)),
                  _slider('Line Length Tolerance', _lenTol, 0, 10, '%', (v) => setState(() => _lenTol = v)),
                  _slider('Velocity Factor Uncertainty', _vfTol, 0, 10, '%', (v) => setState(() => _vfTol = v)),
                  _slider('Line Z₀ Tolerance', _z0Tol, 0, 10, '%', (v) => setState(() => _z0Tol = v)),
                  _slider('Target Max VSWR', _targetVswr, 1.1, 5.0, '', (v) => setState(() => _targetVswr = v)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Text('Trials: '),
                      DropdownButton<int>(
                        value: _trials,
                        items: const [100, 500, 1000, 2000]
                            .map((n) => DropdownMenuItem(value: n, child: Text('$n')))
                            .toList(),
                        onChanged: (v) => setState(() => _trials = v ?? 500),
                      ),
                      const Spacer(),
                      ElevatedButton.icon(
                        onPressed: _run,
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Run Simulation'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (r != null) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Simulation Summary (${r.trials} trials, seed=${r.seed})',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                    const SizedBox(height: 6),
                    Text('Distribution: ${r.distributionDescription}', style: const TextStyle(fontSize: 11)),
                    const Divider(),
                    Text('Nominal VSWR: ${r.nominalVswr.isFinite ? r.nominalVswr.toStringAsFixed(4) : "∞"}'),
                    Text('Mean VSWR: ${r.meanVswr.isFinite ? r.meanVswr.toStringAsFixed(4) : "∞"} (σ = ${r.stdDevVswr.toStringAsFixed(4)})'),
                    Text('Median (P50) VSWR: ${r.p50Vswr.isFinite ? r.p50Vswr.toStringAsFixed(4) : "∞"}'),
                    Text('P95 VSWR: ${r.p95Vswr.isFinite ? r.p95Vswr.toStringAsFixed(4) : "∞"}'),
                    Text('Worst Observed VSWR: ${r.worstObservedVswr.isFinite ? r.worstObservedVswr.toStringAsFixed(4) : "∞"}'),
                    const SizedBox(height: 8),
                    Text(
                      'Simulated Cases Meeting VSWR ≤ ${_targetVswr.toStringAsFixed(2)}: ${r.passPercentage.toStringAsFixed(1)}%',
                      style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.blue),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Note: This simulated pass rate depends on assumed component tolerances and sample count; '
                      'it does not represent actual manufacturing yield.',
                      style: TextStyle(fontSize: 10, fontStyle: FontStyle.italic),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _slider(String label, double value, double min, double max, String suffix, ValueChanged<double> onChanged) {
    return Row(
      children: [
        SizedBox(width: 180, child: Text('$label: ${value.toStringAsFixed(1)}$suffix', style: const TextStyle(fontSize: 12))),
        Expanded(child: Slider(value: value, min: min, max: max, onChanged: onChanged)),
      ],
    );
  }
}
