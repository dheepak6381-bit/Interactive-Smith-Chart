# SMITH CHART.IO 3.0

**Akatsuki | RF Excellence** — *Learn. Simulate. Design. Validate. Teach.*

An offline-first, scientifically validated RF & Microwave Engineering, Impedance Matching, VNA Analysis, and Virtual Laboratory platform built with Flutter and a **pure Dart IEEE-754 RF calculation engine**.

- **GitHub Repository:** https://github.com/dheepak6381-bit/Interactive-Smith-Chart
- **GitHub Pages Offline PWA (`APP_ENV=local`):** https://dheepak6381-bit.github.io/Interactive-Smith-Chart/
- **Existing Firebase Classroom Deployment (untouched by offline releases):** https://smith-chart-90050.web.app/

## Verified Architecture & Operating Modes

1. **Offline Personal Workspace (`APP_ENV=local` — default for Web PWA & Android APK):**
   - Launches cleanly with zero internet, zero Firebase dependency, and zero remote CDN fetches (`--no-web-resources-cdn`, bundled `Roboto` + `NotoSansMath` + `NotoSansTamil` fonts, local `canvaskit/`, and `sqlite3.wasm`).
   - Full Smith Chart Studio (pinch/zoom, Z/Y views, WTG/WTL, sweeps), Matching Studio (Single/Double Stub, λ/4, L/Pi/T, custom targets), VNA `.s1p`/`.s2p` Analyzer (S/Z/Y/ABCD), Tolerance Monte Carlo, Microstrip Calculator, 15 Virtual Lab Experiments, Learning Center, Formula Explorer, SQLite project persistence with JSON backup/restore, and native PDF/PNG/CSV/JSON exports.
2. **Connected Classroom / Emulator Workspaces (`APP_ENV=emulator` / `staging`):**
   - Role-scoped Faculty & Student classroom workflows with Firebase Auth, Cloud Firestore, Cloud Functions callables, submission replay, and rubric grading tested separately against `demo-smith-chart`.

## Offline RF AI Tutor (3-Tier Fallback)

Powered by `OfflineRfTutor` (`lib/ai/offline_rf_tutor.dart`) + read-only `CircuitContextSnapshot` + bundled `assets/data/rf_knowledge_base.json`:
- **Mode A (Optional Android ARM64):** User-imported quantized `.gguf` model via `llama_flutter_android` (`llama.cpp`, MIT), strictly grounded in pure Dart RF Engine numbers and guarded by device RAM/header checks.
- **Mode B (Default Web/Mobile Offline):** Bundled full-text/synonym RF Knowledge Base + bilingual explanations (`English`, `தமிழ்`, `Tanglish`) + Pedagogy modes (`Standard`, `Beginner`, `Steps`, `Hint`, `Viva`).
- **Mode C (Deterministic Fallback):** Exact `ReflectionCalculator`, `MatchingSolver`, reverse `d_min` solver, answer tolerance verification, convention mistake analyzer, and honest scope limits (no hallucination).

## Local Build & Verification Commands

```bash
# 1. Independent Python numerical reference suite
python validation/validate_rf_engine.py

# 2. Source check, static analyzer & Flutter test suite (49/49 passing)
python scripts/check_offline_source.py .
flutter pub get
flutter analyze
flutter test --reporter expanded

# 3. Build CDN-free Offline Web PWA
flutter build web --release --dart-define=APP_ENV=local \
  --base-href /Interactive-Smith-Chart/ --no-web-resources-cdn --pwa-strategy=none
python scripts/prepare_offline_web.py build/web

# 4. Build Offline Android Release APKs
flutter build apk --release --dart-define=APP_ENV=local
flutter build apk --release --split-per-abi --dart-define=APP_ENV=local
```

## Reports & Documentation

- [OFFLINE_AI_REPORT.md](OFFLINE_AI_REPORT.md) — 3-tier offline AI architecture, bundled KB coverage, and fallback verification.
- [ANDROID_BUILD_REPORT.md](ANDROID_BUILD_REPORT.md) — Native Android APK builds, SHA-256 digests, signing status, and airplane-mode emulator results.
- [OFFLINE_TEST_REPORT.md](OFFLINE_TEST_REPORT.md) — Complete PWA offline Chrome CDP & Flutter test verification.
- [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) — Third-party library, font, and optional model licenses.
- [CHANGELOG.md](CHANGELOG.md) — Version history for v3.0.0.
- [GITHUB_DEPLOYMENT_REPORT.md](GITHUB_DEPLOYMENT_REPORT.md) — Repository synchronization, Actions workflows, and Pages status.
