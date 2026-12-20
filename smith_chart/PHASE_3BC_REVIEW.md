# SMITH CHART.IO 3.0 — Phase 3B / 3C Review Report

**Date:** 2026-12-19  
**Production Hosting:** `https://smith-chart-90050.web.app/` (**NOT modified / NOT deployed**)

## Implemented Features

1. **Classroom-Scoped Domain Models (`lib/data/models/classroom_models.dart`):**
   - `Course`, `Classroom`, `ClassroomInvitation` (expiry + revoke), `LabAssignment`, `AssignmentSubmission` (`draft`/`submitted`/`reviewed`/`returned`, reusing `LabObservationSnapshot` with preserved `RfValueState`), and `ClassroomAnnouncement`.
2. **Authorized Classroom Repository (`lib/data/repositories/classroom_repository.dart`):**
   - Replaces legacy global unscoped Firestore queries with institution- and classroom-scoped access methods.
   - Enforces role & classroom ownership authorization (`AuthorizationException` on unauthorized course creation, assignment creation, cross-classroom submission reads, student self-grading, and expired/revoked invites).
   - Re-evaluates submitted circuits through the pure Dart `NetworkSolver`, accepting **alternative mathematically valid matching networks**.
   - Exports authorized classroom gradebook CSV.
   - Persists locally via `SharedPreferences` for offline/demo workflows and deterministic automated testing.
3. **Replaced Legacy Faculty Dashboard (`lib/ui/faculty_dashboard.dart`):**
   - Removed all legacy global Firestore queries (`users`, `schedule`, `malpractice_logs`, `announcements`, `password_requests`) and all mock statistics.
   - Implemented **Overview**, **Courses**, **Classrooms** (create, generate/revoke invite code, archive), **Assignments** (assign any of the 15 virtual experiments), **Submissions** (engine verification, circuit **Replay** into simulator, rubric evaluation, feedback, publish), **Gradebook** (CSV export), and **Presentation Mode** launcher.
4. **Student Classroom Portal (`lib/features/student/student_dashboard_page.dart`):**
   - Joined classrooms, **Join Classroom with Invitation Code**, assigned experiments (**Launch** into simulator with preset Z0/ZL/f), **Submit Active Circuit** (immutable `LabObservationSnapshot`), and **Published Grades & Feedback**.
   - Wired into `lib/main.dart` alongside `ClassroomRepository` in `MultiProvider`.
5. **Cloud Functions Scaffold (`functions/package.json`, `functions/index.js`):**
   - Draft server-side callable functions: `provisionRole`, `redeemInvitation`, and `publishGrade` (strictly Admin SDK / custom-claim enforced; **NOT deployed**).
   - Automatic server-side numerical grading is explicitly marked pending; manual faculty grading is implemented.

## Actual Verification Results

| Check | Result | Details |
|---|---|---|
| `node --version` | **Available** | `v24.16.0` |
| `firebase --version` | **Blocked by PowerShell execution policy** | `firebase.ps1` blocked by system policy; run `firebase.cmd emulators:start` manually in an allowed shell. |
| `flutter analyze` | **PASSED** (`exit 0`) | `No issues found! (ran in 3.5s)` |
| `flutter test --reporter expanded` | **PASSED** (`exit 0`) | **`23/23` tests passed** (includes full Task 9 end-to-end classroom workflow test in `test/classroom_workflow_test.dart`) |
| `flutter build web --release` | **PASSED** (`exit 0`) | `√ Built build\web (67.3s)` |

## End-to-End Workflow Verified (`test/classroom_workflow_test.dart`)

1. Unauthorized student rejected from creating a course (`AuthorizationException`).
2. Faculty creates *Transmission Line Theory* (`EC301`).
3. Faculty creates classroom `ECE-A` and generates invitation code.
4. Expired invitation rejected (`AuthorizationException`).
5. Student joins with valid code.
6. Faculty assigns *Single-Stub Impedance Matching* (Exp 10, `ZL = 15 + j10 Ω`, `Z0 = 50 Ω`, `1 GHz`).
7. Student solves load using **alternative valid Branch 2** and captures immutable `LabObservationSnapshot`.
8. Student submits actual circuit (`status = submitted`, `gradePublished = false`).
9. Unrelated faculty rejected from reading classroom submissions (`AuthorizationException`).
10. Student rejected from self-grading (`AuthorizationException`).
11. Authorized faculty verifies submitted circuit via `NetworkSolver` (`|Γ| < 1e-5`).
12. Faculty awards `95.0` marks, feedback, and publishes (`status = reviewed`, `gradePublished = true`).
13. Student reads published grade & feedback.
14. Faculty exports gradebook CSV containing student name, marks, and status.
15. Revoked invitation blocks future enrollment (`AuthorizationException`).

## Remaining Limitations & Blockers

- **Firebase Emulator Suite automated security tests:** Not executed inside this session because `firebase.ps1` is blocked by the host PowerShell execution policy and `functions/` dependencies have not been installed (`npm install` in `functions/`). Run locally against emulators with `firebase.cmd` before staging deployment.
- **Firestore live adapter for `ClassroomRepository`:** The current repository runs cleanly offline/local via `SharedPreferences`; wire `FirestoreClassroomRepository` + `functions/` after emulator security tests pass.
- **Visual browser screenshots:** Not captured in this CLI-only verification pass.
- **Deferred features (per task instructions):** S2P analysis, Pi/T networks, and English/Tamil bilingual tutor toggle remain deferred until emulator tests pass.
- **Wasm warning:** `dart:html` in `lib/utils/file_manager.dart` remains a non-blocking warning for JS web builds.

## Staging & Production Readiness

- **Staging Readiness:** Ready for local **Firebase Emulator** and isolated staging testing after installing `functions/` packages and running `firebase.cmd` emulator rules tests.
- **Production Readiness:** **NOT ready for production deployment** until live Firestore adapter + Cloud Functions + Emulator rules tests are executed and explicitly approved.
