import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:smith_chart/core/reporting/pdf_report_builder.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';
import 'package:smith_chart/features/virtual_lab/lab_session.dart';
import 'package:smith_chart/models/circuit_element.dart';
import 'package:smith_chart/state/auth_state.dart';
import 'package:smith_chart/state/circuit_state.dart';
import 'package:smith_chart/utils/file_manager.dart';

class LabExperiment {
  final int number;
  final String title;
  final String aim;
  final List<String> objectives;
  final String equations;
  final String procedure;
  final double loadR;
  final double loadX;
  final double z0;
  final double frequencyHz;
  final List<String> vivaQuestions;

  const LabExperiment({
    required this.number,
    required this.title,
    required this.aim,
    this.objectives = const [],
    required this.equations,
    required this.procedure,
    required this.loadR,
    required this.loadX,
    this.z0 = 50.0,
    this.frequencyHz = 1e9,
    this.vivaQuestions = const [],
  });
}

const List<LabExperiment> virtualLabExperiments = [
  LabExperiment(
    number: 1,
    title: 'Introduction to the Smith Chart',
    aim: 'Explore the mapping of the complex impedance plane onto the unit reflection-coefficient circle.',
    objectives: ['Locate matched, short, and open points', 'Interpret constant-r and constant-x circles'],
    equations: 'z = Z/Z₀, Γ = (z − 1)/(z + 1)',
    procedure: 'Load Zₗ = 50 Ω into the simulator, verify Γ = 0 at the center, then record your active circuit observation.',
    loadR: 50,
    loadX: 0,
    vivaQuestions: ['What does the center of the Smith Chart represent?', 'Where are short and open circuits located?'],
  ),
  LabExperiment(
    number: 2,
    title: 'Plotting Normalized Impedance',
    aim: 'Normalize complex loads with respect to Z₀ and verify plotted positions.',
    equations: 'z = R/Z₀ + jX/Z₀',
    procedure: 'Plot Zₗ = 100 + j50 Ω on a 50 Ω chart and confirm z = 2 + j1.',
    loadR: 100,
    loadX: 50,
    vivaQuestions: ['Why do we normalize impedance before plotting?', 'Which half represents inductive loads?'],
  ),
  LabExperiment(
    number: 3,
    title: 'Impedance-to-Admittance Conversion',
    aim: 'Convert impedance Z to physical admittance Y (S) and normalized admittance y.',
    equations: 'Y = 1/Z (S), y = Z₀/Z',
    procedure: 'Toggle Z/Y view for Zₗ = 100 + j50 Ω and verify Y = 0.008 − j0.004 S, y = 0.4 − j0.2.',
    loadR: 100,
    loadX: 50,
    vivaQuestions: ['How are z and y related geometrically on the Smith Chart?'],
  ),
  LabExperiment(
    number: 4,
    title: 'Reflection Coefficient Measurement',
    aim: 'Compute rectangular and polar forms of Γ for real and complex loads.',
    equations: 'Γ = |Γ|∠θ = (Z − Z₀)/(Z + Z₀)',
    procedure: 'Set Zₗ = 60 + j40 Ω, Z₀ = 50 Ω and compare hand-calculated |Γ| ≈ 0.3523 ∠ 55.98°.',
    loadR: 60,
    loadX: 40,
  ),
  LabExperiment(
    number: 5,
    title: 'VSWR and Return-Loss Analysis',
    aim: 'Relate VSWR, return loss, mismatch loss, and reflected power.',
    equations: 'VSWR = (1+|Γ|)/(1−|Γ|), RL = −20 log₁₀|Γ|',
    procedure: 'Test Zₗ = 50, 100, 25, and 0 Ω in the simulator. Record each state separately.',
    loadR: 100,
    loadX: 0,
  ),
  LabExperiment(
    number: 6,
    title: 'Open-Circuit & Short-Circuit Transmission Lines',
    aim: 'Observe purely reactive input impedance of lossless open and shorted lines.',
    equations: 'Z_sc = jZ₀ tan(βl), Z_oc = −jZ₀ cot(βl)',
    procedure: 'Add a short stub in the simulator and vary its length from 0 to 0.5 λ.',
    loadR: 0,
    loadX: 0,
  ),
  LabExperiment(
    number: 7,
    title: 'Input Impedance of Transmission Lines',
    aim: 'Verify quarter-wave inversion and half-wave repetition.',
    equations: 'Zᵢₙ = Z₀(Zₗ + jZ₀ tan βl)/(Z₀ + jZₗ tan βl)',
    procedure: 'Set Zₗ = 100 Ω, add 0.25 λ line (expect 25 Ω), then extend to 0.50 λ (expect 100 Ω).',
    loadR: 100,
    loadX: 0,
  ),
  LabExperiment(
    number: 8,
    title: 'Voltage Standing-Wave Visualization',
    aim: 'Visualize incident, reflected, and resultant voltage waves and standing-wave envelope.',
    equations: '|V(d)| = |V⁺|√(1 + |Γ|² + 2|Γ|cos(θ − 2βd))',
    procedure: 'Open the Standing Wave Simulator and measure distance to Vmax and Vmin.',
    loadR: 100,
    loadX: 0,
  ),
  LabExperiment(
    number: 9,
    title: 'Quarter-Wave Transformer Matching',
    aim: 'Design a λ/4 transformer for a purely resistive load.',
    equations: 'Z_T = √(Z₀·Rₗ), l = λ/4',
    procedure: 'Use Matching Studio to match Rₗ = 100 Ω to Z₀ = 50 Ω with Z_T ≈ 70.71 Ω, then record the matched circuit.',
    loadR: 100,
    loadX: 0,
  ),
  LabExperiment(
    number: 10,
    title: 'Single-Stub Impedance Matching',
    aim: 'Compute and verify both single shunt-stub solution branches.',
    equations: 'y(d) = 1 + jB, y_stub = −jB',
    procedure: 'Apply a single-stub branch in Matching Studio for Zₗ = 15 + j10 Ω and record residual |Γ|.',
    loadR: 15,
    loadX: 10,
  ),
  LabExperiment(
    number: 11,
    title: 'Double-Stub Impedance Matching',
    aim: 'Explore double-stub matching and the forbidden region.',
    equations: 'g_max = 1 / sin²(βd)',
    procedure: 'Load Zₗ = 60 + j80 Ω, d = 0.125 λ, apply a branch, and record your actual circuit.',
    loadR: 60,
    loadX: 80,
  ),
  LabExperiment(
    number: 12,
    title: 'Lumped L-Network Matching',
    aim: 'Synthesize LC L-section matching networks and compare frequency response.',
    equations: 'Series X and Shunt B transformation to Z₀',
    procedure: 'Apply an L-section branch in Matching Studio, enable sweep, and record observations.',
    loadR: 100,
    loadX: 50,
  ),
  LabExperiment(
    number: 13,
    title: 'Frequency Response and Bandwidth',
    aim: 'Measure VSWR ≤ 2 bandwidth using physical-length transmission-line sweeps.',
    equations: 'λ_g = c·VF / f, βl = 2πl / λ_g',
    procedure: 'Enable Sweep in Physical-Length Mode and record passband intervals.',
    loadR: 100,
    loadX: 0,
  ),
  LabExperiment(
    number: 14,
    title: 'Antenna Impedance-Matching Simulation',
    aim: 'Match a representative complex antenna feedpoint impedance at 2.4 GHz.',
    equations: 'Accepted Power Fraction = 1 − |Γ|²',
    procedure: 'Match Zₗ = 73 + j42.5 Ω at 2.4 GHz and record accepted power fraction.',
    loadR: 73,
    loadX: 42.5,
    frequencyHz: 2.4e9,
  ),
  LabExperiment(
    number: 15,
    title: 'Virtual VNA & Measured S11 Analysis',
    aim: 'Import a Touchstone .s1p file, detect resonance, and export CSV results.',
    equations: 'S11(dB) = 20 log₁₀|Γ|, Z = Z₀(1+S11)/(1−S11)',
    procedure: 'Import a .s1p file in VNA Analyzer and record the active resonance measurement.',
    loadR: 50,
    loadX: 0,
  ),
];

