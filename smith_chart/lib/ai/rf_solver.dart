import 'dart:math' as math;
import 'package:complex/complex.dart';
import 'package:smith_chart/models/circuit_element.dart';

/// Analytic Solver for Impedance Matching
class RFSolver {
  /// Solves for Single Stub Matching (Shunt)
  /// Returns a list of solutions. Each solution is a list of [TransmissionLine, Stub]
  /// [zLoad]: Load impedance (unnormalized)
  /// [zo]: Characteristic impedance
  /// [frequency]: Operating frequency
  /// [shunt]: true for Shunt stub, false for Series stub (Only Shunt supported now)
  /// [openStub]: true for Open Circuit stub, false for Short Circuit stub
  static List<List<CircuitElement>> solveSingleStub(
    Complex zLoad,
    double zo,
    double frequency, {
    bool openStub = false,
  }) {
    // 1. Normalize Load
    Complex zLn = zLoad / Complex(zo, 0);

    // 2. Analytic Solution in Gamma Plane
    // We intersect the circle |Gamma|=magGamma with Circle g=1.
    // Circle g=1 in Gamma plane is centered at (-0.5, 0) with Radius 0.5.

    Complex gammaL = (zLn - Complex.one) / (zLn + Complex.one);
    double magGamma = gammaL.abs();

    // If magGamma is too small (already matched), return empty
    if (magGamma < 0.01) return [];
    // Cannot match if SWR=inf or active load
    if (magGamma >= 1.0) return [];

    // Calculate intersection points of |Gamma|=mag with g=1 circle
    // Intersection x-coordinate u:
    double u = -(magGamma * magGamma);
    // Intersection y-coordinate v:
    double v = magGamma * math.sqrt(1 - magGamma * magGamma);

    List<Complex> intersections = [Complex(u, v), Complex(u, -v)];

    List<List<CircuitElement>> results = [];

    for (Complex inter in intersections) {
      // A. Calculate Line Length d (Rotation from GammaL to Intersection)
      // Rotation angle theta = angle_Intersection - angle_Load
      // theta = -2 * beta * d
      double angL = gammaL.argument();
      double angI = inter.argument();
      double electricalLengthRad = (angL - angI);

      // Normalize positive
      while (electricalLengthRad < 0) { electricalLengthRad += 2 * math.pi; }
      electricalLengthRad /= 2.0; // This is (beta * d)

      // Convert to meters
      double c = 299792458;
      double lambda = c / frequency;
      double lengthMeters = (electricalLengthRad / (2 * math.pi)) * lambda;

      // B. Calculate Stub Susceptance needed
      // Y_at_inter = 1 + jB. We need stub Y = -jB.
      Complex yAtInter = (Complex.one - inter) / (Complex.one + inter);
      double bStubNeeded = -yAtInter.imaginary;

      // C. Calculate Stub Length 'l'
      double stubElectricalLength = 0;
      if (openStub) {
        // Y_stub = j tan(bl) => tan(bl) = B_needed
        stubElectricalLength = math.atan(bStubNeeded);
      } else {
        // Short Stub
        // Y_stub = -j / tan(bl) => tan(bl) = -1/B_needed
        stubElectricalLength = math.atan(-1.0 / bStubNeeded);
      }

      // Normalize positive length
      while (stubElectricalLength < 0) { stubElectricalLength += math.pi; }

      double stubLengthMeters = (stubElectricalLength / (2 * math.pi)) * lambda;

      // Create Elements
      var tLine = TransmissionLine(
        id: 'auto_line_${results.length}',
        length: lengthMeters,
        velocityFactor: 1.0,
      );

      var stub = openStub
          ? OpenStub(
              id: 'auto_stub_${results.length}',
              length: stubLengthMeters,
              velocityFactor: 1.0,
            )
          : ShortStub(
              id: 'auto_stub_${results.length}',
              length: stubLengthMeters,
              velocityFactor: 1.0,
            );

      results.add([tLine, stub]);
    }

    return results;
  }

