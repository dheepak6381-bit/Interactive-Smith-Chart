# SMITH CHART.IO 3.0 — Student User Guide

## Getting Started

1. **Guest Mode:** Open the app and click Guest / Free Simulation to explore the Smith Chart, Matching Studio, Virtual Lab, VNA Analyzer, and Tolerance Analyzer without creating an account.
2. **Plot a Load:** Use **Components → Set Load Impedance (`Z_L`)** or drag the load marker directly on the Smith Chart.
3. **Inspect Metrics:** The **ANALYSIS** panel displays exact `Zin`, normalized `z`, physical `Y` (Siemens) and normalized `y` (when toggled to **Y**), `Γ`, `VSWR`, `Return Loss`, `S11 (dB)`, `d_max`, `d_min`, `Mismatch Loss`, and **Accepted Power (`1 − |Γ|²`)**.
4. **Trust & Verification:** Expand **TRUST & VERIFICATION** at the bottom of the Analysis panel to review the RF engine version, assumptions, limitations, and round-trip `Z → Γ → Z` error.

## Using Key Tools

- **Matching Network Studio:** Compares Single Short Stub, Single Open Stub, Double Short Stub (with forbidden-region warning), Quarter-Wave Transformer, and L-Section networks. Click **Apply** to load any verified solution (with full Undo support).
- **Frequency Sweep:** Enable **Sweep** in the Analysis panel. Keep **Physical-Length Mode** ON for realistic transmission-line frequency behavior. Disconnected passbands (`VSWR ≤ threshold`) are reported separately.
- **Virtual RF Laboratory:** Open any of the 15 experiments, launch it into the simulator, record genuine student/simulator observations, and export a PDF laboratory report or CSV table.
- **VNA / S1P Analyzer:** Import Touchstone `.s1p` files (RI, MA, DB). The app detects the deepest resonance and warns if you choose a frequency outside the measured range (no silent extrapolation).
- **Offline Analytical Tutor:** Ask concept questions or type `Solve` / `Add load 100+j50`. All numerical results come from the deterministic RF engine.
