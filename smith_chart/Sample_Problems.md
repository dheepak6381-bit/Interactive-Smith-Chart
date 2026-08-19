# Sample Verification Problems for Smith Chart App

This document provides three sample problems designed to verify the accuracy of the matching algorithms and calculations in the **Smith IO** app. All problems assume a system impedance of **$Z_0 = 50 \Omega$** and an operating frequency of **1.0 GHz**.

---

## 1. Transmission Line (Rotation and Transformation)
**Objective**: Verify that a transmission line rotates the impedance along a constant SWR circle and correctly performs a Quarter-Wave transformation.

### Problem Statement
Transform a load of **$100 \Omega$** (purely resistive) to an input impedance of **$25 \Omega$** using a Transmission Line section.

### App Inputs
1.  **Configure Frequency**: Set `Frequency (GHz)` to `1.0` in the **Analysis Panel**.
2.  **Set Load**: Open the **AI Assistant** and type: `Add load 100 0`.
3.  **Add Transmission Line**: Go to **Parts Panel** and click `Transmission Line`.
    *   **Length (m)**: `0.075` (This is $\lambda/4$ at 1 GHz)
    *   **Velocity Factor**: `1.0`

### Expected Results
*   **Theoretical $Z_{in}$**: $Z_{in} = \frac{Z_0^2}{Z_L} = \frac{50^2}{100} = \mathbf{25 \Omega}$.
*   **Smith Chart View**: The point should move from $z = 2.0$ (right side) to $z = 0.5$ (left side) along the outer edge of the $\text{VSWR} = 2$ circle.
*   **Analysis Panel**:
    *   **Impedance (Zin)**: `25.00 + j0.00 Ω`
    *   **VSWR**: `2.00`
    *   **Reflection Coeff (Γ)**: `0.333 ∠ 180.0°`

---

## 2. Single Stub Matching
**Objective**: Verify the "Line + Shunt Stub" matching sequence to reach the center of the Smith Chart ($50 \Omega$).

### Problem Statement
Match a complex load of **$Z_L = 60 - j80 \Omega$** to the system impedance of **$50 \Omega$** using a section of transmission line followed by a **Shunt Short Stub**.

### App Inputs
1.  **Configure Frequency**: Set `Frequency (GHz)` to `1.0`.
2.  **Set Load**: Type in AI Assistant: `Add load 60 -80`.
3.  **Add Components** (in order):
    *   **Transmission Line**: Length: `0.0778 m`, VF: `1.0`.
    *   **Shunt Short Stub**: Length: `0.1213 m`, VF: `1.0`.

### Expected Results
*   **Intermediate Point**: After the transmission line, the normalized admittance should be approximately **$1.0 - j1.47$**.
*   **Theoretical $Z_{in}$**: **$50 + j0 \Omega$**.
*   **Smith Chart View**: The trajectory should move from the load point to the $g=1$ circle, and then trace along the $g=1$ circle down to the center.
*   **Analysis Panel**:
    *   **VSWR**: `1.00` (or extremely close, e.g., `1.01`)
    *   **Return Loss**: `> 40 dB`

---

## 3. Double Stub Matching
**Objective**: Verify the more complex matching sequence involving two stubs at fixed intervals.

### Problem Statement
Match a load of **$Z_L = 100 + j100 \Omega$** using two short stubs spaced **$\lambda/8$** apart. Stub 1 is located at the load.

### App Inputs
1.  **Configure Frequency**: Set `Frequency (GHz)` to `1.0`.
2.  **Set Load**: Type in AI Assistant: `Add load 100 100`.
3.  **Add Components** (in order):
    *   **Shunt Short Stub** (Stub 1): Length: `0.1003 m`, VF: `1.0`.
    *   **Transmission Line** (Spacing): Length: `0.0375 m`, VF: `1.0`.
    *   **Shunt Short Stub** (Stub 2): Length: `0.0260 m`, VF: `1.0`.

### Expected Results
*   **Theoretical Final Impedance**: **$50 + j0 \Omega$**.
*   **Analysis Panel**:
    *   **VSWR**: `1.00`
    *   **Impedance (Zin)**: `50.00 + j0.00 Ω`

---

### Verification Tips
*   **AI Verification**: You can ask the AI Assistant: `"Match this"` while the load is set. It uses the analytic solver (`rf_solver.dart`) and should suggest similar values to those listed above.
*   **Units**: Ensure you are entering values in **meters (m)** and **GHz**, as the app uses these units for internal calculations.
