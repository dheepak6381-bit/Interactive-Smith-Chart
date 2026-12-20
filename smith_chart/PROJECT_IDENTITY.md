# SMITH CHART.IO 3.0 — Platform Identity & Core Vision

**Branding:** SMITH CHART.IO  
**Publisher:** Akatsuki | RF Excellence  
**Tagline:** Learn. Simulate. Design. Validate. Teach.  
**Description:** Intelligent RF Engineering and Virtual Laboratory Platform

---

## 1. Accurate Platform Capabilities

- **Deterministic Analytical RF Engine (`lib/core/rf/`):** Pure Dart IEEE double-precision core (`c = 299,792,458 m/s`) covering impedance, admittance (`Y` in Siemens vs normalized `y`), reflection coefficient, VSWR, return loss, mismatch loss, accepted power fraction (`1 − |Γ|²`), lossless/lossy transmission lines, stubs, frequency sweeps, Touchstone `.s1p` parsing, microstrip quasi-TEM calculations, and reproducible seeded Monte Carlo tolerance analysis.
- **Interactive Smith Chart Studio:** Real-time plotting, Z/Y toggle, WTG/WTL scales, zoom/pan, drag-to-adjust loads, frequency sweep overlay, undo/redo, PNG/PDF/JSON exports, and Trust & Verification panel.
- **Matching Network Design Studio:** Analytical synthesis for single short/open stub, double stub (with forbidden-region detection), quarter-wave transformer, and L-section networks — every candidate independently re-evaluated via `NetworkSolver`.
- **Virtual RF Laboratory:** 15 structured experiments capturing immutable snapshots of the student's actual active `CircuitState`, with Guided/Independent modes, local persistence, CSV/PDF reports.
- **Offline Rule-Based Analytical Tutor:** Uses the deterministic RF engine for all numerical outputs. **Does not use a trained MLP or neural network.**
- **Classroom Workflows:** Classroom-scoped Student & Faculty portals with real empty states, invitation codes, submissions, circuit replay, manual grading, and CSV gradebook export.

## 2. Corrections From Earlier Documentation

Earlier documentation referenced a *"3-layer MLP neural network trained on 10,000+ samples"* and a *"mandatory proficiency assessment gateway."* Those descriptions have been removed because:
- `LocalModelEngine` wraps the exact analytical `MatchingSolver` (not a neural network).
- Free learning and guest simulation are intentionally accessible without a mandatory introductory assessment barrier.
