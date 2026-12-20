# SMITH CHART.IO 3.0 — Phase 3 Review Report

**Date:** 2026-12-19  
**Production Hosting:** `https://smith-chart-90050.web.app/` (**NOT modified / NOT deployed**)

## Features Implemented in Phase 3

1. **Fixed Critical Virtual Laboratory Observation Bug (Priority 1):**
   - Created `lib/features/virtual_lab/lab_session.dart` with immutable `LabObservationSnapshot`, `LabSession`, and persistent `LabSessionRepository` (`SharedPreferences`, survives refresh & navigation).
   - Updated `lib/features/virtual_lab/virtual_lab_page.dart` so **Record Active Circuit** captures the student's **actual modified `CircuitState`** (never hardcoded textbook presets!).
   - Preserves exact `RfValueState` (`finite`, `infinite`, `undefined`, `invalid`) — never substitutes `0` for undefined/infinite metrics.
   - Added experiment-specific metrics (line count, VF, custom Z0, stub count, residual `|Γ|`, sweep passbands, S1P dataset info).
   - Added **Guided vs Independent** mode switch.
   - Added PDF laboratory report and CSV observation export with observation ID, timestamp, engine version, and actual circuit values.

2. **Hardened Firebase Architecture & Rules (Priority 6):**
   - Updated `firebase.json` to reference `firestore.rules`, `firestore.indexes.json`, and local Emulator Suite ports (`auth: 9099`, `firestore: 8080`, `ui: 4000`).
   - Created `firestore.indexes.json`.
   - Upgraded `firestore.rules` to enforce **both institution membership and course-level membership** (`isCourseMember`, `isCourseFaculty`), separated confidential `/answerKeys`, and blocked students from writing `grade`, `facultyFeedback`, or `validatedByBackend`. (**DRAFT — NOT deployed to production.**)

3. **Microstrip Non-Finite Input Validation (Priority 7):**
   - Hardened `MicrostripCalculator.analyze` in `lib/core/rf/microstrip.dart` to reject `NaN`/`Infinity`, zero/negative geometry, and `εr < 1`.

4. **New Automated Tests:**
   - Created `test/lab_session_test.dart` verifying that modifying `CircuitState` changes recorded `LabObservationSnapshot`, short-circuit preserves exact `infinite` VSWR state, JSON round-trip persistence works, and `MicrostripCalculator` validates non-finite/invalid inputs.

## Actual Verification Results

| Command | Result |
|---|---|
| `flutter analyze` | **PASSED** — `No issues found! (ran in 6.3s)` |
| `flutter test --reporter expanded` | **PASSED** — **`22/22` tests passed** |
| `flutter build web --release` | **PASSED** — `√ Built build\web (51.5s)` |

## Remaining Limitations (Not Yet Implemented)

- Classroom-scoped Firestore CRUD replacement for global legacy queries in `faculty_dashboard.dart` and Cloud Functions directory (`functions/`) for backend grading and custom-claim provisioning.
- Firebase Emulator Suite automated rules tests.
- English/Tamil bilingual tutor toggle in `ai_assistant_panel.dart`.
- S2P two-port Touchstone analysis and Pi/T matching networks.
- Visual browser screenshot audit across 360px–1920px viewports.
- Cross-platform replacement of `dart:html` in `lib/utils/file_manager.dart` (Wasm warning persists).

## Readiness Summary

- **Staging Readiness:** Ready for internal staging/emulator testing after deploying `firestore.rules` to an isolated staging project.
- **Production Readiness:** **NOT yet ready for production rollout** until Cloud Functions grading/role provisioning, Emulator security tests, and classroom-scoped `faculty_dashboard.dart` CRUD are completed and reviewed.
