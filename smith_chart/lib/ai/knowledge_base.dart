import 'package:smith_chart/ai/rf_knowledge_db.dart';

/// Simple Knowledge Base for RF Concepts
class KnowledgeBase {
  static final Map<String, String> _data = {
    // Definitions
    "vswr":
        "VSWR (Voltage Standing Wave Ratio) measures how efficiently radio-frequency power is transmitted from a power source, through a transmission line, into a load. A value of 1.0 is perfect.",
    "return loss":
        "Return Loss is the ratio of the reflected power to the incident power, measured in dB. Higher magnitude (e.g. 20dB) is better.",
    "gamma":
        "Reflection Coefficient (Γ) represents the ratio of the reflected wave amplitude to the incident wave. |Γ|=0 is perfect match, |Γ|=1 is total reflection.",
    "smith chart":
        "The Smith Chart is a graphical calculator for easier visualization of Complex Impedance, Admittance, and matching problems.",
    "impedance":
        "Impedance (Z) is the opposition to AC current. It has a Resistive (Real) and Reactive (Imaginary) part: Z = R + jX.",
    "admittance":
        "Admittance (Y) is the inverse of Impedance (Y = 1/Z). It consists of Conductance (G) and Susceptance (B): Y = G + jB.",
    
    // Core Usage Guidelines
    "usage":
        "To use this app:\n1. Add a Load.\n2. Add Transmission Lines or Stubs.\n3. Use the Knob to tune values.\n4. Aim for the center (Z=50Ω).",
    "match":
        "To match a load:\n1. Move along the VSWR circle (add T-Line) until you hit the r=1 (or g=1) circle.\n2. Add a reactive element (L/C or Stub) to cancel the reactance.",
    "stub":
        "Stubs are short or open transmission lines used to add pure reactance (susceptance) for matching.",

    // Help
    "help":
        "I can help you with:\n- Definitions ('What is VSWR?','Tell me about maxwell')\n- Commands ('Add load 50', 'Add short stub')\n- Solvers ('Solve this load')\n- Practice ('Give me a practice sum')",
  };

  static String? answer(String query) {
    String q = query.toLowerCase();

    // Fuzzy search in basic guidelines
    for (var key in _data.keys) {
      if (q.contains(key)) return _data[key];
    }
    
    // Fuzzy search in the massive RF database
    for (var key in RFKnowledgeDatabase.qaData.keys) {
      if (q.contains(key)) return RFKnowledgeDatabase.qaData[key];
    }

    if (q.contains("hello") || q.contains("hi")) {
      return "Hello! I am your RF Assistant. Ask me anything about transmission lines, antennas, optical fibers, or electromagnetics, or ask for a 'practice sum'!";
    }

    return null;
  }
}
