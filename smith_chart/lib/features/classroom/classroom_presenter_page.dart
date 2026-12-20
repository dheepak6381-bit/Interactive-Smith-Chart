import 'package:flutter/material.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';
import 'package:smith_chart/smith_chart_widget.dart';
import 'package:smith_chart/state/circuit_state.dart';
import 'package:smith_chart/theme/app_colors.dart';

/// Full-screen whiteboard-friendly Classroom Presentation Mode for faculty.
class ClassroomPresenterPage extends StatefulWidget {
  final CircuitState state;

  const ClassroomPresenterPage({required this.state, super.key});

  @override
  State<ClassroomPresenterPage> createState() => _ClassroomPresenterPageState();
}

class _ClassroomPresenterPageState extends State<ClassroomPresenterPage> {
  bool _revealSolution = false;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.state,
      builder: (context, _) {
        final s = widget.state;
        final eval = s.evaluation;
        final ref = eval.reflection;
        final pwr = eval.power;

        return Theme(
          data: AppTheme.lightTheme(),
          child: Scaffold(
            backgroundColor: Colors.white,
            appBar: AppBar(
              backgroundColor: AppTheme.navyDeep,
              foregroundColor: Colors.white,
              title: const Text(
                'SMITH CHART.IO 3.0 — Projector Mode',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              actions: [
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: () =>
                      setState(() => _revealSolution = !_revealSolution),
                  icon: Icon(_revealSolution
                      ? Icons.visibility_off
                      : Icons.visibility),
                  label: Text(_revealSolution ? 'Hide' : 'Reveal'),
                ),
                IconButton(
                  icon: const Icon(Icons.undo),
                  tooltip: 'Undo',
                  onPressed: s.canUndo ? s.undo : null,
                ),
                IconButton(
                  icon: const Icon(Icons.redo),
                  tooltip: 'Redo',
                  onPressed: s.canRedo ? s.redo : null,
                ),
              ],
            ),
            body: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 820;
                final chartWidget = Padding(
                  padding: const EdgeInsets.all(16),
                  child: SmithChartWidget(
                    trajectory: s.trajectory,
                    elements: s.elements,
                    isAdmittanceView: s.isAdmittanceView,
                    frequency: s.frequency,
                    isTowardsGenerator: s.isTowardsGenerator,
                    matchingMode: s.matchingMode,
                    doubleStubSpacing: s.doubleStubSpacing,
                    sweepTrace: s.isSweepEnabled ? s.sweepTrace : null,
                    isColorblindMode: s.isColorblindMode,
                  ),
                );

                final statsPanel = Container(
                  color: const Color(0xFFF4F7FA),
                  padding: EdgeInsets.all(isWide ? 24 : 16),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'f = ${UnitConverter.formatFrequency(s.frequency)}   |   Z₀ = ${s.zo.toStringAsFixed(1)} Ω',
                          style: TextStyle(
                            fontSize: isWide ? 20 : 17,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.navyDeep,
                          ),
                        ),
                        const Divider(height: 28),
                        if (_revealSolution) ...[
                          _bigStat(
                            'Zin',
                            eval.inputImpedance.format(decimals: 2, unit: 'Ω'),
                            isWide,
                          ),
                          _bigStat(
                            'Γ',
                            ComplexMath.formatPolar(
                              ref.gamma,
                              magDecimals: 3,
                              angleDecimals: 1,
                            ),
                            isWide,
                          ),
                          _bigStat('VSWR', ref.vswr.format(decimals: 3), isWide),
                          _bigStat(
                            'Return Loss',
                            ref.returnLossDb.format(decimals: 2, unit: 'dB'),
                            isWide,
                          ),
                          _bigStat(
                            'Accepted Power',
                            pwr.acceptedPowerPercent
                                .format(decimals: 1, unit: '%'),
                            isWide,
                          ),
                        ] else ...[
                          const Text(
                            'Answer values hidden for classroom discussion.\nTap "Reveal" above when ready.',
                            style: TextStyle(fontSize: 17, color: Colors.black54),
                          ),
                        ],
                      ],
                    ),
                  ),
                );

                if (isWide) {
                  return Row(
                    children: [
                      Expanded(flex: 3, child: chartWidget),
                      Expanded(flex: 2, child: statsPanel),
                    ],
                  );
                }

                return SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(height: 360, child: chartWidget),
                      statsPanel,
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _bigStat(String label, String value, bool isWide) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              color: Colors.black54,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: isWide ? 26 : 21,
              fontFamily: 'monospace',
              fontWeight: FontWeight.bold,
              color: AppTheme.navyDeep,
            ),
          ),
        ],
      ),
    );
  }
}
