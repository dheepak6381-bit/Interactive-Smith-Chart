import 'package:complex/complex.dart';
import 'package:flutter/material.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';
import 'package:smith_chart/state/circuit_state.dart';
import 'package:smith_chart/theme/app_colors.dart';

class RfFormulaItem {
  final String title;
  final String expression;
  final String symbols;
  final String units;
  final String assumptions;
  final String example;

  const RfFormulaItem({
    required this.title,
    required this.expression,
    required this.symbols,
    required this.units,
    required this.assumptions,
    required this.example,
  });
}

const List<RfFormulaItem> rfFormulaLibrary = [
  RfFormulaItem(
    title: 'Normalized Impedance & Admittance',
    expression: 'z = Z / Z₀   |   Y = 1 / Z   |   y = Z₀ / Z',
    symbols: 'Z complex impedance, Z₀ reference impedance, Y admittance, y normalized admittance.',
    units: 'Z, Z₀ in Ω; Y in Siemens (S); z, y dimensionless.',
    assumptions: 'Real, positive reference impedance Z₀ > 0.',
    example: 'Z = 100 + j50 Ω, Z₀ = 50 Ω → z = 2 + j1, Y = 0.008 − j0.004 S, y = 0.4 − j0.2.',
  ),
  RfFormulaItem(
    title: 'Reflection Coefficient (Γ)',
    expression: 'Γ = (Z − Z₀) / (Z + Z₀) = (z − 1) / (z + 1)',
    symbols: 'Γ complex reflection ratio at reference plane.',
    units: 'Dimensionless magnitude |Γ| ∈ [0, 1] for passive loads; angle θ in degrees/radians.',
    assumptions: 'Traveling-wave / power-wave definition for real positive Z₀.',
    example: 'Z = 100 Ω, Z₀ = 50 Ω → Γ = +1/3 = 0.3333 ∠ 0°.',
  ),
  RfFormulaItem(
    title: 'VSWR & Return Loss',
    expression: 'VSWR = (1 + |Γ|) / (1 − |Γ|)   |   RL = −20 log₁₀(|Γ|)',
    symbols: '|Γ| reflection magnitude, RL positive return loss.',
    units: 'VSWR dimensionless (≥ 1, ∞ at total reflection); RL in dB.',
    assumptions: 'Passive load (|Γ| ≤ 1); undefined VSWR for active loads (|Γ| > 1).',
    example: 'For |Γ| = 1/3: VSWR = 2.0, RL = 9.54 dB, S11 = −9.54 dB.',
  ),
  RfFormulaItem(
    title: 'Accepted & Reflected Power Fractions',
    expression: 'P_refl / P_inc = |Γ|²   |   P_acc / P_inc = 1 − |Γ|²   |   ML = −10 log₁₀(1 − |Γ|²)',
    symbols: 'P_inc incident, P_refl reflected, P_acc accepted into load terminals, ML mismatch loss.',
    units: 'Fractions in [0, 1] (or %); ML in dB.',
    assumptions: 'Distinct from antenna radiation efficiency and conductor loss.',
    example: 'At |Γ| = 0.5: 25% reflected, 75% accepted, mismatch loss ML = 1.25 dB.',
  ),
  RfFormulaItem(
    title: 'Transmission Line Input Impedance & Guided Wavelength',
    expression: 'Z_in(ℓ) = Z₀ [Z_L + Z₀ tanh(γℓ)] / [Z₀ + Z_L tanh(γℓ)],   λ_g = (c · VF) / f',
    symbols: 'γ = α + jβ propagation constant, ℓ physical length, VF velocity factor, f frequency.',
    units: 'ℓ, λ_g in m; f in Hz; Z_in in Ω; α in Np/m (from dB/m).',
    assumptions: 'TEM / quasi-TEM single-mode uniform line; c = 299,792,458 m/s.',
    example: 'Quarter-wave (ℓ = λ_g/4) lossless line: Z_in = Z₀² / Z_L.',
  ),
  RfFormulaItem(
    title: 'Open & Short Stub Admittance',
    expression: 'Y_short = −j Y₀ cot(βℓ)   |   Y_open = +j Y₀ tan(βℓ)',
    symbols: 'Y₀ = 1/Z₀_stub characteristic admittance, β = 2π / λ_g.',
    units: 'Y_short, Y_open in Siemens (S).',
    assumptions: 'Lossless ideal termination; physical length preserves VF during frequency sweeps.',
    example: 'An 0.125 λ shorted stub presents Y_in = −j/Z₀ (shunt inductive).',
  ),
  RfFormulaItem(
    title: 'Standing Wave Positions (d_max, d_min)',
    expression: 'd_max = θ_Γ / (4π) mod 0.5 λ   |   d_min = (d_max − 0.25) mod 0.5 λ',
    symbols: 'θ_Γ reflection phase in radians, distances measured toward generator.',
    units: 'Normalized wavelengths (λ), convertible to meters via d · λ_g.',
    assumptions: 'Undefined when |Γ| = 0 (perfect match has constant envelope).',
    example: 'Short circuit (Γ = −1, θ = π): voltage minimum right at the load (d_min = 0).',
  ),
  RfFormulaItem(
    title: 'Quarter-Wave Matching Transformer',
    expression: 'Z_q = √(Z₀ · R_L)   with ℓ = λ_g / 4',
    symbols: 'Z_q transformer line impedance, R_L purely real load resistance.',
    units: 'Z_q, Z₀, R_L in Ω; ℓ in m or λ.',
    assumptions: 'Applies at design frequency f₀ to positive real R_L (or after neutralizing X_L).',
    example: 'Matching 100 Ω to 50 Ω gives Z_q = √5000 = 70.71 Ω.',
  ),
  RfFormulaItem(
    title: 'Microstrip Effective Permittivity (Hammerstad-Jensen)',
    expression: 'ε_eff ≈ (ε_r + 1)/2 + (ε_r − 1)/2 · (1 + 12h/W)^(−0.5)',
    symbols: 'W trace width, h dielectric substrate height, ε_r relative permittivity.',
    units: 'W, h in mm; ε_eff dimensionless; VF ≈ 1 / √ε_eff.',
    assumptions: 'Quasi-static microstrip approximation (W/h ≥ 0.1).',
    example: 'FR4 (ε_r = 4.4) with W/h ≈ 1.8 gives Z₀ ≈ 50 Ω and ε_eff ≈ 3.3.',
  ),
  RfFormulaItem(
    title: 'Two-Port S-Parameter Insertion & Return Loss',
    expression: 'RL = −20 log₁₀(|S11|)   |   IL = −20 log₁₀(|S21|)',
    symbols: 'S11 input reflection, S21 forward transmission coefficient.',
    units: 'RL, IL in dB; S_ij complex linear.',
    assumptions: 'Terminated in dataset reference impedance R (usually 50 Ω); row order freq S11 S21 S12 S22.',
    example: '|S21| = 0.7071 → IL = 3.01 dB.',
  ),
];

