# SMITH CHART.IO 3.0 — Repository Audit Report

**Audit Date:** 2026-12-19  
**Target Deployment:** `https://smith-chart-90050.web.app/`  
**Repository:** `e:\whatsapp\smith_chart (2)\smith_chart`  

---

## 1. Environment Baseline

| Check | Status | Notes |
|---|---|---|
| Python | **Available** (`Python 3.13.1`) | Available inside sandbox for independent numerical validation. |
| Flutter SDK | **Blocked inside sandbox** | `flutter` is not on the sandbox PATH (`C:\flutter` returned Access Denied inside sandbox). Must be run outside sandbox or with user PATH. |
| Existing Tests | `test/math_test.dart`, `test/textbook_problems_test.dart` | Inspected statically; confirmed unit/convention mismatches documented below. |
| Firebase Rules | **Missing from repository** | No `firestore.rules`, `firestore.indexes.json`, or `functions/` directory present. |

---

## 2. Confirmed Bugs & Numerical Issues

### Critical — Numerical & Scientific Correctness

1. **Artificial `999` / `99` clamping for infinity & singularities** (`lib/state/circuit_state.dart`, `lib/smith_chart_widget.dart`, `lib/results_panel.dart`, `lib/main.dart`)
   - `vswr` returns `999.0` when `|Γ| >= 0.9999` (should be `double.infinity` with explicit ideal-reflection state).
   - `returnLoss` returns `999.0` when `|Γ| < 1e-9` (should be `double.infinity` for perfect match).
   - `mismatchLoss` returns `99.0` when `|Γ| >= 0.9999` (should be `double.infinity` for total reflection).
   - `distanceToVoltageMax` / `distanceToVoltageMin` return a meaningless number (`0.0` / `0.25`) under perfect matching (`|Γ| == 0`) instead of explicitly representing an **undefined** state (`null` / `RfScalar.undefined`).
   - `CircuitState.admittance` divides `1 / inputImpedance` with only `abs() < 1e-9` guard and returns `Complex(double.infinity, 0)`, which propagates `NaN` in downstream displays.
   - `SeriesCapacitor`, `ShuntInductor`, `ShuntCapacitor`, `TransmissionLine`, `ShortStub`, `OpenStub` do not guard against `freq <= 0`, `C <= 0`, `L <= 0`, or zero-impedance/admittance denominators (`zPrev == 0`, `tan(βl) == 0`, `cos(βl) == 0`).

2. **Unit mismatch in `RFSolver` vs `test/textbook_problems_test.dart`**
   - `RFSolver.solveSingleStub` and `RFSolver.solveDoubleStub` return `TransmissionLine`, `ShortStub`, `OpenStub` with **`length` in meters** (`isElectricalLength: false`), yet:
     - `test/textbook_problems_test.dart` lines 23–27 and 44–55 compare `.value` (meters!) directly against textbook values **in wavelengths** (`0.052`, `0.131`, `0.114`, `0.126`, `0.320`, `0.374`).
     - At `f = 1 GHz` (`λ ≈ 0.2998 m`), those tests would fail by a factor of `~3.33×`.

3. **Physical vs Normalized Admittance mismatch in `test/textbook_problems_test.dart`**
   - `CircuitState.admittance` returns **physical admittance in Siemens** (`1 / Z`), so for `ZL = 100 + j50 Ω`, `Y = 0.008 - j0.004 S`.
   - `test/textbook_problems_test.dart` lines 84–86 expect `0.4 - j0.2` (which is **normalized** admittance `y = Z0 / Z = 50 / (100 + j50)`).

4. **Frequency sweep uses constant electrical length by default & combines disconnected bandwidths** (`lib/state/circuit_state.dart`)
   - Elements created in `ComponentsPanel`, `loadExample`, `setMatchingMode`, and `autoSolveCurrentLoad` set `isElectricalLength: true`. During `sweepTrace`, `betaL = 2π * value` stays fixed across all frequencies — making transmission lines and stubs **frequency-independent** instead of preserving physical length!
   - `bandwidthVswr2` tracks only the first `start` and last `end` where `VSWR <= 2.0`, merging disconnected passbands into one bogus bandwidth, with no linear interpolation of threshold crossings and no indication when bandwidth is clipped by the sweep range.
   - `sweepPoints = 50` is coarse and hard-coded in `CircuitState`.

