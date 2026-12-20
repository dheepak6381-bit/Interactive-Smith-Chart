# SMITH CHART.IO 3.0 — Deployment Checklist

> **STOP GATE:** Do NOT deploy Firestore rules, Cloud Functions, or production hosting (`https://smith-chart-90050.web.app/`) without explicit review and approval.

## Verified Technical Release Candidate Baselines

- [x] **Source Checkpoint & Release Hygiene:** Initial commit checkpoint on `main`, cleaned debug logs & caches, hardened `.gitignore`
- [x] **Python Scientific Reference Cross-Check:** `python validation/validate_rf_engine.py` — **PASSED** (`exit 0`, including Cases A–J, Pi/T, Custom Target, S2P `Z/Y/ABCD`, VF Sweep, FR-4 Microstrip, and documented limitations)
- [x] **Static Analysis:** `C:\flutter\bin\flutter.bat analyze` — **0 issues**
- [x] **Flutter Unit, Export, Staging Isolation & Responsive UI Suite:** `C:\flutter\bin\flutter.bat test --reporter expanded` — **42 / 42 passed**
- [x] **PDF & CSV Export Visual Inspection:** 180 DPI page inspection of vector Smith Chart, Circuit Topology diagram, S11 Frequency Sweep plot, observation/metric tables, and multi-page footers (`circuit_report_sample_p1.png`, `_p2.png`, `lab_report_sample_p1.png`)
- [x] **Emulator Web Release Build:** `C:\flutter\bin\flutter.bat build web --release --dart-define=APP_ENV=emulator` — **PASSED** (`Wasm dry run succeeded`)
- [x] **Hardened Security Rules & Live HTTP Callables (`demo-smith-chart`):** `node --test --test-concurrency=1 emulator_tests/firestore_security.test.js emulator_tests/callable_integration.test.js emulator_tests/https_callable_transport.test.js` — **28 / 28 passed**
- [x] **Three-Context Chrome CDP Browser Acceptance (`demo-smith-chart`):** Verified Guest/Studio/PiT/VNA-S2P/Bilingual Tutor, Faculty -> Student live sync & reload persistence, Cross-institution Outsider denial, and `360/768/1440` layouts with `exceptions: []`

## Required From Owner Prior to Production

- [ ] Provision isolated **staging** Firebase project via [STAGING_AND_PRODUCTION_DEPLOYMENT_PLAN.md](file:///e%3A/whatsapp/smith_chart%20%282%29/smith_chart/STAGING_AND_PRODUCTION_DEPLOYMENT_PLAN.md) & approve Blaze billing/budget alerts
- [ ] Execute remote `APP_ENV=staging` multi-device verification checklist
- [ ] Export pre-deployment Firestore backup of `smith-chart-90050` (`gcloud firestore export`) and grant explicit approval to deploy
- [ ] Execute college pilot cohort onboarding & post-deploy production smoke verification
