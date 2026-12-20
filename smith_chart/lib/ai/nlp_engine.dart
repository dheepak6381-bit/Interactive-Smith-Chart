import 'package:smith_chart/state/circuit_state.dart';
import 'package:smith_chart/models/circuit_element.dart';
import 'package:smith_chart/ai/knowledge_base.dart';
import 'package:smith_chart/ai/rf_knowledge_db.dart';
import 'package:complex/complex.dart';
import 'dart:math' as math;

enum IntentType {
  command, // Add element
  query, // Ask question
  solve, // Auto match
  example, // View or apply examples
  labQuestion, // Complex lab questions
  analysis, // Analytical evaluation (SWR, Admittance, etc)
  reverseSolve, // Reverse calculation from SWR and d_min
  unknown,
}

class NIpResult {
  final IntentType type;
  final String response;
  final List<CircuitElement>? elementsToAdd;
  final double? zo;
  final double? frequency;
  final double? zlR;
  final double? zlX;
  final bool? isDoubleStub;

  NIpResult(this.type, this.response, {
    this.elementsToAdd,
    this.zo,
    this.frequency,
    this.zlR,
    this.zlX,
    this.isDoubleStub,
  });
}

class NLPEngine {
  static NIpResult process(String text, {bool isExamMode = false}) {
    String t = text.toLowerCase().trim();

    // EXAM MODE SECURITY: Intercept any attempts to use solvers/practice modes
    if (isExamMode) {
      if (t.contains("practice") || t.contains("solve") || t.contains("match") || t.contains("example") || t.contains("stub") || t.contains("exercise") || t.contains("sum")) {
         return NIpResult(
           IntentType.unknown,
           "**Security Alert:** AI practice, solver, and example modules are disabled during active examination sessions to prevent academic malpractice."
         );
      }
    }

    // Reverse Solve Intent
    if (t.contains("swr") && (t.contains("minimum") || t.contains("dmin") || t.contains("d_min")) && (t.contains("find") || t.contains("calculate") || t.contains("what is"))) {
      final swrRegex = RegExp(r"swr\s*(?:is|=)?\s*([0-9]*\.?[0-9]+)", caseSensitive: false);
      final distRegex = RegExp(r"(?:minimum|dmin|d_min)\s*(?:at|is|=)?\s*([0-9]*\.?[0-9]+)\s*(?:\\lambda|λ|cm|m)", caseSensitive: false);
      final zoRegex = RegExp(r"(?:z_?0|zo)\s*(?:is|=)?\s*([0-9]*\.?[0-9]+)", caseSensitive: false);

      final swrMatch = swrRegex.firstMatch(text);
      final distMatch = distRegex.firstMatch(text);
      
      if (swrMatch != null && distMatch != null) {
        double swr = double.tryParse(swrMatch.group(1) ?? '1.0') ?? 1.0;
        double dMin = double.tryParse(distMatch.group(1) ?? '0.0') ?? 0.0;
        
        // Handle cm/m conversion if unit is provided (assume λ=1 if not specified or explicit λ)
        if (text.toLowerCase().contains("cm") && !text.toLowerCase().contains("λ")) {
          // Simplification: we need frequency to convert cm to lambda, assume it's lambda for now
          // Or just parse lambda directly for the textbook reverse solve.
        }

        double zo = 50.0;
        final zoMatch = zoRegex.firstMatch(text);
        if (zoMatch != null) {
          zo = double.tryParse(zoMatch.group(1) ?? '50.0') ?? 50.0;
        }

        double magGamma = (swr - 1) / (swr + 1);
        double phaseRad = math.pi + 4 * math.pi * dMin;
        
        // Wrap to [-pi, pi]
        while (phaseRad > math.pi) { phaseRad -= 2 * math.pi; }
        while (phaseRad < -math.pi) { phaseRad += 2 * math.pi; }

        Complex gammaL = Complex(magGamma * math.cos(phaseRad), magGamma * math.sin(phaseRad));
        Complex zLNorm = (Complex.one + gammaL) / (Complex.one - gammaL);
        Complex zL = zLNorm * Complex(zo, 0);

        String answer = "### Reverse Solver Results\n\n"
            "**Input Parameters:**\n"
            "* **SWR**: ${swr.toStringAsFixed(2)}\n"
            "* **d_min**: ${dMin.toStringAsFixed(3)} λ\n"
            "* **Z_0**: ${zo.toStringAsFixed(1)} Ω\n\n"
            "**Calculated Values:**\n"
            "* **Reflection Coefficient (Γ)**: ${magGamma.toStringAsFixed(3)} ∠ ${(phaseRad * 180 / math.pi).toStringAsFixed(1)}°\n"
            "* **Load Impedance (Z_L)**: ${zL.real.toStringAsFixed(2)} ${zL.imaginary >= 0 ? '+' : '-'} j${zL.imaginary.abs().toStringAsFixed(2)} Ω\n\n"
            "I've plotted this load directly onto the Smith Chart for you.";

        return NIpResult(
          IntentType.reverseSolve,
          answer,
          zo: zo,
          zlR: zL.real,
          zlX: zL.imaginary,
          elementsToAdd: [LoadElement(value: zL.real, imaginaryValue: zL.imaginary)]
        );
      }
    }

    // 1. Check for Practice Intent
    if (t.contains("practice") || t.contains("give me a sum") || t.contains("exercise") || t.contains("sample")) {
      final exercise = RFKnowledgeDatabase.getRandomExercise();
      
      return NIpResult(
         IntentType.labQuestion,
         "**${exercise.title}**\n\n${exercise.description}\n\nI have set this problem up directly on your Smith Chart canvas! Use the element parameters panel to adjust the distances and lengths to solve this practically.",
         zo: exercise.zo,
         zlR: exercise.loadR,
         zlX: exercise.loadX,
         isDoubleStub: exercise.isDoubleStub,
      );
    }

    // 2. Check for LAB QUESTIONS (Stub Matching)
    final isMatchingProblem = (t.contains("stub") || t.contains("match")) && 
                              (t.contains("zl=") || t.contains("load") || t.contains("normalization") || t.contains("match for"));
    
    if (isMatchingProblem) {
      bool isDouble = t.contains("double");
      
      double r = 50.0;
      double x = 0.0;
      double zo = 50.0;
      
      // Clean up unicode minus signs often found in copy-pasted lab instructions
      String cleanText = text
          .replaceAll('−', '-')
          .replaceAll('𝑍', 'Z')
          .replaceAll('𝐿', 'L')
          .replaceAll('𝑗', 'j');
      
      // Parse ZL
      final zlRegex = RegExp(r"z_?l\s*=\s*([-+]?[0-9]*\.?[0-9]+)\s*([-+])\s*j\s*([0-9]*\.?[0-9]+)", caseSensitive: false);
      final zLMatch = zlRegex.firstMatch(cleanText); // use original text for casing/spacing
      if (zLMatch != null) {
        r = double.tryParse(zLMatch.group(1) ?? '50') ?? 50.0;
        String sign = zLMatch.group(2) ?? '+';
        x = double.tryParse(zLMatch.group(3) ?? '0') ?? 0.0;
        if (sign == '-') { x = -x; }
      }

      // Parse Z0
      final zoRegex = RegExp(r"(?:z_?0|characteristic impedance)\s*=\s*([0-9]*\.?[0-9]+)", caseSensitive: false);
      final zOMatch = zoRegex.firstMatch(cleanText);
      if (zOMatch != null) {
        zo = double.tryParse(zOMatch.group(1) ?? '50.0') ?? 50.0;
      } else {
        // Look for "to a XX ohm"
        final zoRegexAlt = RegExp(r"to a ([0-9]*\.?[0-9]+)\s*(?:ohm|Ω)", caseSensitive: false);
        final altMatch = zoRegexAlt.firstMatch(cleanText);
        if (altMatch != null) {
            zo = double.tryParse(altMatch.group(1) ?? '50.0') ?? 50.0;
        }
      }

      // Parse Frequency
      double? freq;
      final freqRegex = RegExp(r"(?:frequency|freq)\s*(?:is|:|=)?\s*([0-9]*\.?[0-9]+)\s*(ghz|mhz|khz|hz|λ|lambda)?", caseSensitive: false);
      final freqMatch = freqRegex.firstMatch(cleanText);
      if (freqMatch != null) {
        double val = double.tryParse(freqMatch.group(1) ?? '1.0') ?? 1.0;
        String unit = (freqMatch.group(2) ?? 'ghz').toLowerCase();
        double multiplier = 1e9;
        if (unit == 'mhz') { multiplier = 1e6; }
        else if (unit == 'khz') { multiplier = 1e3; }
        else if (unit == 'hz') { multiplier = 1.0; }
        freq = val * multiplier;
      }
      
      String typeLabel = isDouble ? "Double Stub" : "Single Stub";
      return NIpResult(
         IntentType.labQuestion,
         "Detected Lab Problem: **$typeLabel Matching**\nSetting Z₀ = $zo Ω, Load Zₗ = $r ${x >= 0 ? '+' : ''}j$x Ω, and f = ${freq != null ? (freq >= 1e9 ? '${(freq/1e9).toStringAsFixed(2)}GHz' : '${(freq/1e6).toStringAsFixed(2)}MHz') : '1GHz'} on your Smith Chart.\n\nI have added the matching stubs. Tune their lengths using the slider panel to get a perfect match!",
         zo: zo,
         zlR: r,
         zlX: x,
         frequency: freq,
         isDoubleStub: isDouble,
      );
    }
    
    // 5. Check for ANALYTICAL/THEORY SOLVING (Evaluate SWR, Admittance, Minimums)
    if ((t.contains("determine") || t.contains("calculate") || t.contains("swr") || t.contains("admittance") || t.contains("voltage minimum")) && (t.contains("z") || t.contains("load"))) {
      double r = 50.0;
      double x = 0.0;
      double zo = 50.0;
      
      String cleanText = text
          .replaceAll('−', '-')
          .replaceAll('𝑍', 'Z')
          .replaceAll('𝐿', 'L')
          .replaceAll('𝑗', 'j');
      bool found = false;
      
      final zlRegex = RegExp(r"z_?l\s*=\s*([-+]?[0-9]*\.?[0-9]+)\s*([-+])\s*j\s*([0-9]*\.?[0-9]+)", caseSensitive: false);
      final zLMatch = zlRegex.firstMatch(cleanText);
      if (zLMatch != null) {
        r = double.tryParse(zLMatch.group(1) ?? '50') ?? 50.0;
        String sign = zLMatch.group(2) ?? '+';
        x = double.tryParse(zLMatch.group(3) ?? '0') ?? 0.0;
        if (sign == '-') { x = -x; }
        found = true;
      }

      final zoRegex = RegExp(r"(?:z_?0|characteristic impedance)\s*=\s*([0-9]*\.?[0-9]+)", caseSensitive: false);
      final zOMatch = zoRegex.firstMatch(cleanText);
      if (zOMatch != null) {
        zo = double.tryParse(zOMatch.group(1) ?? '50.0') ?? 50.0;
        found = true;
      } else {
        final zoRegexAlt = RegExp(r"to a ([0-9]*\.?[0-9]+)\s*(?:ohm|Ω)", caseSensitive: false);
        final altMatch = zoRegexAlt.firstMatch(cleanText);
        if (altMatch != null) {
            zo = double.tryParse(altMatch.group(1) ?? '50.0') ?? 50.0;
        }
      }

      if (found) {
        Complex zL = Complex(r, x);
        Complex z0C = Complex(zo, 0);

        CircuitState tempState = CircuitState();
        tempState.zo = zo;
        tempState.elements.add(LoadElement(value: r, imaginaryValue: x));

        Complex yL = tempState.admittance;
        Complex gamma = tempState.reflectionCoefficient;
        double magG = gamma.abs();
        double swr = tempState.vswr;
        double phaseRad = gamma.argument();
        
        double dMax = tempState.distanceToVoltageMax;
        double dMin = tempState.distanceToVoltageMin;

        // Check for distance Zin(d) calculation
        final distRegex = RegExp(r"([0-9]*\.?[0-9]+)\s*(?:\\lambda|λ|wavelengths?)", caseSensitive: false);
        final distMatch = distRegex.firstMatch(cleanText);
        String zinString = "";
        if (distMatch != null) {
           double dVal = double.tryParse(distMatch.group(1) ?? '0') ?? 0.0;
           double betaD = 2 * math.pi * dVal;
           Complex jZ0tan = Complex(0, zo * math.tan(betaD));
           Complex jZLtan = zL * Complex(0, math.tan(betaD));
           Complex zIn = z0C * ((zL + jZ0tan) / (z0C + jZLtan));
           zinString = "* **Input Impedance at $dValλ (Z_in)**: ${zIn.real.toStringAsFixed(2)} ${zIn.imaginary >= 0 ? '+' : ''}j${zIn.imaginary.toStringAsFixed(2)} Ω\n";
        }

        String answer = "### Mathematical Analysis\n\n"
            "**Input Parameters:**\n"
            "* **Z_0**: ${zo.toStringAsFixed(1)} Ω\n"
            "* **Z_L**: ${r.toStringAsFixed(1)} ${x >= 0 ? '+' : ''}j${x.toStringAsFixed(1)} Ω\n\n"
            "**Calculated Values:**\n"
            "* **Load Admittance (Y_L)**: ${(yL.real * 1000).toStringAsFixed(3)} ${yL.imaginary >= 0 ? '+' : ''}j${(yL.imaginary * 1000).toStringAsFixed(3)} mS\n"
            "* **Reflection Coefficient (Γ)**: ${magG.toStringAsFixed(3)} ∠ ${(phaseRad * 180 / math.pi).toStringAsFixed(1)}°\n"
            "* **SWR (VSWR)**: ${swr > 900 ? 'Infinity' : swr.toStringAsFixed(3)}\n"
            "* **Distance to first voltage max (d_max)**: ${dMax.toStringAsFixed(3)} λ\n"
            "* **Distance to first voltage min (d_min)**: ${dMin.toStringAsFixed(3)} λ\n"
            "$zinString\n"
            "I've plotted your exact load directly onto the Smith Chart so you can visualize these variables.";

        return NIpResult(
           IntentType.analysis,
           answer,
           zo: zo,
           zlR: r,
           zlX: x,
        );
      }
    }

    // 6. Check for Solve Intent
    if (t.contains("solve") || t.contains("match") || t.contains("fix")) {
      return NIpResult(
        IntentType.solve,
        "Running deterministic analytical RF matching solver...",
      );
    }

    // 4. Check Knowledge Base
    String? kbAnswer = KnowledgeBase.answer(t);
    if (kbAnswer != null) {
      return NIpResult(IntentType.query, kbAnswer);
    }

    // 5. Check for Example Intent
    if (t.contains("example")) {
      return NIpResult(
        IntentType.example,
        "Which matching example would you like to see?",
      );
    }

    // 3. Command Parsing (Add Load, Add Line, etc.)
    if (t.contains("zin") || t.contains("initial impedance")) {
      return _parseAddCommand(t.startsWith("add ") ? t : "add load $t");
    }

    if (t.startsWith("add ")) {
      return _parseAddCommand(t);
    }

    // Default
    return NIpResult(
      IntentType.unknown,
      "I didn't quite understand. Try 'Add load 50', 'Add short stub', or 'What is VSWR?'.",
    );
  }