5. **Velocity factor lost on edit, drag, and some constructors** (`lib/state/circuit_state.dart`, `lib/smith_chart_painter.dart`, `lib/ai/rf_solver.dart`)
   - `CircuitState.updateLastElementLength` recreates `TransmissionLine`, `ShortStub`, `OpenStub` **without passing `el.velocityFactor`** (resetting VF to `1.0`) and computes `lambdaMeters = c / frequency` ignoring VF.
   - `SmithChartPainter._drawAllDimensionArcs` computes `lambda = 299792458.0 / frequency` ignoring `element.velocityFactor`.
   - `WaveVisualizer` uses `c = 3e8` instead of `299792458.0` and ignores velocity factor.
   - `TheoryGenerator` uses `c = 3e8` and `3.14159` instead of exact `299792458.0` and `math.pi`.

6. **S1P Touchstone measurement data loss & silent averaging** (`lib/state/circuit_state.dart`, `lib/models/circuit_element.dart`)
   - `LoadElement.toJson()` explicitly skips `s1pData` (lines 139–140), losing all imported VNA measurement data on project save, cloud save, JSON export, and **undo/redo**!
   - `importS1P` overwrites `load.value` and `load.imaginaryValue` with the **arithmetic mean** of resistance and reactance across the entire band, instead of evaluating the measured impedance at the selected design frequency.
   - `importS1P` does not strip inline `!` comments, does not handle duplicate frequencies explicitly, and silently clamps outside-range lookups to the endpoint without warning.

7. **Duplicate & buggy matching solvers** (`CircuitState.autoSolveCurrentLoad`, `RFSolver`, `LocalModelEngine`)
   - Three separate matching paths exist: `CircuitState.autoSolveCurrentLoad` (inline, buggy discriminant `g * (pow(1-g,2) + b*b) / g` which cancels `g` and ignores the true `g(1-g) + b^2`? Actually `t = (b ± sqrt(g((1-g)^2 + b^2)))/(g-1)` — the extra `/ g` removes the `g` factor completely!), `RFSolver.solveSingleStub` (returns meters, drops velocity factor, divides by `bStubNeeded` without zero-check), and `LocalModelEngine.solveForLoad`.
   - `LocalModelEngine.solveForLoad` returns a **misleading zero-length fallback** `[TransmissionLine(0), ShortStub(0)]` when no single-stub solution exists or the load is already matched.
   - No solver validates its returned network by recomputing `Zin` through the main RF engine.

8. **Smith Chart painter & widget issues** (`lib/smith_chart_painter.dart`, `lib/smith_chart_widget.dart`)
   - Sweep trace draws `correctedGamma = (gamma.real, -gamma.imaginary)` and ignores `isAdmittanceView`, whereas the rest of the chart uses `_zToGamma` and `_getPhysicalGamma` which flips sign for admittance view (confusing physical `Γ` with rotated admittance grid).
   - `SchematicWidget` always displays `(e.value * 100).toStringAsFixed(1)}cm` even when `isElectricalLength == true` (so `0.25 λ` renders as `25.0cm`!).
   - `ComponentsPanel._promptTwovalues` initializes `controller2` to `"1.0"` with a comment `// Default VF`, which is misleading when used for `X` (imaginary part of impedance).
   - `ResultsPanel` uses `// ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member` to call `state.notifyListeners()` directly after mutating `bufferElement.value`.
   - `SmithChartPainter` uses a fixed `steps = 60` and does not distinguish `TransmissionLine` with custom `Z0_line` or lossy lines.

9. **AI / Documentation misrepresentation** (`README.md`, `lib/ai/ai_assistant_panel.dart`, `lib/ai/local_model_engine.dart`)
   - `README.md` and `AiAssistantPanel` claim the app runs a *"Local Neural Network / 3-Layer Perceptron (MLP)"* and *"Cloud Inference: Groq (Llama 3) & Google Gemini"*, whereas `LocalModelEngine` simply wraps the analytical `RFSolver` and `AiAssistantPanel` is purely rule-based/offline.
   - `NLPEngine._parseAddCommand` labels capacitor values as `F` when `SeriesCapacitor` expects `pF`, and inductors as `H` when `SeriesInductor` expects `nH`.
   - `NLPEngine` applies `add load` by calling `elements.clear()` directly without pushing an undo snapshot.
   - `NLPEngine` reverse solver checks for `"cm"`/`"m"` but silently treats the number as wavelengths `λ`.

