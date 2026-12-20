# SMITH CHART.IO 3.0 — Offline AI Architecture & Verification Report

**Publisher:** Akatsuki | RF Excellence  
**Tagline:** Learn. Simulate. Design. Validate. Teach.  
**Pure Dart RF Engine Version:** `3.0.0`

## 1. Zero-Cloud AI Architecture

All mandatory dependencies on cloud GenAI SDKs (`google_generative_ai`) and external model/font endpoints were removed:
- **Bundled Knowledge Base (`assets/data/rf_knowledge_base.json`):** Original, peer-checked educational corpus covering Smith Charts, impedance/admittance normalization, reflection coefficient, VSWR, return loss, mismatch loss, open/short/reactive singularities, transmission line transformations (lossless & lossy, WTG/WTL), standing waves (`d_max`, `d_min`), single-stub matching, double-stub matching & forbidden region, quarter-wave transformers, L/Pi/T matching comparisons, broadband frequency sweeps, microstrip Hammerstad-Jensen lines, antenna matching (explicitly distinguishing accepted power `1 - |Γ|²` from radiation efficiency), S1P/S2P Touchstone VNA & S/Z/Y/ABCD matrix conversions, Monte Carlo yield, and virtual laboratory viva preparation.
- **Full-Text & Synonym Retrieval (`lib/ai/rf_knowledge_loader.dart`):** Word-boundary scoring with stop-word suppression, synonym expansion, multilingual Tamil (`தமிழ்`) and Tanglish keywords, formula citations, assumptions, and worked numerical examples.
- **Read-Only Typed Circuit Access (`lib/ai/circuit_context_snapshot.dart`):** Exposes immutable `CircuitState` metrics (`frequencyHz`, `z0Ohm`, `loadImpedance`, `inputImpedance`, `gamma`, `vswr`, `returnLossDb`, `s11Db`, `acceptedPowerPercent`, element chain, S1P dataset status, `isExamMode`) to the tutor. Asking conceptual or analytical questions never mutates the active circuit without explicit user confirmation (`requiresUserConfirmationForCircuitEdit`).

## 2. Three-Tier Automatic Execution Chain

Implemented in `lib/ai/offline_rf_tutor.dart` and surfaced explicitly in both `AiAssistantPanel` and `BilingualTutorPage`:

| Tier | Badge Label | Mechanism | When Active |
|---|---|---|---|
| **Tier 1 (Mode A)** | `Mode A: On-Device GGUF + RF Engine` | `llama_flutter_android` (`llama.cpp`) on compatible ARM64 Android devices (`≥ 1024 MB` free RAM, valid GGUF header check) strictly grounded by verbatim pure Dart RF numbers | Android ARM64 hardware + user-imported `.gguf` model loaded |
| **Tier 2 (Mode B)** | `Mode B: Local RF Knowledge + Engine` | Bundled JSON retrieval + multilingual formatter (`English`, `தமிழ்`, `Tanglish`) + pedagogy modes (`Standard`, `Beginner`, `Advanced`, `Step-by-Step`, `Hint`, `Viva`) | Default web/desktop/Android offline mode; fallback if Mode A is unavailable or fails |
| **Tier 3 (Mode C)** | `Mode C: Deterministic RF Solver` | Pure Dart `ReflectionCalculator`, `PowerCalculator`, `MatchingSolver`, reverse `d_min` solver, answer tolerance checker, sign-convention mistake analyzer, and honest scope disclaimer | Pure numerical queries, answer verification, mistake diagnosis, or off-domain queries |

## 3. Optional On-Device GGUF Model Support & Limitations

- Base APK **never** bundles multi-hundred-MB LLM weights (`~270–800 MB`), avoiding bloat and GitHub artifact limits.
- Users on compatible Android ARM64 devices (`API 26+`) can inspect Vulkan GPU support + free RAM cleanly inside the Tutor settings modal (`Icons.memory`) and import local open-weight `.gguf` files (e.g., Apache-2.0 `Qwen2.5-0.5B-Instruct Q4_K_M` or `SmolLM2-360M-Instruct Q4_K_M`).
- **Honest Scope Disclosure:** Web PWA runs Mode B + Mode C cleanly without native `llama.cpp`; ARM64 GGUF token inference requires compatible ARM64 Android physical hardware and an imported `.gguf` model file. Off-domain queries outside RF engineering are honestly declined rather than hallucinated.

## 4. Verified Test Coverage (`test/offline_ai_and_storage_test.dart`)

- Verified loading `assets/data/rf_knowledge_base.json` (`>= 12` structured topics).
- Verified all 15 benchmark student queries (conceptual definitions, deterministic Γ/VSWR/RL calculations, single-stub synthesis without unsolicited circuit mutation, Pi vs T comparison, WTG rotation, active circuit analysis, S2P explanation, viva Q&A, Tamil localization, answer verification, negative Return Loss vs S11 sign mistake detection, experiment recommendation, and honest out-of-scope refusal).
- Verified Mode A -> Mode B automatic fallback via `_MockWorkingLlmBackend`.
- Verified Exam Mode policy block when `isExamMode == true`.