class VirtualLabPage extends StatefulWidget {
  final CircuitState state;
  final VoidCallback onOpenStudio;
  final String? studentId;

  const VirtualLabPage({
    required this.state,
    required this.onOpenStudio,
    this.studentId,
    super.key,
  });

  @override
  State<VirtualLabPage> createState() => _VirtualLabPageState();
}

class _VirtualLabPageState extends State<VirtualLabPage> {
  Map<int, LabSession> _sessions = {};
  bool _loading = true;
  bool _guidedMode = true;

  @override
  void initState() {
    super.initState();
    _loadSessions();
  }

  Future<void> _loadSessions() async {
    final loaded = await LabSessionRepository.loadAll();
    if (!mounted) return;
    setState(() {
      _sessions = loaded;
      _loading = false;
    });
  }

  LabSession _sessionFor(int expId) {
    return _sessions.putIfAbsent(
      expId,
      () => LabSession(
        sessionId: 'sess_${expId}_${DateTime.now().millisecondsSinceEpoch}',
        experimentId: expId,
        studentId: widget.studentId,
        guidedMode: _guidedMode,
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<void> _saveSessions() async {
    await LabSessionRepository.saveAll(_sessions);
  }

  void _recordObservationDialog(LabExperiment exp) {
    final studentGammaCtrl = TextEditingController();
    final studentVswrCtrl = TextEditingController();

    // Capture an immutable snapshot of the student's ACTUAL ACTIVE CircuitState!
    final preview = LabObservationSnapshot.fromCircuitState(
      experimentId: exp.number,
      state: widget.state,
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Record Active Circuit — Exp ${exp.number}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Snapshot captured from your active simulator state:',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text('f = ${UnitConverter.formatFrequency(preview.frequencyHz)} | Z₀ = ${preview.z0Ohm.toStringAsFixed(2)} Ω',
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              Text('Z_L = ${preview.loadImpedanceText}', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              Text('Z_in = ${preview.inputImpedanceText}', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              Text('Elements: ${preview.circuitElementsJson.length}', style: const TextStyle(fontSize: 12)),
              Text('Simulator |Γ|: ${LabObservationSnapshot.formatStored(preview.gammaMag, preview.gammaMagState)}',
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              Text('Simulator VSWR: ${LabObservationSnapshot.formatStored(preview.vswr, preview.vswrState)}',
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              Text('Return Loss: ${LabObservationSnapshot.formatStored(preview.returnLossDb, preview.returnLossState, decimals: 2, unit: 'dB')}',
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              if (preview.experimentMetrics.isNotEmpty) ...[
                const SizedBox(height: 6),
                ...preview.experimentMetrics.entries
                    .map((e) => Text('${e.key}: ${e.value}', style: const TextStyle(fontSize: 11))),
              ],
              const Divider(height: 20),
              TextField(
                controller: studentGammaCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Your hand-calculated |Γ| (optional)'),
              ),
              TextField(
                controller: studentVswrCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Your hand-calculated VSWR (optional)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final recorded = LabObservationSnapshot.fromCircuitState(
                experimentId: exp.number,
                state: widget.state,
                studentGammaMag: double.tryParse(studentGammaCtrl.text),
                studentVswr: double.tryParse(studentVswrCtrl.text),
              );
              final sess = _sessionFor(exp.number);
              setState(() {
                _sessions[exp.number] = sess.copyWith(
                  observations: [...sess.observations, recorded],
                  updatedAt: DateTime.now(),
                );
              });
              await _saveSessions();
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save Snapshot'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportLabPdf(LabExperiment exp, LabSession session) async {
    AuthState? auth;
    try {
      auth = Provider.of<AuthState>(context, listen: false);
    } catch (_) {}
    final bytes = await RfReportPdfBuilder.buildLabReport(
      experimentNumber: exp.number,
      title: exp.title,
      aim: exp.aim,
      equations: exp.equations,
      session: session,
      activeState: widget.state,
      studentName: auth != null && auth.isAuthenticated && auth.role == UserRole.student ? auth.userName : null,
      facultyName: auth != null && auth.isFacultyOrAdmin ? auth.userName : null,
      courseLabel: auth?.institutionId,
    );
    FileManager.downloadBytes(bytes, 'lab_exp_${exp.number}_report.pdf', mimeType: 'application/pdf');
  }

  void _exportLabCsv(LabExperiment exp, List<LabObservationSnapshot> obs) {
    final sb = StringBuffer();
    sb.writeln('ObservationId,Timestamp,EngineVersion,Freq_Hz,Z0_Ohm,LoadZ,InputZ,Sim_GammaMag,GammaState,Student_GammaMag,Gamma_ErrorPct,Sim_VSWR,VswrState,Student_VSWR');
    for (final o in obs) {
      sb.writeln(
        '${o.observationId},${o.timestamp.toIso8601String()},${o.engineVersion},${o.frequencyHz},${o.z0Ohm},'
        '"${o.loadImpedanceText}","${o.inputImpedanceText}",${o.gammaMag ?? ''},${o.gammaMagState},'
        '${o.studentGammaMag ?? ''},${o.gammaErrorPct?.toStringAsFixed(3) ?? ''},'
        '${o.vswr ?? ''},${o.vswrState},${o.studentVswr ?? ''}',
      );
    }
    FileManager.downloadBytes(utf8.encode(sb.toString()), 'lab_exp_${exp.number}_observations.csv', mimeType: 'text/csv');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Virtual RF Laboratory (15 Experiments)'),
        actions: [
          Row(
            children: [
              const Text('Guided', style: TextStyle(fontSize: 12)),
              Switch(
                value: _guidedMode,
                onChanged: (v) => setState(() => _guidedMode = v),
              ),
            ],
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: virtualLabExperiments.length,
              itemBuilder: (context, index) {
                final exp = virtualLabExperiments[index];
                final session = _sessions[exp.number];
                final obs = session?.observations ?? const <LabObservationSnapshot>[];
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ExpansionTile(
                    leading: CircleAvatar(
                      backgroundColor: obs.isNotEmpty ? Colors.green.withValues(alpha: 0.2) : null,
                      child: Text('${exp.number}'),
                    ),
                    title: Text(exp.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    subtitle: Text(
                      'Preset: Z₀ = ${exp.z0} Ω | Zₗ = ${exp.loadR} + j${exp.loadX} Ω | ${obs.length} saved observation(s)',
                      style: const TextStyle(fontSize: 11),
                    ),
                    childrenPadding: const EdgeInsets.all(16),
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Aim: ${exp.aim}'),
                            if (_guidedMode) ...[
                              const SizedBox(height: 6),
                              Text('Equations: ${exp.equations}', style: const TextStyle(fontFamily: 'monospace')),
                              const SizedBox(height: 6),
                              Text('Guided Procedure: ${exp.procedure}'),
                            ] else ...[
                              const SizedBox(height: 6),
                              const Text(
                                'Independent Mode: Design and verify your circuit in the simulator, then capture your observation.',
                                style: TextStyle(fontStyle: FontStyle.italic, fontSize: 12),
                              ),
                            ],
                            if (exp.vivaQuestions.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              const Text('Viva Questions:', style: TextStyle(fontWeight: FontWeight.bold)),
                              ...exp.vivaQuestions.map((q) => Text('• $q')),
                            ],
                            if (obs.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              const Text('Saved Observations (from actual active CircuitState):',
                                  style: TextStyle(fontWeight: FontWeight.bold)),
                              ...obs.map((o) => Text(
                                    '• ${UnitConverter.formatFrequency(o.frequencyHz)} | Z_in=${o.inputImpedanceText} | '
                                    '|Γ|=${LabObservationSnapshot.formatStored(o.gammaMag, o.gammaMagState)} | '
                                    'VSWR=${LabObservationSnapshot.formatStored(o.vswr, o.vswrState)}'
                                    '${o.gammaErrorPct != null ? " | err=${o.gammaErrorPct!.toStringAsFixed(2)}%" : ""}',
                                    style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
                                  )),
                            ],
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                ElevatedButton.icon(
                                  onPressed: () {
                                    widget.state.updateFrequency(exp.frequencyHz);
                                    widget.state.loadLabQuestion(exp.z0, [
                                      LoadElement(value: exp.loadR, imaginaryValue: exp.loadX),
                                    ]);
                                    widget.onOpenStudio();
                                  },
                                  icon: const Icon(Icons.science),
                                  label: const Text('Load Preset in Simulator'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _recordObservationDialog(exp),
                                  icon: const Icon(Icons.add_chart),
                                  label: const Text('Record Active Circuit'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _exportLabPdf(exp, _sessionFor(exp.number)),
                                  icon: const Icon(Icons.picture_as_pdf),
                                  label: const Text('Export PDF Report'),
                                ),
                                if (obs.isNotEmpty)
                                  OutlinedButton.icon(
                                    onPressed: () => _exportLabCsv(exp, obs),
                                    icon: const Icon(Icons.download),
                                    label: const Text('Export CSV'),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
