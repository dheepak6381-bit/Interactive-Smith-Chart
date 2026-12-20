import 'dart:math' as math;
import 'dart:typed_data';
import 'package:complex/complex.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:smith_chart/core/rf/rf_engine.dart';
import 'package:smith_chart/features/virtual_lab/lab_session.dart';
import 'package:smith_chart/models/circuit_element.dart';
import 'package:smith_chart/state/circuit_state.dart';

/// Shared PDF generator for SMITH CHART.IO 3.0 Studio & Virtual RF Laboratory.
///
/// Renders vector Smith Charts, circuit ladder schematics, S11 frequency response
/// curves, governing equations, RF tables, student/faculty metadata, and bundled
/// Apache-2.0 Roboto TrueType Unicode fonts.
class RfReportPdfBuilder {
  RfReportPdfBuilder._();

  static const PdfColor _navy = PdfColor.fromInt(0xFF102A43);
  static const PdfColor _teal = PdfColor.fromInt(0xFF0F766E);
  static const PdfColor _blue = PdfColor.fromInt(0xFF1D4ED8);
  static const PdfColor _amber = PdfColor.fromInt(0xFFB45309);
  static const PdfColor _grid = PdfColor.fromInt(0xFFCBD5E1);
  static const PdfColor _surface = PdfColor.fromInt(0xFFF8FAFC);

  static Future<pw.ThemeData?> _loadUnicodeTheme() async {
    try {
      final regData = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
      final boldData = await rootBundle.load('assets/fonts/Roboto-Bold.ttf');
      return pw.ThemeData.withFont(
        base: pw.Font.ttf(regData),
        bold: pw.Font.ttf(boldData),
      );
    } catch (_) {
      return null;
    }
  }

  /// Normalizes characters missing from Roboto/Type-1 (subscripts ₀₁₂ₗ, ℓ, ∠)
  /// while preserving Γ, Ω, λ, θ, β, π, ∞, −, ≤, ≥, ≈, √, ² cleanly when TTF is loaded.
  static String normalizeText(String input, {required bool hasUnicodeTtf}) {
    var s = input
        .replaceAll('\u2080', '0')
        .replaceAll('\u2081', '1')
        .replaceAll('\u2082', '2')
        .replaceAll('\u2097', 'L')
        .replaceAll('\u2113', 'l')
        .replaceAll('\u2192', '->')
        .replaceAll('\u2220', '<');
    if (!hasUnicodeTtf) {
      s = s
          .replaceAll('•', '|')
          .replaceAll('Γ', 'Gamma')
          .replaceAll('Ω', 'Ohm')
          .replaceAll('λ', 'lambda')
          .replaceAll('θ', 'theta')
          .replaceAll('β', 'beta')
          .replaceAll('π', 'pi')
          .replaceAll('∞', 'Infinity')
          .replaceAll('−', '-')
          .replaceAll('—', '-')
          .replaceAll('≤', '<=')
          .replaceAll('≥', '>=')
          .replaceAll('≈', '~=')
          .replaceAll('√', 'sqrt')
          .replaceAll('²', '^2');
    }
    return s;
  }

  static String _shortElementValue(CircuitElement e) {
    if (e is LoadElement) {
      final sign = e.imaginaryValue >= 0 ? '+' : '-';
      return '${e.value.toStringAsFixed(1)}${sign}j${e.imaginaryValue.abs().toStringAsFixed(1)}';
    }
    return e.value.toStringAsFixed(3);
  }

