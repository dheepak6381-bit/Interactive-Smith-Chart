# SMITH CHART.IO 3.0 — Firebase Integration Report

**Date:** 2026-12-19  
**Production Project:** `smith-chart-90050` (**NOT modified / NOT deployed**)  
**Demo Emulator Project:** `demo-smith-chart`

## Environment Baseline (Verified)

- Flutter: `3.36.0-0.5.pre` / Dart `3.10.0` (`C:\flutter\bin\flutter.bat`)
- Node.js: `v24.16.0`
- npm: `11.6.1`
- Firebase CLI: `15.22.0` (invoked via `firebase.cmd`)
- Java: `24.0.2`

## Architecture Implemented

- **`lib/data/repositories/firestore_classroom_repository.dart`:** Institution- and course-scoped Firestore adapter with real-time streams (`watchCourses`, `watchAssignments`, `watchSubmissions`) and explicit `BackendEnvironment` indicator (`localDemo`, `emulator`, `staging`, `production`, `offline`).
- **`lib/data/repositories/classroom_repository.dart`:** Offline/demo repository retained for guest practice and unit tests.
- **`functions/index.js` & `functions/package.json`:** Node 22 Cloud Functions scaffold (`provisionRole`, `redeemInvitation`, `publishGrade`).
- **`firestore.rules`:** Hardened deny-by-default rules verified **17/17** against Cloud Firestore Emulator `v1.21.0`.
- **`firebase.json`:** Configured with `firestore`, `functions`, and `emulators` (`auth: 9099`, `firestore: 8080`, `functions: 5001`, `ui: 4000`).
- **Privacy improvement:** Removed automatic browser-focus `malpractice_logs` Firestore writes from `lib/main.dart`.
