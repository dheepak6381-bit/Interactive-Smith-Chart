import 'dart:math' as math;
import 'package:complex/complex.dart';
import 'package:flutter/material.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';
import 'package:smith_chart/state/circuit_state.dart';
import 'package:smith_chart/theme/app_colors.dart';
import 'package:smith_chart/utils/file_manager.dart';

class VnaAnalyzerPage extends StatefulWidget {
  final CircuitState state;

  const VnaAnalyzerPage({required this.state, super.key});

  @override
  State<VnaAnalyzerPage> createState() => _VnaAnalyzerPageState();
}

class _VnaAnalyzerPageState extends State<VnaAnalyzerPage> {
  final List<S2PDataset> _s2pDatasets = [];
  int _selectedS2PDatasetIdx = 0;
  int _s2pMarkerIdx = 0;
  String? _statusMessage;

  Future<void> _importS1P() async {
    try {
      final content = await FileManager.uploadS1P();
      if (content != null) {
        widget.state.importS1P(content);
        if (mounted) {
          setState(() => _statusMessage = 'Imported .s1p dataset successfully.');
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Imported .s1p dataset successfully.')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('S1P import failed: $e')),
        );
      }
    }
  }

  Future<void> _importS2P() async {
    try {
      final picked = await FileManager.uploadTouchstone(extensions: const ['s2p']);
      if (picked != null) {
        final ds = S2PParser.parse(picked.content, name: picked.name);
        if (mounted) {
          setState(() {
            _s2pDatasets.add(ds);
            _selectedS2PDatasetIdx = _s2pDatasets.length - 1;
            _s2pMarkerIdx = 0;
            _statusMessage = 'Imported ${ds.name} (${ds.points.length} points).';
          });
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('S2P parse error: $e')),
        );
      }
    }
  }

  void _loadSampleS2P() {
    // Analytical 2-port RC / Pi attenuator / dispersive benchmark touchstone string
    const sample = '''
! Sample Touchstone S2P Benchmark (6 dB Resistive-Reactive Two-Port, Z0 = 50 Ohm)
# GHZ S RI R 50
0.50   0.0200 -0.0400   0.4950 -0.1200   0.4950 -0.1200   0.0200 -0.0400
1.00   0.0500 -0.0800   0.4800 -0.2200   0.4800 -0.2200   0.0500 -0.0800
1.50   0.1000 -0.1200   0.4500 -0.3100   0.4500 -0.3100   0.1000 -0.1200
2.00   0.1600 -0.1600   0.4100 -0.3900   0.4100 -0.3900   0.1600 -0.1600
2.50   0.2200 -0.1900   0.3600 -0.4500   0.3600 -0.4500   0.2200 -0.1900
''';
    final ds = S2PParser.parse(sample, name: 'Sample Two-Port Benchmark');
    setState(() {
      _s2pDatasets.add(ds);
      _selectedS2PDatasetIdx = _s2pDatasets.length - 1;
      _s2pMarkerIdx = 2.clamp(0, ds.points.length - 1);
      _statusMessage = 'Loaded synthetic Sample Two-Port Benchmark (not measured hardware data).';
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.state,
      builder: (context, _) {
        return DefaultTabController(
          length: 3,
          child: Scaffold(
            appBar: AppBar(
              title: const Text(
                'VNA & S1P/S2P',
                overflow: TextOverflow.ellipsis,
              ),
              bottom: const TabBar(
                isScrollable: true,
                indicatorColor: AppTheme.tealPrimaryDark,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white70,
                tabs: [
                  Tab(icon: Icon(Icons.looks_one_outlined), text: 'S1P Single-Port'),
                  Tab(icon: Icon(Icons.looks_two_outlined), text: 'S2P Two-Port'),
                  Tab(icon: Icon(Icons.timeline), text: 'Frequency Sweep & Compare'),
                ],
              ),
              actions: [
                TextButton.icon(
                  onPressed: _importS1P,
                  icon: const Icon(Icons.file_open, color: Colors.white, size: 18),
                  label: const Text('.s1p', style: TextStyle(color: Colors.white)),
                ),
                TextButton.icon(
                  onPressed: _importS2P,
                  icon: const Icon(Icons.upload_file, color: AppTheme.tealPrimaryDark, size: 18),
                  label: const Text('.s2p', style: TextStyle(color: Colors.white)),
                ),
              ],
            ),
            body: Column(
              children: [
                if (_statusMessage != null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    color: AppTheme.surfaceVariant(context),
                    child: Text(
                      _statusMessage!,
                      style: TextStyle(fontSize: 12, color: AppTheme.textSecondary(context)),
                    ),
                  ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _buildS1PTab(context),
                      _buildS2PTab(context),
                      _buildFrequencyCompareTab(context),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildS1PTab(BuildContext context) {
    final ds = widget.state.importedS1P;
    if (ds == null || ds.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.show_chart, size: 64, color: AppTheme.primary(context)),
              const SizedBox(height: 16),
              const Text(
                'No One-Port Touchstone (.s1p) Loaded',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Import a standard RI, MA, or DB .s1p file to inspect S11 Return Loss, VSWR, '
                'non-extrapolating interpolated marker impedances, and Smith Chart trace.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.textSecondary(context)),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _importS1P,
                icon: const Icon(Icons.upload_file),
                label: const Text('Select .s1p File'),
              ),
            ],
          ),
        ),
      );
    }

    S1PPoint bestPoint = ds.points.first;
    for (final p in ds.points) {
      if (p.s11.abs() < bestPoint.s11.abs()) {
        bestPoint = p;
      }
    }
    final activeEval = ds.evaluateAt(widget.state.frequency);
    final resMetrics = ReflectionCalculator.fromGamma(bestPoint.s11);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${ds.name} • ${ds.points.length} pts (${ds.originalFormat}, ${ds.originalFreqUnit}, Z₀=${ds.referenceZ0.toStringAsFixed(1)} Ω)',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        FileManager.downloadJson(ds.toCsv(), '${ds.name}_s1p.csv');
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Exported S1P CSV!')),
                        );
                      },
                      icon: const Icon(Icons.download, size: 16),
                      label: const Text('Export CSV'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Deepest Match: ${(bestPoint.frequencyHz / 1e6).toStringAsFixed(2)} MHz  |  '
                  'RL = ${resMetrics.returnLossDb.format(decimals: 2, unit: "dB")}  |  '
                  'VSWR = ${resMetrics.vswr.format(decimals: 3)}',
                  style: TextStyle(fontSize: 13, color: AppTheme.primary(context)),
                ),
                const SizedBox(height: 4),
                Text(
                  activeEval.isOutOfRange
                      ? 'Active Studio Freq (${(widget.state.frequency / 1e6).toStringAsFixed(2)} MHz): ${activeEval.warning ?? "Outside measured band (extrapolation disabled)"}'
                      : 'Active Marker (${(widget.state.frequency / 1e6).toStringAsFixed(2)} MHz): Z_L = ${activeEval.impedance.isFinite ? "${activeEval.impedance.value!.real.toStringAsFixed(2)} + j${activeEval.impedance.value!.imaginary.toStringAsFixed(2)} Ω" : "Singular"}',
                  style: TextStyle(
                    fontSize: 12,
                    color: activeEval.isOutOfRange
                        ? AppTheme.warning(context)
                        : AppTheme.textSecondary(context),
                  ),
                ),
                if (ds.warnings.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  for (final w in ds.warnings)
                    Text('⚠ $w', style: TextStyle(fontSize: 12, color: AppTheme.warning(context))),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'S1P Return Loss (|S11| dB) vs Frequency',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 180,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _CurveComparisonPainter(
                      primarySeries: [
                        for (final p in ds.points)
                          Offset(
                            p.frequencyHz,
                            p.s11.abs() > 1e-9
                                ? (20.0 * math.log(p.s11.abs()) / math.ln10).clamp(-45.0, 0.0)
                                : -45.0,
                          ),
                      ],
                      primaryLabel: 'S11 (dB)',
                      primaryColor: AppTheme.primary(context),
                      gridColor: AppTheme.border(context),
                      textColor: AppTheme.textMuted(context),
                      minY: -45.0,
                      maxY: 0.0,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: const [
              DataColumn(label: Text('Freq (MHz)')),
              DataColumn(label: Text('Z (Ω)')),
              DataColumn(label: Text('|Γ|')),
              DataColumn(label: Text('Phase (°)')),
              DataColumn(label: Text('RL (dB)')),
              DataColumn(label: Text('VSWR')),
            ],
            rows: ds.points.take(100).map((p) {
              final m = ReflectionCalculator.fromGamma(p.s11);
              final zStr = p.impedance.isFinite
                  ? '${p.impedance.value!.real.toStringAsFixed(2)} ${p.impedance.value!.imaginary >= 0 ? "+" : "-"} j${p.impedance.value!.imaginary.abs().toStringAsFixed(2)}'
                  : (p.impedance.isOpen ? '∞' : '0');
              return DataRow(cells: [
                DataCell(Text((p.frequencyHz / 1e6).toStringAsFixed(2))),
                DataCell(Text(zStr)),
                DataCell(Text(m.magnitude.format(decimals: 4))),
                DataCell(Text(m.phaseDeg.format(decimals: 1))),
                DataCell(Text(m.returnLossDb.format(decimals: 2))),
                DataCell(Text(m.vswr.format(decimals: 2))),
              ]);
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildS2PTab(BuildContext context) {
    if (_s2pDatasets.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.compare_arrows, size: 64, color: AppTheme.primary(context)),
              const SizedBox(height: 16),
              const Text(
                'Two-Port Touchstone (.s2p) Analyzer',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Supports RI, MA, DB formats with standard freq S11 S21 S12 S22 ordering, '
                'S→Z / S→Y / S→ABCD matrix conversion, Return/Insertion Loss, and multi-dataset overlays.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.textSecondary(context)),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: _importS2P,
                    icon: const Icon(Icons.upload_file),
                    label: const Text('Import .s2p File'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _loadSampleS2P,
                    icon: const Icon(Icons.science_outlined),
                    label: const Text('Load Synthetic Benchmark'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    final dsIdx = _selectedS2PDatasetIdx.clamp(0, _s2pDatasets.length - 1);
    final ds = _s2pDatasets[dsIdx];
    final ptIdx = _s2pMarkerIdx.clamp(0, ds.points.length - 1);
    final pt = ds.points[ptIdx];
    final zMat = pt.toZParameters();
    final yMat = pt.toYParameters();
    final abcdMat = pt.toAbcdParameters();

    final secondaryDs = _s2pDatasets.length > 1
        ? _s2pDatasets[(dsIdx + 1) % _s2pDatasets.length]
        : null;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    DropdownButton<int>(
                      value: dsIdx,
                      items: [
                        for (int i = 0; i < _s2pDatasets.length; i++)
                          DropdownMenuItem(
                            value: i,
                            child: Text(_s2pDatasets[i].name),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          setState(() {
                            _selectedS2PDatasetIdx = v;
                            _s2pMarkerIdx = 0;
                          });
                        }
                      },
                    ),
                    OutlinedButton.icon(
                      onPressed: _importS2P,
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Compare .s2p'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        FileManager.downloadJson(ds.toCsv(), '${ds.name}_s2p.csv');
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Exported S2P CSV!')),
                        );
                      },
                      icon: const Icon(Icons.download, size: 16),
                      label: const Text('Export CSV'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Format: ${ds.originalFormat} • Freq Unit: ${ds.originalFreqUnit} • Z₀ = ${ds.referenceZ0.toStringAsFixed(1)} Ω • Ordering: S11 S21 S12 S22',
                  style: TextStyle(fontSize: 12, color: AppTheme.textSecondary(context)),
                ),
                if (ds.warnings.isNotEmpty)
                  for (final w in ds.warnings)
                    Text('⚠ $w', style: TextStyle(fontSize: 12, color: AppTheme.warning(context))),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  secondaryDs == null
                      ? 'Return Loss (−S11 dB, Teal) & Insertion Loss (S21 dB, Blue)'
                      : 'Insertion Loss Comparison: ${ds.name} (Teal) vs ${secondaryDs.name} (Amber)',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 185,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _CurveComparisonPainter(
                      primarySeries: [
                        for (final p in ds.points)
                          Offset(
                            p.frequencyHz,
                            (20.0 * math.log(math.max(1e-9, p.s21Mag)) / math.ln10).clamp(-45.0, 5.0),
                          ),
                      ],
                      secondarySeries: secondaryDs != null
                          ? [
                              for (final p in secondaryDs.points)
                                Offset(
                                  p.frequencyHz,
                                  (20.0 * math.log(math.max(1e-9, p.s21Mag)) / math.ln10).clamp(-45.0, 5.0),
                                ),
                            ]
                          : [
                              for (final p in ds.points)
                                Offset(
                                  p.frequencyHz,
                                  (20.0 * math.log(math.max(1e-9, p.s11Mag)) / math.ln10).clamp(-45.0, 5.0),
                                ),
                            ],
                      primaryLabel: 'S21 (dB)',
                      secondaryLabel: secondaryDs != null ? secondaryDs.name : 'S11 (dB)',
                      primaryColor: AppTheme.primary(context),
                      secondaryColor: secondaryDs != null
                          ? AppTheme.warning(context)
                          : AppTheme.accentBlue(context),
                      gridColor: AppTheme.border(context),
                      textColor: AppTheme.textMuted(context),
                      minY: -45.0,
                      maxY: 5.0,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Marker @ ${(pt.frequencyHz / 1e6).toStringAsFixed(2)} MHz  •  Passivity |S11|²+|S21|² ≤ 1: ${pt.isPassivePort1 ? "Passive" : "Non-Passive (>1)"}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                if (ds.points.length > 1)
                  Slider(
                    value: ptIdx.toDouble(),
                    min: 0,
                    max: (ds.points.length - 1).toDouble(),
                    divisions: ds.points.length - 1,
                    onChanged: (v) => setState(() => _s2pMarkerIdx = v.round()),
                  ),
                Text(
                  'Return Loss: ${pt.returnLossDb.format(decimals: 2, unit: "dB")}  |  Insertion Loss: ${pt.insertionLossDb.format(decimals: 2, unit: "dB")}',
                  style: TextStyle(fontSize: 12, color: AppTheme.primary(context)),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _matrixCard(context, 'S-Parameters (Linear ∠°)', pt.s, isMagPhase: true),
                    _matrixCard(context, 'Z-Parameters (Ω)', zMat),
                    _matrixCard(context, 'Y-Parameters (S)', yMat),
                    _matrixCard(context, 'ABCD Chain Matrix', abcdMat),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _matrixCard(
    BuildContext context,
    String title,
    ComplexMatrix2x2? m, {
    bool isMagPhase = false,
  }) {
    String fmt(Complex c) {
      if (isMagPhase) {
        final deg = ComplexMath.radToDeg(c.argument());
        return '${c.abs().toStringAsFixed(3)} ∠ ${deg.toStringAsFixed(1)}°';
      }
      return '${c.real.toStringAsFixed(3)}${c.imaginary >= 0 ? "+" : "-"}j${c.imaginary.abs().toStringAsFixed(3)}';
    }

    return Container(
      width: 265,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.surfaceVariant(context),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.border(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
          const SizedBox(height: 6),
          if (m == null)
            Text(
              'Singular / Undefined at this frequency',
              style: TextStyle(fontSize: 12, color: AppTheme.warning(context)),
            )
          else
            Text(
              '[1,1] ${fmt(m.m11)}\n'
              '[1,2] ${fmt(m.m12)}\n'
              '[2,1] ${fmt(m.m21)}\n'
              '[2,2] ${fmt(m.m22)}',
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
            ),
        ],
      ),
    );
  }

  Widget _buildFrequencyCompareTab(BuildContext context) {
    final s = widget.state;
    final specs = s.elements
        .map((e) => e.toSpec(fallbackDesignFreqHz: s.frequency))
        .toList();
    final sweep = FrequencySweepEngine.run(
      elements: specs,
      systemZ0: s.zo,
      startFreqHz: s.sweepStartFreq,
      endFreqHz: s.sweepEndFreq,
      points: 101,
      isLogScale: s.isLogSweep,
      physicalLengthMode: s.physicalSweepMode,
      designFrequencyHz: s.frequency,
      thresholdVswr: s.sweepVswrThreshold,
      incidentPowerW: s.incidentPowerW,
    );

    final simSeries = <Offset>[
      for (final pt in sweep.samples)
        Offset(
          pt.frequencyHz,
          pt.s11Db.isFinite
              ? pt.s11Db.value!.clamp(-45.0, 0.0)
              : (pt.s11Db.isInfinite ? -45.0 : 0.0),
        ),
    ];

    final s1p = s.importedS1P;
    List<Offset>? measSeries;
    double? maeDb;
    if (s1p != null && !s1p.isEmpty) {
      measSeries = <Offset>[];
      double sumAbsErr = 0.0;
      int overlapCount = 0;
      for (final p in s1p.points) {
        final s11Db = p.s11.abs() > 1e-9
            ? (20.0 * math.log(p.s11.abs()) / math.ln10).clamp(-45.0, 0.0)
            : -45.0;
        measSeries.add(Offset(p.frequencyHz, s11Db));
      }
      for (final pt in sweep.samples) {
        final eval = s1p.evaluateAt(pt.frequencyHz);
        if (!eval.isOutOfRange && eval.s11 != null && pt.s11Db.isFinite) {
          final measDb = eval.s11!.abs() > 1e-9
              ? 20.0 * math.log(eval.s11!.abs()) / math.ln10
              : -45.0;
          sumAbsErr += (pt.s11Db.value! - measDb).abs();
          overlapCount++;
        }
      }
      if (overlapCount > 0) maeDb = sumAbsErr / overlapCount;
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Active Circuit Sweep: ${(s.sweepStartFreq / 1e6).toStringAsFixed(0)} – ${(s.sweepEndFreq / 1e6).toStringAsFixed(0)} MHz (${s.physicalSweepMode ? "Physical Length Mode" : "Educational Constant-λ Mode"})',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        FileManager.downloadJson(sweep.toCsv(), 'frequency_sweep.csv');
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Exported frequency sweep CSV!')),
                        );
                      },
                      icon: const Icon(Icons.download, size: 16),
                      label: const Text('Export Sweep CSV'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  sweep.passbands.isEmpty
                      ? 'No frequency band satisfies VSWR ≤ ${s.sweepVswrThreshold.toStringAsFixed(2)} inside the current range.'
                      : 'Separate Passbands (VSWR ≤ ${s.sweepVswrThreshold.toStringAsFixed(2)}): '
                          '${sweep.passbands.map((b) => "${(b.startFreqHz / 1e6).toStringAsFixed(1)}–${(b.endFreqHz / 1e6).toStringAsFixed(1)} MHz${b.clippedAtStart || b.clippedAtEnd ? " (range-clipped)" : ""}").join("; ")}',
                  style: TextStyle(fontSize: 12, color: AppTheme.primary(context)),
                ),
                if (maeDb != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Simulation vs Imported S1P Comparison (Overlapping Band): MAE = ${maeDb.toStringAsFixed(2)} dB',
                      style: TextStyle(fontSize: 12, color: AppTheme.accentBlue(context)),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  measSeries == null
                      ? 'Simulated |S11| (dB) Response'
                      : 'Simulated Model (Teal) vs Measured S1P (Amber) — |S11| dB',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 220,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _CurveComparisonPainter(
                      primarySeries: simSeries,
                      secondarySeries: measSeries,
                      primaryLabel: 'Simulated S11',
                      secondaryLabel: 'Measured S1P',
                      primaryColor: AppTheme.primary(context),
                      secondaryColor: AppTheme.warning(context),
                      gridColor: AppTheme.border(context),
                      textColor: AppTheme.textMuted(context),
                      minY: -45.0,
                      maxY: 0.0,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CurveComparisonPainter extends CustomPainter {
  final List<Offset> primarySeries; // dx = freqHz, dy = value
  final List<Offset>? secondarySeries;
  final String primaryLabel;
  final String? secondaryLabel;
  final Color primaryColor;
  final Color? secondaryColor;
  final Color gridColor;
  final Color textColor;
  final double minY;
  final double maxY;

  const _CurveComparisonPainter({
    required this.primarySeries,
    this.secondarySeries,
    required this.primaryLabel,
    this.secondaryLabel,
    required this.primaryColor,
    this.secondaryColor,
    required this.gridColor,
    required this.textColor,
    required this.minY,
    required this.maxY,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final allPts = [...primarySeries, if (secondarySeries != null) ...secondarySeries!];
    if (allPts.isEmpty) return;

    const padL = 38.0;
    const padB = 22.0;
    const padT = 10.0;
    const padR = 12.0;
    final w = math.max(10.0, size.width - padL - padR);
    final h = math.max(10.0, size.height - padT - padB);

    var fMin = allPts.first.dx;
    var fMax = allPts.first.dx;
    for (final p in allPts) {
      if (p.dx < fMin) fMin = p.dx;
      if (p.dx > fMax) fMax = p.dx;
    }
    final fSpan = math.max(1.0, fMax - fMin);
    final ySpan = math.max(1.0, maxY - minY);

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;

    for (int i = 0; i <= 4; i++) {
      final yVal = minY + (ySpan * i / 4.0);
      final y = padT + (1.0 - (yVal - minY) / ySpan) * h;
      canvas.drawLine(Offset(padL, y), Offset(padL + w, y), gridPaint);
      final tp = TextPainter(
        text: TextSpan(
            text: yVal.toStringAsFixed(0),
            style: TextStyle(fontSize: 9, color: textColor)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(2, y - 6));
    }

    // X labels
    for (final frac in [0.0, 0.5, 1.0]) {
      final fHz = fMin + frac * fSpan;
      final x = padL + frac * w;
      final tp = TextPainter(
        text: TextSpan(
            text: '${(fHz / 1e6).toStringAsFixed(0)}M',
            style: TextStyle(fontSize: 9, color: textColor)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset((x - tp.width / 2).clamp(padL, padL + w - tp.width), padT + h + 4));
    }

    void drawSeries(List<Offset> pts, Color color) {
      if (pts.isEmpty) return;
      final path = Path();
      for (int i = 0; i < pts.length; i++) {
        final x = padL + ((pts[i].dx - fMin) / fSpan) * w;
        final y = padT + (1.0 - ((pts[i].dy - minY) / ySpan).clamp(0.0, 1.0)) * h;
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }

    drawSeries(primarySeries, primaryColor);
    if (secondarySeries != null && secondaryColor != null) {
      drawSeries(secondarySeries!, secondaryColor!);
    }
  }

  @override
  bool shouldRepaint(covariant _CurveComparisonPainter oldDelegate) => true;
}