  /// Solves for Double Stub Matching
  /// Returns a list of solutions. Each solution is a list of [Stub, TransmissionLine, Stub]
  static List<List<CircuitElement>> solveDoubleStub(
    Complex zLoad,
    double zo,
    double frequency,
    double stubSpacingLambda, {
    bool openStub = false,
  }) {
    Complex zLn = zLoad / Complex(zo, 0);
    Complex yLn = Complex.one / zLn;
    double gL = yLn.real;

    // 1. Define Auxiliary Circle
    // Rotate g=1 circle TOWARDS LOAD (Counter-Clockwise) by d
    double angleAux = 4.0 * math.pi * stubSpacingLambda;
    double x1 = -0.5 * math.cos(angleAux);
    double y1 = -0.5 * math.sin(angleAux);
    double r1 = 0.5;

    // 2. Define g = gL Circle
    double x2 = -gL / (gL + 1.0);
    double y2 = 0.0;
    double r2 = 1.0 / (gL + 1.0);

    // 3. Find Intersections
    double dx = x2 - x1;
    double dy = y2 - y1;
    double dist = math.sqrt(dx * dx + dy * dy);

    if (dist > r1 + r2 || dist < (r1 - r2).abs() || dist == 0) {
      // No solution (Forbidden region)
      return [];
    }

    double a = (r1 * r1 - r2 * r2 + dist * dist) / (2.0 * dist);
    double hSq = r1 * r1 - a * a;
    if (hSq < 0) hSq = 0;
    double h = math.sqrt(hSq);

    double x3 = x1 + a * dx / dist;
    double y3 = y1 + a * dy / dist;

    List<Complex> intersections = [
      Complex(x3 + h * dy / dist, y3 - h * dx / dist),
      Complex(x3 - h * dy / dist, y3 + h * dx / dist),
    ];

    List<List<CircuitElement>> results = [];
    double c = 299792458;
    double lambda = c / frequency;
    double lengthMeters = stubSpacingLambda * lambda;

    for (int i = 0; i < intersections.length; i++) {
      Complex gamma1 = intersections[i];
      // Due to precision, handle exact -1 edge cases
      if (gamma1.real == -1.0 && gamma1.imaginary == 0.0) continue;
      
      Complex y1Point = (Complex.one - gamma1) / (Complex.one + gamma1);
      double b1Needed = y1Point.imaginary - yLn.imaginary;

      // Rotate gamma1 towards generator by d to get gamma2
      double rotAngle = -4.0 * math.pi * stubSpacingLambda;
      Complex rotFactor = Complex(math.cos(rotAngle), math.sin(rotAngle));
      Complex gamma2 = gamma1 * rotFactor;

      Complex y2Point = (Complex.one - gamma2) / (Complex.one + gamma2);
      double b2Needed = -y2Point.imaginary;

      double l1Elec = 0;
      double l2Elec = 0;
      if (openStub) {
        l1Elec = math.atan(b1Needed);
        l2Elec = math.atan(b2Needed);
      } else {
        l1Elec = math.atan(-1.0 / b1Needed);
        l2Elec = math.atan(-1.0 / b2Needed);
      }

      while (l1Elec < 0) { l1Elec += math.pi; }
      while (l2Elec < 0) { l2Elec += math.pi; }

      var stub1 = openStub
          ? OpenStub(id: 'ds_stub1_$i', length: (l1Elec / (2 * math.pi)) * lambda, velocityFactor: 1.0)
          : ShortStub(id: 'ds_stub1_$i', length: (l1Elec / (2 * math.pi)) * lambda, velocityFactor: 1.0);

      var tLine = TransmissionLine(id: 'ds_tline_$i', length: lengthMeters, velocityFactor: 1.0);

      var stub2 = openStub
          ? OpenStub(id: 'ds_stub2_$i', length: (l2Elec / (2 * math.pi)) * lambda, velocityFactor: 1.0)
          : ShortStub(id: 'ds_stub2_$i', length: (l2Elec / (2 * math.pi)) * lambda, velocityFactor: 1.0);

      results.add([stub1, tLine, stub2]);
    }
    return results;
  }
}