---

## 3. Security & Privacy Risks

1. **Insecure Faculty Authentication Fail-Open** (`lib/state/auth_state.dart` lines 88–112)
   - In `loginFaculty()`, if the Firestore read throws an error or times out, it logs `"Faculty firestore check skipped"` and **still sets `_role = UserRole.faculty`**.
   - If the user document does not exist in Firestore, the client **self-assigns `role: 'faculty'`**!
   - Any authenticated user whose client triggers a Firestore failure or lacks a profile document can access the Faculty Dashboard.

2. **Client-managed roles & missing Firestore rules**
   - No `firestore.rules` file exists in the repo. Deny-by-default rules, custom claims / server-managed role verification, and institution/course isolation must be implemented and tested in staging before production deployment.

3. **Unreliable malpractice logging** (`lib/main.dart` lines 303–340)
   - Browser lifecycle events (`paused`, `inactive`, `hidden`) automatically write to `malpractice_logs` in Firestore without transparent user explanation or proportionality.

4. **Mock analytics presented as real** (`lib/ui/faculty_dashboard.dart` lines 68–105)
   - `_buildAnalyticsChart()` renders hardcoded `mockScores = [65.0, 70.0, 68.0, 75.0, 80.0, 85.0, 82.0]` labeled *"Class Average Score (Last 7 Assessments)"*!

5. **Mandatory Assessment Barrier** (`lib/main.dart` lines 108–117, `lib/utils/app_router.dart` lines 37–39)
   - Students cannot access free learning content or simulation until passing an introductory assessment, and failing locks them into `ExamplesPage` with empty `onBack: () {}` and `onApply: () {}` callbacks.

6. **Web-only `dart:html` coupling** (`lib/utils/file_manager.dart`)
   - Direct `dart:html` import breaks non-web builds (Android/iOS/Windows/Linux/macOS) and prevents running pure Dart tests that transitively import `FileManager`.

---

## 4. Architectural Problems

- `CircuitState` mixes RF math, matching solvers, undo/redo, persistence, theme management, and Touchstone parsing in a single 779-line `ChangeNotifier`.
- `lib/main.dart` is 1,121 lines containing routing, auth gating, exam timer, PDF generation, dialogs, and workspace layout.
- `app_router.dart` exists alongside `MaterialApp(home: ...)` in `main.dart` (redundant navigation architectures).
- No pure Dart `lib/core/rf/` mathematical core independent of Flutter/Firebase/AI.
- Existing strengths to preserve:
  - Clean `CircuitElement` hierarchy and `SmithChartPainter` visual appeal (dark/light + colorblind palettes, interactive zoom/pan, WTG/WTL rim scales).
  - Existing Firebase project configuration (`smith-chart-90050`), `provider`, `pdf`, `printing`, `file_picker`, `flutter_markdown`, `complex`, and `shared_preferences` dependencies.
  - Useful tutorial content (`lib/models/tutorial_data.dart`), wave visualizer concept, and schematic concept.

---

## 5. Prioritized Fix Plan

| Priority | Phase | Scope |
|---|---|---|
| **P0** | Phase 1 | Pure Dart RF engine (`lib/core/rf/`), infinity/singularity handling, exact `c = 299792458.0`, consolidated matching solver with independent `Zin` verification, physical frequency sweeps, disconnected bandwidth detection, velocity factor preservation, S1P Touchstone parser & full persistence, `AuthState` fail-closed security fix, proposed `firestore.rules`. |
| **P1** | Phase 2–3 | Smith Chart Z/Y/combined view clarity, true locus plotting, Matching Studio (manual + auto L/Pi/T/single/double/quarter-wave), Frequency Response Dashboard with CSV export, VNA Analyzer (S1P), seeded Monte Carlo Tolerance Analysis. |
| **P2** | Phase 4–5 | Virtual RF Laboratory (15 experiments + genuine report export), upgraded Wave Visualizer, non-blocking Student Portal, Faculty Portal with real empty states (no mock data) & classroom demo mode. |
| **P3** | Phase 6–7 | Verified offline AI RF Tutor (English & Tamil, deterministic RF engine source of truth), Trust & Verification panel, updated `README.md`, independent Python validation script + fixtures, comprehensive test suite. |