  /// Vector Smith Chart with normalized r/x grid, trajectory segments, load & input markers.
  static pw.Widget _buildVectorSmithChart({
    required List<Complex?> gammaSteps,
    required String Function(String) t,
    double size = 185,
  }) {
    final pts = <Complex>[];
    for (final g in gammaSteps) {
      if (g != null && g.real.isFinite && g.imaginary.isFinite && g.abs() <= 1.0001) {
        pts.add(g);
      }
    }
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Container(
          width: size,
          height: size,
          decoration: pw.BoxDecoration(
            color: PdfColors.white,
            border: pw.Border.all(color: _grid),
            borderRadius: pw.BorderRadius.circular(6),
          ),
          padding: const pw.EdgeInsets.all(6),
          child: pw.CustomPaint(
            size: PdfPoint(size - 12, size - 12),
            painter: (PdfGraphics canvas, PdfPoint box) {
              final r = math.min(box.x, box.y) * 0.45;
              final cx = box.x / 2;
              final cy = box.y / 2;

              // Outer boundary |Γ| = 1 & real axis
              canvas.saveContext();
              canvas.drawEllipse(cx, cy, r, r);
              canvas.clipPath();

              canvas.setStrokeColor(_grid);
              canvas.setLineWidth(0.5);
              // Constant resistance circles r = 0.5, 1.0, 2.0
              for (final rv in [0.5, 1.0, 2.0]) {
                final cr = r / (1.0 + rv);
                final cpx = cx + r * (rv / (1.0 + rv));
                canvas.drawEllipse(cpx, cy, cr, cr);
                canvas.strokePath();
              }
              // Constant reactance arcs x = ±1.0
              for (final xv in [1.0, -1.0]) {
                final xr = r / xv.abs();
                final xcx = cx + r;
                final xcy = cy + (xv >= 0 ? xr : -xr);
                canvas.drawEllipse(xcx, xcy, xr, xr);
                canvas.strokePath();
              }
              canvas.drawLine(cx - r, cy, cx + r, cy);
              canvas.strokePath();
              canvas.restoreContext();

              canvas.setStrokeColor(_navy);
              canvas.setLineWidth(1.1);
              canvas.drawEllipse(cx, cy, r, r);
              canvas.strokePath();

              // Center Z0 target crosshair
              canvas.setStrokeColor(_grid);
              canvas.setLineWidth(0.6);
              canvas.drawLine(cx - 4, cy, cx + 4, cy);
              canvas.drawLine(cx, cy - 4, cx, cy + 4);
              canvas.strokePath();

              // Trajectory polyline
              if (pts.length >= 2) {
                canvas.setStrokeColor(_teal);
                canvas.setLineWidth(1.6);
                canvas.moveTo(cx + pts.first.real * r, cy + pts.first.imaginary * r);
                for (int i = 1; i < pts.length; i++) {
                  canvas.lineTo(cx + pts[i].real * r, cy + pts[i].imaginary * r);
                }
                canvas.strokePath();
              }
              if (pts.isNotEmpty) {
                // Initial Load marker (Amber)
                canvas.setFillColor(_amber);
                canvas.drawEllipse(cx + pts.first.real * r, cy + pts.first.imaginary * r, 3.2, 3.2);
                canvas.fillPath();
                // Final Input marker (Blue)
                canvas.setFillColor(_blue);
                canvas.drawEllipse(cx + pts.last.real * r, cy + pts.last.imaginary * r, 3.5, 3.5);
                canvas.fillPath();
              }
            },
          ),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          t('Vector Smith Chart: Amber = ZL, Teal = Trajectory, Blue = Zin'),
          style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700),
        ),
      ],
    );
  }

  /// Vector Circuit Ladder Diagram showing Source -> Matching Elements -> Load.
  static pw.Widget _buildVectorSchematic({
    required List<CircuitElement> elements,
    required String Function(String) t,
  }) {
    final stages = elements.reversed.toList(); // Source -> Load left-to-right
    return pw.Wrap(
      children: [
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(
            color: _surface,
            border: pw.Border.all(color: _grid),
            borderRadius: pw.BorderRadius.circular(6),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                t('Circuit Topology Diagram (Source -> Load)'),
                style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: _navy),
              ),
              pw.SizedBox(height: 6),
              pw.Wrap(
                crossAxisAlignment: pw.WrapCrossAlignment.center,
                spacing: 4,
                runSpacing: 6,
                children: [
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                    decoration: pw.BoxDecoration(
                      color: _navy,
                      borderRadius: pw.BorderRadius.circular(4),
                    ),
                    child: pw.Text('SRC', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.white)),
                  ),
                  for (final el in stages) ...[
                    pw.Text('->', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: _teal)),
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      decoration: pw.BoxDecoration(
                        color: el is LoadElement ? _amber : PdfColors.white,
                        border: pw.Border.all(color: el is LoadElement ? _amber : _teal),
                        borderRadius: pw.BorderRadius.circular(4),
                      ),
                      child: pw.Column(
                        mainAxisSize: pw.MainAxisSize.min,
                        children: [
                          pw.Text(
                            t(el is LoadElement ? 'Load ZL' : el.displayName),
                            style: pw.TextStyle(
                              fontSize: 7.5,
                              fontWeight: pw.FontWeight.bold,
                              color: el is LoadElement ? PdfColors.white : _navy,
                            ),
                          ),
                          pw.Text(
                            t('${_shortElementValue(el)} ${el.unit}'),
                            style: pw.TextStyle(
                              fontSize: 7,
                              color: el is LoadElement ? PdfColors.white : PdfColors.grey800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Vector Frequency Response Graph plotting S11 (dB) over 0.5 f0 -> 1.5 f0.
  static pw.Widget _buildVectorSweepPlot({
    required SweepResult sweep,
    required String Function(String) t,
  }) {
    final samples = sweep.samples;
    if (samples.length < 2) {
      return pw.Text('Frequency sweep unavailable.', style: const pw.TextStyle(fontSize: 9));
    }
    const width = 490.0;
    const height = 118.0;
    final pbSummary = sweep.passbands.isEmpty
        ? 'No VSWR <= ${sweep.thresholdVswr.toStringAsFixed(1)} passband in range.'
        : sweep.passbands
            .map((b) => '${UnitConverter.formatFrequency(b.startFreqHz)}..${UnitConverter.formatFrequency(b.endFreqHz)}')
            .join(', ');

    return pw.Wrap(
      children: [
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(
            color: PdfColors.white,
            border: pw.Border.all(color: _grid),
            borderRadius: pw.BorderRadius.circular(6),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    t('Frequency Response: S11 (dB) [${sweep.physicalLengthMode ? "Physical Length Fixed" : "Constant θ"}]'),
                    style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: _navy),
                  ),
                  pw.Text(
                    t('${UnitConverter.formatFrequency(sweep.startFreqHz)} -> ${UnitConverter.formatFrequency(sweep.endFreqHz)}'),
                    style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
                  ),
                ],
              ),
              pw.SizedBox(height: 6),
              pw.CustomPaint(
                size: const PdfPoint(width, height),
                painter: (PdfGraphics canvas, PdfPoint box) {
                  const padL = 28.0;
                  const padR = 8.0;
                  const padT = 8.0;
                  const padB = 14.0;
                  final pwW = box.x - padL - padR;
                  final pwH = box.y - padT - padB;
                  double mapY(double db) {
                    final clamped = db.clamp(-30.0, 0.0);
                    return padB + ((clamped + 30.0) / 30.0) * pwH;
                  }

                  // Grid & -10 dB reference line
                  canvas.setStrokeColor(_grid);
                  canvas.setLineWidth(0.6);
                  canvas.drawRect(padL, padB, pwW, pwH);
                  canvas.strokePath();

                  canvas.setStrokeColor(_amber);
                  canvas.setLineDashPattern([3, 3], 0);
                  canvas.drawLine(padL, mapY(-10.0), padL + pwW, mapY(-10.0));
                  canvas.strokePath();
                  canvas.setLineDashPattern([], 0);

                  // S11 Curve
                  canvas.setStrokeColor(_teal);
                  canvas.setLineWidth(1.5);
                  bool started = false;
                  for (int i = 0; i < samples.length; i++) {
                    final s11 = samples[i].s11Db.value;
                    final db = (s11 == null || s11.isInfinite || s11.isNaN)
                        ? (samples[i].s11Db.isInfinite ? -30.0 : 0.0)
                        : s11;
                    final x = padL + (i / (samples.length - 1)) * pwW;
                    final y = mapY(db);
                    if (!started) {
                      canvas.moveTo(x, y);
                      started = true;
                    } else {
                      canvas.lineTo(x, y);
                    }
                  }
                  canvas.strokePath();
                },
              ),
              pw.SizedBox(height: 3),
              pw.Text(
                t('Vertical scale: -30 dB (bottom) to 0 dB (top), amber dashed = -10 dB (VSWR ≈ 1.92)  |  VSWR <= ${sweep.thresholdVswr.toStringAsFixed(1)}: $pbSummary'),
                style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static Future<Uint8List> buildCircuitReport({
    required CircuitState state,
    Uint8List? chartPngBytes,
    String? studentName,
    String? facultyName,
    String? courseLabel,
    pw.ThemeData? overrideTheme,
    bool? hasUnicodeFontOverride,
  }) async {
    final theme = overrideTheme ?? await _loadUnicodeTheme();
    final hasTtf = hasUnicodeFontOverride ?? (theme != null);
    String t(String s) => normalizeText(s, hasUnicodeTtf: hasTtf);

    final pdf = pw.Document(theme: theme);
    final eval = state.evaluation;
    final ref = eval.reflection;
    final pwr = eval.power;
    final zNorm = eval.normalizedInputImpedance;
    final yPhys = eval.inputAdmittance;
    final yNorm = eval.normalizedInputAdmittance;

    final sweep = FrequencySweepEngine.run(
      elements: state.elementSpecs,
      systemZ0: state.zo,
      startFreqHz: math.max(1e6, state.frequency * 0.5),
      endFreqHz: math.max(2e6, state.frequency * 1.5),
      points: 61,
      physicalLengthMode: state.physicalSweepMode,
      designFrequencyHz: state.frequency,
      thresholdVswr: state.sweepVswrThreshold,
      incidentPowerW: state.incidentPowerW,
    );

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        footer: (pw.Context ctx) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            t('SMITH CHART.IO 3.0  •  Page ${ctx.pageNumber} of ${ctx.pagesCount}'),
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
          ),
        ),
        build: (pw.Context ctx) => [
          pw.Text(
            t('SMITH CHART.IO 3.0 — RF Engineering Report'),
            style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold, color: _navy),
          ),
          pw.Text(
            t('Publisher: Akatsuki | RF Excellence  •  RF Engine v${RfConstants.engineVersion}  •  Generated: ${DateTime.now().toIso8601String()}'),
            style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
          ),
          if (studentName != null || facultyName != null || courseLabel != null) ...[
            pw.SizedBox(height: 6),
            pw.Container(
              padding: const pw.EdgeInsets.all(6),
              decoration: pw.BoxDecoration(
                color: _surface,
                border: pw.Border.all(color: _grid),
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: pw.Text(
                t([
                  if (courseLabel != null) 'Course: $courseLabel',
                  if (facultyName != null) 'Faculty: $facultyName',
                  if (studentName != null) 'Student: $studentName',
                ].join('  •  ')),
                style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: _navy),
              ),
            ),
          ],
          pw.SizedBox(height: 10),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _buildVectorSmithChart(gammaSteps: eval.gammaSteps, t: t, size: 175),
              if (chartPngBytes != null) ...[
                pw.SizedBox(width: 10),
                pw.Expanded(
                  child: pw.Container(
                    padding: const pw.EdgeInsets.all(4),
                    decoration: pw.BoxDecoration(border: pw.Border.all(color: _grid)),
                    child: pw.Image(pw.MemoryImage(chartPngBytes), height: 165, fit: pw.BoxFit.contain),
                  ),
                ),
              ],
            ],
          ),
          pw.SizedBox(height: 10),
          _buildVectorSchematic(elements: state.elements, t: t),
          pw.SizedBox(height: 10),
          pw.Text(
            t('System Configuration: Z0 = ${state.zo.toStringAsFixed(2)} Ω  |  f = ${UnitConverter.formatFrequency(state.frequency)}'),
            style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: _navy),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            t('Governing Equations: z = Z/Z0, Γ = (Z − Z0)/(Z + Z0), VSWR = (1+|Γ|)/(1−|Γ|), RL = −20 log10(|Γ|), λg = c·VF/f'),
            style: const pw.TextStyle(fontSize: 8.5),
          ),
          pw.SizedBox(height: 8),
          pw.TableHelper.fromTextArray(
            context: ctx,
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.5),
            cellStyle: const pw.TextStyle(fontSize: 8.5),
            data: <List<String>>[
              ['RF Metric', 'Computed Value'],
              [t('Input Impedance (Z_in)'), t(eval.inputImpedance.format(decimals: 3, unit: 'Ω'))],
              [t('Normalized Impedance (z = Z/Z0)'), t(zNorm.format(decimals: 4, unit: ''))],
              [t('Physical Admittance (Y = 1/Z)'), t(yPhys.format(decimals: 4, unit: 'S'))],
              [t('Normalized Admittance (y = Z0/Z)'), t(yNorm.format(decimals: 4, unit: ''))],
              [t('Reflection Coefficient (Γ)'), t('${ref.magnitude.format(decimals: 4)} < ${ref.phaseDeg.format(decimals: 2, unit: 'deg')}')],
              [t('VSWR'), t(ref.vswr.format(decimals: 4))],
              [t('Return Loss (RL)'), t(ref.returnLossDb.format(decimals: 3, unit: 'dB'))],
              [t('S11 (dB)'), t(ref.s11Db.format(decimals: 3, unit: 'dB', infinityLabel: '-∞ dB'))],
              [t('Mismatch Loss (ML)'), t(pwr.mismatchLossDb.format(decimals: 3, unit: 'dB'))],
              [t('Accepted Power (1 − |Γ|²)'), t(pwr.acceptedPowerPercent.format(decimals: 2, unit: '%'))],
              [t('Distance to Vmax / Vmin'), t('${ref.distanceToVmaxLambda.format(decimals: 4, unit: 'λ')} / ${ref.distanceToVminLambda.format(decimals: 4, unit: 'λ')}')],
            ],
          ),
          pw.SizedBox(height: 12),
          _buildVectorSweepPlot(sweep: sweep, t: t),
          pw.SizedBox(height: 12),
          pw.Text(
            t('Circuit Elements (${state.elements.length} stage(s), Load -> Source):'),
            style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold, color: _navy),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            context: ctx,
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.5),
            cellStyle: const pw.TextStyle(fontSize: 8.5),
            data: <List<String>>[
              ['#', 'Element', 'Value', 'Unit / Meta'],
              for (int i = 0; i < state.elements.length; i++)
                [
                  '${i + 1}',
                  t(state.elements[i].displayName),
                  state.elements[i] is LoadElement
                      ? '${state.elements[i].value.toStringAsFixed(2)} ${(state.elements[i] as LoadElement).imaginaryValue >= 0 ? "+" : "-"} j${(state.elements[i] as LoadElement).imaginaryValue.abs().toStringAsFixed(2)}'
                      : state.elements[i].value.toStringAsFixed(4),
                  t(state.elements[i].unit),
                ],
            ],
          ),
        ],
      ),
    );

    return pdf.save();
  }

  static Future<Uint8List> buildLabReport({
    required int experimentNumber,
    required String title,
    required String aim,
    required String equations,
    required LabSession session,
    CircuitState? activeState,
    String? studentName,
    String? facultyName,
    String? courseLabel,
    pw.ThemeData? overrideTheme,
    bool? hasUnicodeFontOverride,
  }) async {
    final theme = overrideTheme ?? await _loadUnicodeTheme();
    final hasTtf = hasUnicodeFontOverride ?? (theme != null);
    String t(String s) => normalizeText(s, hasUnicodeTtf: hasTtf);

    final pdf = pw.Document(theme: theme);
    final obs = session.observations;
    final eval = activeState?.evaluation;
    final sweep = activeState == null
        ? null
        : FrequencySweepEngine.run(
            elements: activeState.elementSpecs,
            systemZ0: activeState.zo,
            startFreqHz: math.max(1e6, activeState.frequency * 0.5),
            endFreqHz: math.max(2e6, activeState.frequency * 1.5),
            points: 61,
            physicalLengthMode: activeState.physicalSweepMode,
            designFrequencyHz: activeState.frequency,
            thresholdVswr: activeState.sweepVswrThreshold,
          );

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        footer: (pw.Context ctx) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            t('SMITH CHART.IO 3.0  •  Exp $experimentNumber  •  Page ${ctx.pageNumber} of ${ctx.pagesCount}'),
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
          ),
        ),
        build: (pw.Context ctx) => [
          pw.Text(
            t('SMITH CHART.IO 3.0 — Virtual Laboratory Report'),
            style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold, color: _navy),
          ),
          pw.Text(
            t('Experiment $experimentNumber: $title'),
            style: pw.TextStyle(fontSize: 12.5, fontWeight: pw.FontWeight.bold, color: _teal),
          ),
          pw.Text(
            t('Session: ${session.sessionId}  •  RF Engine v${RfConstants.engineVersion}  •  Generated: ${DateTime.now().toIso8601String()}'),
            style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
          ),
          if (studentName != null || facultyName != null || courseLabel != null) ...[
            pw.SizedBox(height: 6),
            pw.Container(
              padding: const pw.EdgeInsets.all(6),
              decoration: pw.BoxDecoration(
                color: _surface,
                border: pw.Border.all(color: _grid),
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: pw.Text(
                t([
                  if (courseLabel != null) 'Course: $courseLabel',
                  if (facultyName != null) 'Faculty: $facultyName',
                  if (studentName != null) 'Student: $studentName',
                ].join('  •  ')),
                style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: _navy),
              ),
            ),
          ],
          pw.SizedBox(height: 8),
          pw.Text(t('Aim: $aim'), style: const pw.TextStyle(fontSize: 9.5)),
          pw.SizedBox(height: 4),
          pw.Text(
            t('Governing Equations: $equations'),
            style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold),
          ),
          if (activeState != null && eval != null) ...[
            pw.SizedBox(height: 10),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                _buildVectorSmithChart(gammaSteps: eval.gammaSteps, t: t, size: 165),
                pw.SizedBox(width: 10),
                pw.Expanded(child: _buildVectorSchematic(elements: activeState.elements, t: t)),
              ],
            ),
          ],
          if (sweep != null) ...[
            pw.SizedBox(height: 10),
            _buildVectorSweepPlot(sweep: sweep, t: t),
          ],
          pw.SizedBox(height: 10),
          pw.Text(
            t('Recorded Simulator Observations (${obs.length}, captured from live CircuitState):'),
            style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold, color: _navy),
          ),
          pw.SizedBox(height: 6),
          if (obs.isEmpty)
            pw.Text('No observations recorded yet.', style: const pw.TextStyle(fontSize: 9.5))
          else
            pw.TableHelper.fromTextArray(
              context: ctx,
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5),
              cellStyle: const pw.TextStyle(fontSize: 8),
              data: <List<String>>[
                [t('f (MHz)'), t('Load Z'), t('Input Z'), t('Sim |Γ|'), t('Stud |Γ|'), 'Err %', 'Sim VSWR', t('P_acc %')],
                for (final o in obs)
                  [
                    (o.frequencyHz / 1e6).toStringAsFixed(2),
                    t(o.loadImpedanceText),
                    t(o.inputImpedanceText),
                    t(LabObservationSnapshot.formatStored(o.gammaMag, o.gammaMagState)),
                    o.studentGammaMag?.toStringAsFixed(4) ?? '-',
                    o.gammaErrorPct?.toStringAsFixed(2) ?? '-',
                    t(LabObservationSnapshot.formatStored(o.vswr, o.vswrState)),
                    t(LabObservationSnapshot.formatStored(o.acceptedPowerPct, o.acceptedPowerState, decimals: 1)),
                  ],
              ],
            ),
          if (session.conclusionDraft.trim().isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text('Student Conclusion:', style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold)),
            pw.Text(t(session.conclusionDraft.trim()), style: const pw.TextStyle(fontSize: 9.5)),
          ],
        ],
      ),
    );

    return pdf.save();
  }
}
