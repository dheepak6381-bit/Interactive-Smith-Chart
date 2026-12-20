import 'package:complex/complex.dart';
import 'complex_math.dart';

/// Explicit representation of impedance or admittance that safely handles
/// ideal open circuits (Z = ∞, Y = 0) and short circuits (Z = 0, Y = ∞).
enum ImpedanceKind {
  finite,
  openCircuit,
  shortCircuit,
  invalid,
}

class ImpedanceValue {
  final Complex? value;
  final ImpedanceKind kind;
  final String? note;

  const ImpedanceValue.finite(Complex v)
      : value = v,
        kind = ImpedanceKind.finite,
        note = null;

  const ImpedanceValue.open([this.note = 'Ideal open circuit'])
      : value = null,
        kind = ImpedanceKind.openCircuit;

  const ImpedanceValue.short([this.note = 'Ideal short circuit'])
      : value = ComplexMath.zero,
        kind = ImpedanceKind.shortCircuit;

  const ImpedanceValue.invalid([this.note = 'Invalid impedance'])
      : value = null,
        kind = ImpedanceKind.invalid;

  bool get isFinite => kind == ImpedanceKind.finite && value != null && ComplexMath.isFiniteComplex(value!);
  bool get isOpen => kind == ImpedanceKind.openCircuit;
  bool get isShort => kind == ImpedanceKind.shortCircuit;
  bool get isInvalid => kind == ImpedanceKind.invalid;

  factory ImpedanceValue.fromComplex(Complex z) {
    if (ComplexMath.isNaNComplex(z)) return const ImpedanceValue.invalid('NaN impedance');
    if (ComplexMath.isInfiniteComplex(z) || z.abs() >= RfConstants.openCircuitThreshold) {
      return const ImpedanceValue.open();
    }
    if (z.abs() <= RfConstants.shortCircuitThreshold) {
      return const ImpedanceValue.short();
    }
    return ImpedanceValue.finite(ComplexMath.clean(z));
  }

  /// Normalizes impedance: `z = Z / Z0` for real, positive Z0.
  ImpedanceValue normalize(double z0) {
    if (!z0.isFinite || z0 <= 0) {
      return const ImpedanceValue.invalid('Reference impedance Z0 must be real and positive.');
    }
    switch (kind) {
      case ImpedanceKind.openCircuit:
        return const ImpedanceValue.open();
      case ImpedanceKind.shortCircuit:
        return const ImpedanceValue.short();
      case ImpedanceKind.invalid:
        return this;
      case ImpedanceKind.finite:
        return ImpedanceValue.fromComplex(value! / Complex(z0, 0.0));
    }
  }

  /// Converts physical impedance `Z` (Ω) to physical admittance `Y = 1 / Z` (S).
  ImpedanceValue toAdmittance() {
    switch (kind) {
      case ImpedanceKind.openCircuit:
        return const ImpedanceValue.short('Zero admittance (open circuit)');
      case ImpedanceKind.shortCircuit:
        return const ImpedanceValue.open('Infinite admittance (short circuit)');
      case ImpedanceKind.invalid:
        return this;
      case ImpedanceKind.finite:
        final rec = ComplexMath.safeReciprocal(value!, tol: RfConstants.shortCircuitThreshold);
        if (rec == null) return const ImpedanceValue.open('Infinite admittance (short circuit)');
        return ImpedanceValue.finite(ComplexMath.clean(rec));
    }
  }

  /// Converts physical impedance `Z` (Ω) to normalized admittance `y = Z0 / Z` (dimensionless).
  ImpedanceValue toNormalizedAdmittance(double z0) {
    if (!z0.isFinite || z0 <= 0) {
      return const ImpedanceValue.invalid('Reference impedance Z0 must be real and positive.');
    }
    switch (kind) {
      case ImpedanceKind.openCircuit:
        return const ImpedanceValue.short('y = 0 (open circuit)');
      case ImpedanceKind.shortCircuit:
        return const ImpedanceValue.open('y = ∞ (short circuit)');
      case ImpedanceKind.invalid:
        return this;
      case ImpedanceKind.finite:
        final yNorm = ComplexMath.safeDivide(Complex(z0, 0.0), value!, tol: RfConstants.shortCircuitThreshold);
        if (yNorm == null) return const ImpedanceValue.open('y = ∞ (short circuit)');
        return ImpedanceValue.finite(ComplexMath.clean(yNorm));
    }
  }

  /// Converts normalized admittance `y` back to physical admittance `Y = y / Z0` (S).
  static ImpedanceValue physicalAdmittanceFromNormalized(ImpedanceValue yNorm, double z0) {
    if (!z0.isFinite || z0 <= 0) {
      return const ImpedanceValue.invalid('Reference impedance Z0 must be real and positive.');
    }
    if (!yNorm.isFinite) return yNorm;
    return ImpedanceValue.finite(ComplexMath.clean(yNorm.value! / Complex(z0, 0.0)));
  }

  String format({int decimals = 2, String unit = 'Ω'}) {
    switch (kind) {
      case ImpedanceKind.openCircuit:
        return '∞ (Open)';
      case ImpedanceKind.shortCircuit:
        return unit.isEmpty ? '0' : '0 $unit (Short)';
      case ImpedanceKind.invalid:
        return 'Invalid';
      case ImpedanceKind.finite:
        return ComplexMath.formatRect(value, decimals: decimals, unit: unit);
    }
  }

  @override
  String toString() => format();
}