  static NIpResult _parseAddCommand(String text) {
    if (text.contains("z0") || text.contains("zo") || text.contains("characteristic impedance")) {
       List<double> numbers = _extractAllNumbers(text);
       if (numbers.isNotEmpty) {
           double zo = numbers[0];
           return NIpResult(
               IntentType.command,
               "Set Characteristic Impedance (Z\u2080) to $zo Ω",
               zo: zo,
           );
       }
    }

    // ADD FREQUENCY
    if (text.contains("frequency") || text.contains("freq")) {
      List<double> numbers = _extractAllNumbers(text);
      if (numbers.isNotEmpty) {
        double val = numbers[0];
        double multiplier = 1.0;
        if (text.contains("ghz")) { multiplier = 1e9; }
        else if (text.contains("mhz")) { multiplier = 1e6; }
        else if (text.contains("khz")) { multiplier = 1e3; }
        
        return NIpResult(
          IntentType.command,
          "Set Frequency to ${val.toStringAsFixed(2)} ${text.contains("ghz") ? "GHz" : text.contains("mhz") ? "MHz" : "Hz"}",
          frequency: val * multiplier,
        );
      }
    }

    // ADD LOAD
    if (text.contains("load")) {
      List<double> numbers = _extractAllNumbers(text);
      double r = 50.0;
      double x = 0.0;

      if (numbers.isNotEmpty) { r = numbers[0]; }
      if (numbers.length > 1) { x = numbers[1]; }

      // Handle "50+j20" specifically if regex captured them separately
      return NIpResult(
        IntentType.command,
        "Added Load ($r + j$x Ω)",
        elementsToAdd: [LoadElement(value: r, imaginaryValue: x)],
      );
    }

    if (text.contains("line") || text.contains("transmission")) {
      double len = 0.1;
      List<double> numbers = _extractAllNumbers(text);
      if (numbers.isNotEmpty) { len = numbers[0]; }

      return NIpResult(
        IntentType.command,
        "Added Transmission Line (Length: $len m)",
        elementsToAdd: [
          TransmissionLine(
            id: 'tline_${DateTime.now().millisecondsSinceEpoch}',
            length: len,
            velocityFactor: 1.0,
          ),
        ],
      );
    }

    // ADD SHORT STUB
    if (text.contains("short stub") || text.contains("shorted stub")) {
      double len = 0.1;
      List<double> numbers = _extractAllNumbers(text);
      if (numbers.isNotEmpty) { len = numbers[0]; }

      return NIpResult(
        IntentType.command,
        "Added Short Stub (Length: $len m)",
        elementsToAdd: [
          ShortStub(
            id: 'stub_${DateTime.now().millisecondsSinceEpoch}',
            length: len,
            velocityFactor: 1.0,
          ),
        ],
      );
    }

    // ADD OPEN STUB
    if (text.contains("open stub")) {
      double len = 0.1;
      List<double> numbers = _extractAllNumbers(text);
      if (numbers.isNotEmpty) { len = numbers[0]; }

      return NIpResult(
        IntentType.command,
        "Added Open Stub (Length: $len m)",
        elementsToAdd: [
          OpenStub(
            id: 'open_${DateTime.now().millisecondsSinceEpoch}',
            length: len,
            velocityFactor: 1.0,
          ),
        ],
      );
    }

    // ADD CAPACITOR / INDUCTOR
    if (text.contains("capacitor") || text.contains("cap")) {
      bool series = !text.contains("shunt");
      double val = 1.0; // default 1 pF
      List<double> numbers = _extractAllNumbers(text);
      if (numbers.isNotEmpty) { val = numbers[0]; }

      return NIpResult(
        IntentType.command,
        "Added ${series ? 'Series' : 'Shunt'} Capacitor ($val pF)",
        elementsToAdd: [
          series
              ? SeriesCapacitor(
                  id: 'cap_${DateTime.now().millisecondsSinceEpoch}',
                  capacitance: val,
                )
              : ShuntCapacitor(
                  id: 'scap_${DateTime.now().millisecondsSinceEpoch}',
                  capacitance: val,
                ),
        ],
      );
    }

    if (text.contains("inductor") || text.contains("ind")) {
      bool series = !text.contains("shunt");
      double val = 1.0; // default 1 nH
      List<double> numbers = _extractAllNumbers(text);
      if (numbers.isNotEmpty) { val = numbers[0]; }

      return NIpResult(
        IntentType.command,
        "Added ${series ? 'Series' : 'Shunt'} Inductor ($val nH)",
        elementsToAdd: [
          series
              ? SeriesInductor(
                  id: 'ind_${DateTime.now().millisecondsSinceEpoch}',
                  inductance: val,
                )
              : ShuntInductor(
                  id: 'sind_${DateTime.now().millisecondsSinceEpoch}',
                  inductance: val,
                ),
        ],
      );
    }

    return NIpResult(
      IntentType.unknown,
      "Unknown component. Try 'Add load', 'Add line', 'Add stub'.",
    );
  }

  static List<double> _extractAllNumbers(String text) {
    // Improved regex to handle J-notation like 50+j20
    final regex = RegExp(r"[-+]?[0-9]*\.?[0-9]+([eE][-+]?[0-9]+)?");
    Iterable<Match> matches = regex.allMatches(text.replaceAll('j', ' '));
    return matches.map((m) => double.tryParse(m.group(0)!) ?? 0.0).toList();
  }

  static String generateMatchFeedback(double vswr, double gammaMag) {
    if (vswr <= 1.05) return "Perfect match! VSWR is exceptional.";
    if (vswr <= 1.2) return "Great job! Very strong match.";
    if (vswr <= 1.5) return "Good match! VSWR is under 1.5.";
    return "Match could be better. Keep adjusting!";
  }
}
