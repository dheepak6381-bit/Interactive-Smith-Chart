# SMITH CHART.IO 3.0 — UI, Responsive Layout & Browser Verification Report

**Date:** 2026-12-20  
**Target Build:** `build/web` (`flutter build web --release --dart-define=APP_ENV=emulator`)  
**Emulators:** `demo-smith-chart` (`127.0.0.1:9099` Auth, `127.0.0.1:8080` Firestore, `127.0.0.1:5001` Functions)

## 1. Automated Multi-Viewport Flutter Widget Tests (`test/responsive_ui_test.dart`)

Every screen below was rendered across **`360×800` (Mobile)**, **`768×1024` (Tablet)**, and **`1440×900` (Desktop)** viewports with zero `RenderFlex` or layout overflow errors (`flutter test --reporter expanded`: `38/38` passed):

- `LandingPage`: Responsive navigation bar, Interactive Smith Chart Preview (`Z = R + jX`, presets, `|Γ|`, `VSWR`, `RL`, `P_acc`), guest entry, workspace cards, scientific integrity panel.
- `MatchingStudioPage`: Given parameters, VF / Double-Stub / `Q` sliders, Custom Target `Zin`, Pi/T/Stub/L/λ/4 solutions, Step-by-Step Playback (`Reset`, `Back`, `Play`, `Next`), Trajectory Canvas, and Frequency Response Sweep plot.
- `VnaAnalyzerPage`: Tabbed `S1P Single-Port`, `S2P Two-Port`, and `Frequency Sweep & Compare` views; synthetic two-port loading and `Z`/`Y`/`ABCD` matrix display.
- `LearningCenterPage`: 10 curriculum modules (`Guided` / `Independent`), deterministic RF engine check, quiz verification, and interactive `Plot the Load`, `Predict the Next Movement`, and `Match the Impedance` challenges.
- `FormulaExplorerPage`: Live interactive RF calculator (`R, X, Z0, f, VF`) and 10 formula cards with symbols, units, assumptions, and worked examples.
- `BilingualTutorPage`: English, `தமிழ்`, and Tanglish modes + VSWR answer verification.
- `ClassroomPresenterPage`: Whiteboard-light projector mode with Hide/Reveal toggle and responsive desktop/mobile layout.
- `FacultyDashboard` & `StudentDashboardPage`: Responsive navigation rail (`≥ 720px`) / horizontal chips (`< 720px`), wrapping headers, scrollable Gradebook `DataTable`, and card action buttons.

## 2. Three-Context Isolated Chrome CDP Verification (`demo-smith-chart`)

Executed against the rebuilt release web bundle using isolated Chrome CDP contexts (`--headless=new --user-data-dir=...`):

1. **Homepage (`1440×900` & `360×800`)**: Mounted cleanly (`52` semantic nodes), zero runtime console exceptions, interactive Smith Chart preview and immediate guest access verified.
2. **Smith Chart Studio (`1440×900`, `768×1024`, `360×800`)**: Verified updated `ResultsPanel` contrast tokens, collapsible panels, responsive mobile/tablet `Chart | Parts | Results` tab layout, and clamped onboarding tour tooltip (`lib/ui/onboarding_tour.dart`) that stays inside small viewports (`360×800`).
3. **Matching Studio & VNA S2P (`1440×900`)**: Verified Pi-network `Step 1 / 3` trajectory playback, `-40 dB` physical sweep notch, and `S2P Two-Port` synthetic benchmark load (`Z/Y/ABCD` matrices + Return/Insertion Loss curves).
4. **Bilingual Tutor (`1440×900`)**: Verified clean Unicode Tamil (`தமிழ்`) glyph rendering and Tanglish analytical circuit explanation backed by deterministic RF engine values.
5. **Browser A (Faculty: `faculty@demo.local`)**: Signed into `FacultyDashboard`, created course `EC301 — Transmission Line Theory`, created `Section A`, generated crypto-random invite code `83664E59`, assigned `Exp 10: Single-Stub Impedance Matching`.
6. **Browser B (Student: `student@demo.local`)**: Joined `Section A` via `83664E59`, received `Exp 10`, submitted active circuit, received live marks `95` + written feedback when Faculty published (`REVIEWED`), **and retained both authenticated session (`demo_student_1` via `emulator_web_bootstrap_web.dart`) and published grade `95` after a full `Page.reload()`**.
7. **Browser C (Unauthorized Cross-Institution Student: `outsider@demo.local`, `demo_college_b`)**: Observed zero access to `demo_college_a` courses/classrooms/assignments and received inline rejection (`[firebase_functions/permission-denied] Invitation belongs to a different institution.`) when attempting to redeem Faculty's invite code `83664E59`.
8. **Browser Console Errors**: `facultyContext: []`, `studentContext: []`, `outsiderContext: []`.

## 3. Defects Found & Fixed During Visual & Browser Testing

- **Emulator Auth Session Wiped on Browser Reload (`lib/config/emulator_web_bootstrap_web.dart`, `lib/main.dart`):** In Flutter Web `--release` on `127.0.0.1`, `firebase_auth_web` ran `onWaitInitState()` before `useAuthEmulator()`, firing `accounts:lookup` to live `identitytoolkit.googleapis.com` and clearing `firebaseLocalStorageDb`. Fixed by pre-configuring `window.firebase_auth.initializeAuth` to invoke `connectAuthEmulator` synchronously in `APP_ENV=emulator`.
- **Mobile Onboarding Tooltip Off-Screen Trap (`lib/ui/onboarding_tour.dart`):** Fixed `targetRect.bottom + 16` placing the tour card below a full-height mobile `360×800` Smith Chart; clamped card width and vertical placement safely inside `MediaQuery.size`.
- **Student Join Dialog Error Visibility (`lib/features/student/student_dashboard_page.dart`):** Added inline dialog error display, loading guard, and accurate `'Invitation Code'` label (codes are 8 hex characters).
- **Double-stub `50 Ω` short-circuit bug (`lib/core/rf/matching_solver.dart`):** Fixed zero-length `0.0 λ` stub emission for already-matched loads.
- **`LoginPage` & `ResultsPanel` theme polish (`lib/theme/app_colors.dart`, `lib/results_panel.dart`):** Removed washed-out global input fill override and standardized `ResultsPanel` on semantic light/dark theme tokens.
- **Unicode PDF vector rendering (`lib/core/reporting/pdf_report_builder.dart`, `assets/fonts/Roboto-*.ttf`):** Replaced raster/glyph-broken PDF output with bundled Apache-2.0 Roboto TTF vector PDFs and visually inspected rendered pages at 180 DPI (`circuit_report_pdf_render.png`, `lab_report_pdf_render.png`).