class FormulaExplorerPage extends StatefulWidget {
  final CircuitState? state;
  final VoidCallback? onOpenStudio;

  const FormulaExplorerPage({this.state, this.onOpenStudio, super.key});

  @override
  State<FormulaExplorerPage> createState() => _FormulaExplorerPageState();
}

class _FormulaExplorerPageState extends State<FormulaExplorerPage> {
  final _rCtrl = TextEditingController(text: '75');
  final _xCtrl = TextEditingController(text: '50');
  final _z0Ctrl = TextEditingController(text: '50');
  final _fMHzCtrl = TextEditingController(text: '1000');
  final _vfCtrl = TextEditingController(text: '0.66');

  @override
  void dispose() {
    _rCtrl.dispose();
    _xCtrl.dispose();
    _z0Ctrl.dispose();
    _fMHzCtrl.dispose();
    _vfCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = double.tryParse(_rCtrl.text.trim()) ?? 50.0;
    final x = double.tryParse(_xCtrl.text.trim()) ?? 0.0;
    final z0 = (double.tryParse(_z0Ctrl.text.trim()) ?? 50.0).clamp(1e-6, 1e6);
    final fHz = ((double.tryParse(_fMHzCtrl.text.trim()) ?? 1000.0) * 1e6).clamp(1.0, 1e12);
    final vf = (double.tryParse(_vfCtrl.text.trim()) ?? 1.0).clamp(0.05, 1.0);

    final zImp = ImpedanceValue.fromComplex(Complex(r, x));
    final zNorm = zImp.normalize(z0);
    final yPhys = zImp.toAdmittance();
    final gamma = ReflectionCalculator.impedanceToGamma(zImp, z0);
    final refl = ReflectionCalculator.fromGamma(gamma);
    final pwr = PowerCalculator.fromGamma(gamma);
    final lambdaG = TransmissionLineMath.guidedWavelengthMeters(fHz, velocityFactor: vf);

    return Scaffold(
      appBar: AppBar(title: const Text('RF Formula Explorer & Calculator')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.calculate_outlined, color: AppTheme.primary(context)),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Interactive RF Formula Calculator (Live Pure-Dart Engine)',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ),
                      if (widget.state != null && widget.onOpenStudio != null)
                        OutlinedButton.icon(
                          onPressed: () {
                            widget.state!.updateZo(z0);
                            widget.state!.updateFrequency(fHz);
                            widget.state!.updateLoad(r, x);
                            widget.onOpenStudio!();
                          },
                          icon: const Icon(Icons.radar, size: 16),
                          label: const Text('Open in Studio'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _numField(_rCtrl, 'R (Ω)', 100),
                      _numField(_xCtrl, 'X (Ω)', 100),
                      _numField(_z0Ctrl, 'Z₀ (Ω)', 95),
                      _numField(_fMHzCtrl, 'f (MHz)', 105),
                      _numField(_vfCtrl, 'VF', 80),
                    ],
                  ),
                  const Divider(height: 20),
                  Wrap(
                    spacing: 18,
                    runSpacing: 6,
                    children: [
                      _calcChip('z = Z/Z₀', zNorm.isFinite ? '${zNorm.value!.real.toStringAsFixed(3)}${zNorm.value!.imaginary >= 0 ? "+" : "-"}j${zNorm.value!.imaginary.abs().toStringAsFixed(3)}' : 'Singular'),
                      _calcChip('Y (mS)', yPhys.isFinite ? '${(yPhys.value!.real * 1000).toStringAsFixed(2)}${(yPhys.value!.imaginary * 1000) >= 0 ? "+" : "-"}j${(yPhys.value!.imaginary * 1000).abs().toStringAsFixed(2)}' : 'Singular'),
                      _calcChip('Γ', ComplexMath.formatPolar(gamma, magDecimals: 4, angleDecimals: 1)),
                      _calcChip('VSWR', refl.vswr.format(decimals: 3)),
                      _calcChip('RL', refl.returnLossDb.format(decimals: 2, unit: 'dB')),
                      _calcChip('ML', pwr.mismatchLossDb.format(decimals: 2, unit: 'dB')),
                      _calcChip('P_acc', pwr.acceptedPowerPercent.format(decimals: 1, unit: '%')),
                      _calcChip('λ_g', lambdaG != null ? '${(lambdaG * 1000).toStringAsFixed(2)} mm' : 'N/A'),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          for (final f in rfFormulaLibrary)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(f.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceVariant(context),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: SelectableText(
                        f.expression,
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text('Symbols: ${f.symbols}', style: const TextStyle(fontSize: 12)),
                    Text('Units: ${f.units}', style: TextStyle(fontSize: 12, color: AppTheme.primary(context))),
                    Text('Assumptions: ${f.assumptions}', style: TextStyle(fontSize: 12, color: AppTheme.textSecondary(context))),
                    const SizedBox(height: 4),
                    Text('Example: ${f.example}', style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _numField(TextEditingController ctrl, String label, double width) {
    return SizedBox(
      width: width,
      child: TextField(
        controller: ctrl,
        keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
        decoration: InputDecoration(labelText: label, isDense: true),
        onChanged: (_) => setState(() {}),
      ),
    );
  }

  Widget _calcChip(String label, String val) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.surfaceVariant(context),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.borderSubtle(context)),
      ),
      child: Text(
        '$label: $val',
        style: const TextStyle(fontFamily: 'monospace', fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}
