# Third-Party Libraries & Optional Model License Notices

## Application License
SMITH CHART.IO 3.0 — Published by **Akatsuki | RF Excellence**.

## Core Runtime & Scientific Libraries
- **Flutter SDK & Dart** — BSD-3-Clause License
- **complex** (`^0.8.0`) — MIT / BSD-compatible Dart complex arithmetic library
- **provider**, **shared_preferences**, **path_provider**, **path**, **go_router** — BSD-3-Clause License
- **sqflite**, **sqflite_common_ffi_web**, **sqlite3** — MIT / BSD-3-Clause (SQLite Public Domain)
- **file_picker**, **share_plus**, **pdf**, **printing**, **flutter_markdown**, **flutter_animate** — MIT / Apache-2.0 / BSD-3-Clause
- **Firebase Client SDKs** (`firebase_core`, `firebase_auth`, `cloud_firestore`, `cloud_functions`) — Apache-2.0 (only initialized when built for connected/emulator classroom builds; skipped in `APP_ENV=local`)
- **Roboto Regular & Bold TTF fonts** (`assets/fonts/`) — Apache License 2.0
- **NotoSansMath & NotoSansTamil Regular TTF fonts** (`assets/fonts/`) — SIL Open Font License 1.1 (bundled locally so math symbols and Tamil script render cleanly without contacting remote CDNs)

## Optional On-Device AI Inference Runtime (Android Only)
- **llama_flutter_android** (`^0.2.6`) + **llama.cpp** — MIT License
- **Optional User-Imported Quantized Weights (`.gguf`, not bundled in APK/repo):**
  - Compatible Apache-2.0 models (such as `Qwen2.5-0.5B-Instruct Q4_K_M` or `SmolLM2-360M-Instruct Q4_K_M`) retain their upstream open-weight Apache-2.0 license terms.
  - On-device inference is strictly optional; all mathematical evaluations use the deterministic Pure Dart RF Engine v3.0.0.
