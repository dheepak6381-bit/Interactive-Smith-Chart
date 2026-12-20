import 'package:flutter/material.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';

class MicrostripCalculatorPage extends StatefulWidget {
  const MicrostripCalculatorPage({super.key});

  @override
  State<MicrostripCalculatorPage> createState() => _MicrostripCalculatorPageState();
}

class _MicrostripCalculatorPageState extends State<MicrostripCalculatorPage> {
  final _widthCtrl = TextEditingController(text: '3.0');
  final _heightCtrl = TextEditingController(text: '1.6');
  final _erCtrl = TextEditingController(text: '4.4');
  final _freqGhzCtrl = TextEditingController(text: '2.4');
  MicrostripResult? _result;

  @override
  void initState() {
    super.initState();
    _compute();
  }

  @override
  void dispose() {
    _widthCtrl.dispose();
    _heightCtrl.dispose();
    _erCtrl.dispose();
    _freqGhzCtrl.dispose();
    super.dispose();
  }

  void _compute() {
    final w = double.tryParse(_widthCtrl.text) ?? -1;
    final h = double.tryParse(_heightCtrl.text) ?? -1;
    final er = double.tryParse(_erCtrl.text) ?? -1;
    final fGhz = double.tryParse(_freqGhzCtrl.text) ?? -1;
    setState(() {
      _result = MicrostripCalculator.analyze(
        widthMm: w,
        substrateHeightMm: h,
        relativePermittivity: er,
        frequencyHz: fGhz * 1e9,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('Microstrip & Guided-Wavelength Calculator')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Substrate & Trace Geometry (Zero-Thickness Quasi-TEM Model)',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _widthCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Trace Width W (mm)'),
                  ),
                  TextField(
                    controller: _heightCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Substrate Height h (mm)'),
                  ),
                  TextField(
                    controller: _erCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Relative Permittivity εr (e.g., FR-4 ≈ 4.4)'),
                  ),
                  TextField(
                    controller: _freqGhzCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Frequency (GHz)'),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: _compute,
                    icon: const Icon(Icons.calculate),
                    label: const Text('Calculate'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (r != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Calculated Results (Approximate Quasi-Static Model)',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    const Divider(),
                    Text('Characteristic Impedance Z₀: ${r.z0Ohm.toStringAsFixed(2)} Ω',
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 15)),
                    Text('Effective Permittivity ε_eff: ${r.effectivePermittivity.toStringAsFixed(4)}',
                        style: const TextStyle(fontFamily: 'monospace')),
                    Text('Velocity Factor (VF): ${r.velocityFactor.toStringAsFixed(4)}',
                        style: const TextStyle(fontFamily: 'monospace')),
                    Text('Guided Wavelength λg: ${(r.guidedWavelengthMeters * 1000).toStringAsFixed(2)} mm',
                        style: const TextStyle(fontFamily: 'monospace')),
                    Text('W / h ratio: ${r.widthToHeightRatio.toStringAsFixed(3)}',
                        style: const TextStyle(fontFamily: 'monospace')),
                    const SizedBox(height: 8),
                    const Text(
                      'Model Limits: Hammerstad-Jensen zero-thickness quasi-TEM approximation; '
                      'best for 0.05 ≤ W/h ≤ 20 and 1 ≤ εr ≤ 20 below dispersion onset.',
                      style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic),
                    ),
                    if (r.warnings.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      ...r.warnings.map((w) => Text('Warning: $w', style: const TextStyle(color: Colors.orange, fontSize: 12))),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
