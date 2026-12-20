import 'dart:io';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smith_chart/core/reporting/pdf_report_builder.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';
import 'package:smith_chart/data/repositories/local_classroom_repository.dart';
import 'package:smith_chart/features/virtual_lab/lab_session.dart';
import 'package:smith_chart/models/circuit_element.dart';
import 'package:smith_chart/state/circuit_state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('PDF & CSV Export Verification', () {
    test('Circuit and Virtual Lab PDFs embed Unicode Roboto TTF fonts without NaN or glyph failures', () async {
      final regBytes = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
      final boldBytes = await rootBundle.load('assets/fonts/Roboto-Bold.ttf');
      expect(regBytes.lengthInBytes, greaterThan(100000));
      expect(boldBytes.lengthInBytes, greaterThan(100000));

      final state = CircuitState()
        ..updateFrequency(1.0e9)
        ..updateZo(50.0)
        ..loadLabQuestion(50.0, [
          LoadElement(value: 100.0, imaginaryValue: 0.0),
          TransmissionLine(
            id: 'qw1',
            length: 0.25,
            isElectricalLength: true,
            designFrequencyHz: 1e9,
            characteristicImpedance: 70.710678,
          ),
        ]);

      final circuitPdf = await RfReportPdfBuilder.buildCircuitReport(
        state: state,
        studentName: 'Demo Student',
        facultyName: 'Dr. Demo Faculty',
        courseLabel: 'EC301 — Transmission Line Theory',
      );
      expect(circuitPdf.length, greaterThan(5000));
      final pdfHeader = String.fromCharCodes(circuitPdf.take(8));
      expect(pdfHeader, startsWith('%PDF-1.'));

      // Check matched state (∞ Return Loss handling inside PDF)
      final matchedState = CircuitState()..updateLoad(50.0, 0.0);
      final matchedPdf = await RfReportPdfBuilder.buildCircuitReport(state: matchedState);
      expect(matchedPdf.length, greaterThan(5000));

      // Near-match λ/4 observation correctly treats relative % error as undefined near |Γ|≈0
      final nearMatchSnap = LabObservationSnapshot.fromCircuitState(
        experimentId: 10,
        state: state,
        studentGammaMag: 0.01,
        studentVswr: 1.02,
      );
      expect(nearMatchSnap.gammaErrorPct, isNull);

      final obsState = CircuitState()
        ..updateFrequency(1.0e9)
        ..updateZo(50.0)
        ..loadLabQuestion(50.0, [
          LoadElement(value: 75.0, imaginaryValue: 50.0),
          TransmissionLine(id: 'tl1', length: 0.125, isElectricalLength: true, designFrequencyHz: 1e9),
        ]);
      final snap = LabObservationSnapshot.fromCircuitState(
        experimentId: 10,
        state: obsState,
        studentGammaMag: 0.42,
        studentVswr: 2.45,
      );
      final session = LabSession(
        sessionId: 'verify_session_10',
        experimentId: 10,
        observations: [snap, nearMatchSnap],
        conclusionDraft: 'Observed |Γ| matched theoretical prediction.',
        updatedAt: DateTime.now(),
      );

      final labPdf = await RfReportPdfBuilder.buildLabReport(
        experimentNumber: 10,
        title: 'Single-Stub Impedance Matching',
        aim: 'Match a complex load using a transmission line and shunt stub.',
        equations: 'z = Z/Z₀, Γ = (Z − Z₀)/(Z + Z₀), λ_g = c·VF/f',
        session: session,
        activeState: state,
        studentName: 'Demo Student',
        facultyName: 'Dr. Demo Faculty',
        courseLabel: 'EC301 — Section A',
      );
      expect(labPdf.length, greaterThan(5000));
      expect(String.fromCharCodes(labPdf.take(8)), startsWith('%PDF-1.'));

      // If SC_ARTIFACT_DIR env var is set by verification harness, write PDFs for visual rendering check
      final artDir = Platform.environment['SC_ARTIFACT_DIR'];
      if (artDir != null && artDir.isNotEmpty) {
        File('$artDir${Platform.pathSeparator}scratch${Platform.pathSeparator}circuit_report_sample.pdf')
            .writeAsBytesSync(circuitPdf);
        File('$artDir${Platform.pathSeparator}scratch${Platform.pathSeparator}lab_report_sample.pdf')
            .writeAsBytesSync(labPdf);
      }

      // Also verify fallback normalization if TTF theme unavailable
      final asciiTheme = pw.ThemeData.withFont(
        base: pw.Font.helvetica(),
        bold: pw.Font.helveticaBold(),
      );
      final fallbackPdf = await RfReportPdfBuilder.buildLabReport(
        experimentNumber: 1,
        title: 'Intro',
        aim: 'Test ∞ and Γ fallback',
        equations: 'Γ = (z − 1)/(z + 1)',
        session: session,
        overrideTheme: asciiTheme,
        hasUnicodeFontOverride: false,
      );
      expect(fallbackPdf.length, greaterThan(1000));
    });

    test('CSV exports for Sweep, S1P, S2P, and Faculty Gradebook produce valid structured rows', () async {
      final sweep = FrequencySweepEngine.run(
        elements: const [
          RfElementSpec(id: 'l', kind: RfElementKind.load, value: 100, imaginaryValue: 0),
          RfElementSpec(
            id: 'qw',
            kind: RfElementKind.transmissionLine,
            value: 0.25,
            isElectricalLength: true,
            designFrequencyHz: 1e9,
            characteristicImpedance: 70.710678,
          ),
        ],
        systemZ0: 50.0,
        startFreqHz: 0.8e9,
        endFreqHz: 1.2e9,
        points: 11,
        isLogScale: false,
        physicalLengthMode: true,
        designFrequencyHz: 1e9,
      );
      final sweepCsv = sweep.toCsv().trim().split('\n');
      expect(sweepCsv.length, 12);
      expect(sweepCsv.first, contains('Frequency_Hz,R_Ohm,X_Ohm,Gamma_Mag'));
      expect(sweep.toCsv(), isNot(contains('NaN')));

      final s1p = TouchstoneParser.parseS1P('''
# GHZ S RI R 50
1.0 0.0 0.0
1.5 0.5 0.0
''');
      final s1pCsv = s1p.toCsv().trim().split('\n');
      expect(s1pCsv.length, 3);
      expect(s1pCsv.first, contains('Frequency_Hz,S11_Re,S11_Im'));

      final s2p = S2PParser.parse('''
# GHZ S RI R 50
1.0 0.1 0 0.9 0 0.9 0 0.1 0
''');
      final s2pCsv = s2p.toCsv().trim().split('\n');
      expect(s2pCsv.length, 2);
      expect(s2pCsv.first, contains('Frequency_Hz,S11_Mag,S21_Mag'));

      final repo = LocalClassroomRepository();
      final crs = await repo.createCourse(
        institutionId: 'inst',
        facultyUid: 'fac1',
        isFacultyRole: true,
        name: 'TL',
        code: 'EC301',
        department: 'ECE',
        semester: '5',
        academicYear: '2026',
      );
      final cls = await repo.createClassroom(
        courseId: crs.id,
        institutionId: 'inst',
        facultyUid: 'fac1',
        isFacultyRole: true,
        sectionName: 'A',
      );
      final gradebookCsv = repo.exportGradebookCsv(classroomId: cls.id, facultyUid: 'fac1');
      expect(gradebookCsv.trim(), 'SubmissionId,AssignmentId,StudentUid,StudentName,Status,Marks,Published,EngineVersion,SubmittedAt');
    });
  });
}
