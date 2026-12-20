# Changelog — SMITH CHART.IO 3.0

## v3.0.0 — Offline-First RF Platform, GitHub Pages PWA & Native Android Release

### Offline Architecture & Storage
- Removed external cloud generative AI SDK (`google_generative_ai`) and direct network `http` dependency.
- Added clearly separated operating modes (`Offline Personal Workspace`, `Connected Classroom Workspace`, `Emulator Development Workspace`).
- Implemented durable SQLite storage via `LocalDatabaseService` (`sqflite` on Android/iOS, IndexedDB-backed `sqlite3.wasm` on Web via `sqflite_common_ffi_web`, SharedPreferences fallback on headless test hosts) with JSON project backup export and restore.
- Implemented native Android file export and sharing (`lib/utils/file_manager_io.dart`) supporting JSON, `.s1p`/`.s2p` Touchstone datasets, PNG chart captures, vector PDF engineering & lab reports, and CSV tables.

### Offline RF AI Tutor & Local Knowledge Base
- Added bundled `assets/data/rf_knowledge_base.json` covering transmission lines, normalization, reflection/VSWR/RL/ML, open/short/reactive singularities, single/double-stub matching, quarter-wave transformers, L/Pi/T networks, frequency sweeps, microstrip lines, antennas, S1P/S2P VNA conversions, Monte Carlo tolerance, and virtual lab viva guides.
- Implemented `OfflineRfTutor` with a 3-tier automatic fallback chain:
  - **Mode A:** Optional on-device GGUF inference (`llama_flutter_android` on compatible Android ARM64 hardware) + verified pure Dart RF engine.
  - **Mode B:** Local bundled RF knowledge retrieval + multilingual explanations (English, தமிழ், Tanglish) & pedagogy modes.
  - **Mode C:** Deterministic pure Dart RF solver, answer verification, mistake diagnosis, and honest zero-hallucination scope limits.
- Added read-only typed `CircuitContextSnapshot` access so AI questions never silently mutate the active circuit.

### Native Android, Offline PWA & CI/CD
- Aligned Android `MainActivity.kt` package (`akatsuki.com`), `minSdk = 26`, ProGuard keep rules, and optional `key.properties` release keystore signing.
- Added CDN-free PWA Service Worker generation (`scripts/prepare_offline_web.py`) with verified same-origin `OfflineReadyProbe` status checks.
- Added automated GitHub Actions workflows (`.github/workflows/deploy-web.yml`, `.github/workflows/build-android.yml`) for GitHub Pages deployment and APK + SHA-256 checksum artifact builds.
