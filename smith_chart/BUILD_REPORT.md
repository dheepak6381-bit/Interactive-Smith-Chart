# SMITH CHART.IO 3.0 — Build & Test Report

**Date:** 2026-12-19  
**Flutter SDK:** `C:\flutter\bin\flutter.bat` — Flutter `3.36.0-0.5.pre` (channel beta), Dart `3.10.0`  
**Python:** `Python 3.13.1`

## Actual Command Results

| Command | Result | Details |
|---|---|---|
| `python validation/validate_rf_engine.py` | **PASSED** (`exit 0`) | Generated `validation/reference_fixtures.json` and `validation/VALIDATION_REPORT.md`. |
| `flutter analyze` | **PASSED** (`exit 0`) | `No issues found! (ran in 8.6s)` after fixing 1 missing `complex` import, 2 unused imports, and 1 `prefer_final_fields` info. |
| `flutter test --reporter expanded` | **PASSED** (`exit 0`) | `00:00 +17: All tests passed!` — includes direct Dart cross-validation against `validation/reference_fixtures.json` (Cases A–J). |
| `flutter build web --release` | **PASSED** (`exit 0`) | `Built build\web (40.7s)`. MaterialIcons tree-shaken 98.7%. |

## Warnings Observed (Non-Blocking for JS Web Release)

- **Wasm dry run:** `lib/utils/file_manager.dart` imports `dart:html`, which is unsupported for WebAssembly (`wasm`) and non-web native builds. Replace with a cross-platform implementation in a future phase before enabling Wasm or claiming native mobile support.
- **Discontinued dependency:** `flutter_markdown 0.7.7+1` reports it is discontinued (replaced by `flutter_markdown_plus`).
- **Textbook test correction:** The old `test/textbook_problems_test.dart` assertion for `ZL = 15 + j10 Ω, Z0 = 50 Ω` expected `d = 0.052 λ` (a misquoted value from a different textbook example). Independent Python Gamma-plane verification confirmed exact analytical shunt-stub branches:
  - Branch 1: `d₁ = 0.044029 λ`, `l₁ = 0.397344 λ`
  - Branch 2: `d₂ = 0.387383 λ`, `l₂ = 0.102656 λ`
  Both branches are now independently verified to match `Z0 = 50 Ω` through `CircuitState`.
