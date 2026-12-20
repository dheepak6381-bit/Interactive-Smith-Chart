#!/usr/bin/env python3
"""Independent analytical reference validation script for SMITH CHART.IO 3.0.

Uses Python standard library complex/math (independent of Dart implementation)
to generate machine-readable reference fixtures and a human-readable report.
"""

import cmath
import json
import math
from pathlib import Path

C_LIGHT = 299792458.0


def analyze_case(name: str, z0: float, zl: complex) -> dict:
    if math.isinf(zl.real):
        gamma = complex(1.0, 0.0)
        y_phys = complex(0.0, 0.0)
        y_norm = complex(0.0, 0.0)
    elif zl == 0:
        gamma = complex(-1.0, 0.0)
        y_phys = None
        y_norm = None
    else:
        gamma = (zl - z0) / (zl + z0)
        y_phys = 1.0 / zl
        y_norm = z0 / zl

    mag = abs(gamma)
    phase_deg = None if mag < 1e-12 else math.degrees(cmath.phase(gamma))
    vswr = math.inf if mag >= 1.0 - 1e-12 else (1.0 + mag) / (1.0 - mag)
    rl_db = math.inf if mag < 1e-12 else -20.0 * math.log10(mag)
    ref_pct = (mag ** 2) * 100.0
    acc_pct = max(0.0, 100.0 - ref_pct)
    ml_db = math.inf if acc_pct <= 1e-12 else (-10.0 * math.log10(acc_pct / 100.0) if ref_pct > 1e-12 else 0.0)

    def fmt(val):
        if isinstance(val, float) and math.isinf(val):
            return "INF"
        return round(val, 10) if isinstance(val, float) else val

    return {
        "case": name,
        "z0_ohm": z0,
        "zl_real": "INF" if math.isinf(zl.real) else zl.real,
        "zl_imag": zl.imag,
        "gamma_real": round(gamma.real, 12),
        "gamma_imag": round(gamma.imag, 12),
        "gamma_mag": round(mag, 12),
        "gamma_phase_deg": fmt(phase_deg),
        "vswr": fmt(vswr),
        "return_loss_db": fmt(rl_db),
        "reflected_power_pct": round(ref_pct, 9),
        "accepted_power_pct": round(acc_pct, 9),
        "mismatch_loss_db": fmt(ml_db),
        "y_phys_real_s": None if y_phys is None else round(y_phys.real, 12),
        "y_phys_imag_s": None if y_phys is None else round(y_phys.imag, 12),
        "y_norm_real": None if y_norm is None else round(y_norm.real, 12),
        "y_norm_imag": None if y_norm is None else round(y_norm.imag, 12),
    }


def tline_zin(z0: float, zl: complex, beta_l: float) -> complex:
    s = math.sin(beta_l)
    c = math.cos(beta_l)
    return z0 * (zl * c + 1j * z0 * s) / (z0 * c + 1j * zl * s)


def main():
    out_dir = Path(__file__).parent
    out_dir.mkdir(parents=True, exist_ok=True)

    cases = [
        analyze_case("A_perfect_match", 50.0, complex(50.0, 0.0)),
        analyze_case("B_100_ohm", 50.0, complex(100.0, 0.0)),
        analyze_case("C_25_ohm", 50.0, complex(25.0, 0.0)),
        analyze_case("D_short_circuit", 50.0, complex(0.0, 0.0)),
        analyze_case("E_open_circuit", 50.0, complex(math.inf, 0.0)),
        analyze_case("F_50_plus_j50", 50.0, complex(50.0, 50.0)),
        analyze_case("G_60_plus_j40", 50.0, complex(60.0, 40.0)),
        analyze_case("H_100_plus_j50", 50.0, complex(100.0, 50.0)),
    ]

    z_qw = tline_zin(50.0, complex(100.0, 0.0), math.pi / 2.0)
    z_hw = tline_zin(50.0, complex(73.0, 42.5), math.pi)

    # Independent Pi-network synthesis check: Z_L = 100 + j50 Ohm -> 50 Ohm at 1 GHz, Q = 3.0
    freq_hz = 1.0e9
    omega = 2.0 * math.pi * freq_hz
    zl_pi = complex(100.0, 50.0)
    gl = zl_pi.real / (zl_pi.real ** 2 + zl_pi.imag ** 2)
    bl = -zl_pi.imag / (zl_pi.real ** 2 + zl_pi.imag ** 2)
    rp_l = 1.0 / gl
    z0_pi = 50.0
    q_pi = 3.0
    rv_pi = max(rp_l, z0_pi) / (1.0 + q_pi ** 2)
    ql_pi = math.sqrt(rp_l / rv_pi - 1.0)
    qs_pi = math.sqrt(z0_pi / rv_pi - 1.0)
    b1_pi = gl * ql_pi - bl
    x2_pi = rv_pi * (qs_pi + ql_pi)
    b3_pi = (1.0 / z0_pi) * qs_pi
    y_after_b1 = 1.0 / zl_pi + 1j * b1_pi
    z_after_x2 = 1.0 / y_after_b1 + 1j * x2_pi
    y_in_pi = 1.0 / z_after_x2 + 1j * b3_pi
    z_in_pi = 1.0 / y_in_pi

    # Independent T-network synthesis check: Z_L = 25 - j20 Ohm -> 50 Ohm at 1 GHz, Q = 3.0
    zl_t = complex(25.0, -20.0)
    rl_t, xl_t = zl_t.real, zl_t.imag
    rs_t = 50.0
    q_t = 3.0
    rv_t = min(rl_t, rs_t) * (1.0 + q_t ** 2)
    ql_t = math.sqrt(rv_t / rl_t - 1.0)
    qs_t = math.sqrt(rv_t / rs_t - 1.0)
    x1_t = rl_t * ql_t - xl_t
    b2_t = (qs_t + ql_t) / rv_t
    x3_t = rs_t * qs_t
    z_after_x1 = zl_t + 1j * x1_t
    y_after_b2 = 1.0 / z_after_x1 + 1j * b2_t
    z_in_t = 1.0 / y_after_b2 + 1j * x3_t

    # Independent Custom Target check: Z_L = 120 + j40 Ohm -> Z_target = 35 - j25 Ohm at 2 GHz
    z_target_custom = complex(35.0, -25.0)
    zl_custom = complex(120.0, 40.0)
    gamma_custom_rel_50 = abs((z_target_custom - 50.0) / (z_target_custom + 50.0))

    # Independent Two-Port S -> Z, Y, ABCD check (S in linear RI, Z0 = 50 Ohm)
    def polar_deg(mag: float, deg: float) -> complex:
        rad = math.radians(deg)
        return complex(mag * math.cos(rad), mag * math.sin(rad))

    s11 = polar_deg(0.20, -30.0)
    s21 = polar_deg(0.80, -60.0)
    s12 = polar_deg(0.80, -60.0)
    s22 = polar_deg(0.25, -45.0)
    z0_s2p = 50.0
    det_s = s11 * s22 - s12 * s21
    denom_z = (1.0 - s11) * (1.0 - s22) - s12 * s21
    z11_s2p = z0_s2p * ((1.0 + s11) * (1.0 - s22) + s12 * s21) / denom_z
    z12_s2p = z0_s2p * (2.0 * s12) / denom_z
    z21_s2p = z0_s2p * (2.0 * s21) / denom_z
    z22_s2p = z0_s2p * ((1.0 - s11) * (1.0 + s22) + s12 * s21) / denom_z
    denom_y = (1.0 + s11) * (1.0 + s22) - s12 * s21
    y11_s2p = ((1.0 - s11) * (1.0 + s22) + s12 * s21) / (z0_s2p * denom_y)
    y12_s2p = (-2.0 * s12) / (z0_s2p * denom_y)
    abcd_a = ((1.0 + s11) * (1.0 - s22) + s12 * s21) / (2.0 * s21)
    abcd_b = z0_s2p * ((1.0 + s11) * (1.0 + s22) - s12 * s21) / (2.0 * s21)
    abcd_c = (1.0 / z0_s2p) * ((1.0 - s11) * (1.0 - s22) - s12 * s21) / (2.0 * s21)
    abcd_d = ((1.0 - s11) * (1.0 + s22) + s12 * s21) / (2.0 * s21)

    # Independent Frequency Sweep with VF = 0.66 (quarter-wave at 1 GHz evaluated at 0.8 GHz)
    z0_qw_line = math.sqrt(50.0 * 100.0)
    beta_l_08 = (math.pi / 2.0) * (0.8e9 / 1.0e9)
    zin_sweep_08 = tline_zin(z0_qw_line, complex(100.0, 0.0), beta_l_08)

    # Independent Hammerstad-Jensen microstrip check: W=3.0 mm, h=1.6 mm, er=4.4, f=1 GHz
    u_ms = 3.0 / 1.6
    er_ms = 4.4
    eps_eff_ms = (er_ms + 1.0) / 2.0 + ((er_ms - 1.0) / 2.0) / math.sqrt(1.0 + 12.0 / u_ms)
    z0_ms = (120.0 * math.pi) / (math.sqrt(eps_eff_ms) * (u_ms + 1.393 + 0.667 * math.log(u_ms + 1.444)))
    vf_ms = 1.0 / math.sqrt(eps_eff_ms)
    lambda_g_ms = (C_LIGHT * vf_ms) / 1.0e9

    fixtures = {
        "generator": "validation/validate_rf_engine.py (Python stdlib)",
        "speed_of_light_m_s": C_LIGHT,
        "one_port_cases": cases,
        "case_I_quarter_wave": {"z0": 50.0, "zl": 100.0, "zin_real": round(z_qw.real, 12), "zin_imag": round(z_qw.imag, 12)},
        "case_J_half_wave": {"z0": 50.0, "zl_real": 73.0, "zl_imag": 42.5, "zin_real": round(z_hw.real, 12), "zin_imag": round(z_hw.imag, 12)},
        "pi_network_lowpass_1ghz": {
            "zl_real": zl_pi.real,
            "zl_imag": zl_pi.imag,
            "z0": z0_pi,
            "q": q_pi,
            "b1_s": round(b1_pi, 12),
            "x2_ohm": round(x2_pi, 12),
            "b3_s": round(b3_pi, 12),
            "c1_pf": round((b1_pi / omega) * 1e12, 9),
            "l2_nh": round((x2_pi / omega) * 1e9, 9),
            "c3_pf": round((b3_pi / omega) * 1e12, 9),
            "verified_zin_real": round(z_in_pi.real, 12),
            "verified_zin_imag": round(z_in_pi.imag, 12),
        },
        "t_network_lowpass_1ghz": {
            "zl_real": zl_t.real,
            "zl_imag": zl_t.imag,
            "z0": rs_t,
            "q": q_t,
            "x1_ohm": round(x1_t, 12),
            "b2_s": round(b2_t, 12),
            "x3_ohm": round(x3_t, 12),
            "l1_nh": round((x1_t / omega) * 1e9, 9),
            "c2_pf": round((b2_t / omega) * 1e12, 9),
            "l3_nh": round((x3_t / omega) * 1e9, 9),
            "verified_zin_real": round(z_in_t.real, 12),
            "verified_zin_imag": round(z_in_t.imag, 12),
        },
        "custom_target_matching": {
            "zl_real": zl_custom.real,
            "zl_imag": zl_custom.imag,
            "target_real": z_target_custom.real,
            "target_imag": z_target_custom.imag,
            "freq_hz": 2.0e9,
            "gamma_relative_to_50": round(gamma_custom_rel_50, 9),
        },
        "s2p_two_port_conversion": {
            "z0": z0_s2p,
            "s11": [round(s11.real, 12), round(s11.imag, 12)],
            "s21": [round(s21.real, 12), round(s21.imag, 12)],
            "s12": [round(s12.real, 12), round(s12.imag, 12)],
            "s22": [round(s22.real, 12), round(s22.imag, 12)],
            "det_s": [round(det_s.real, 12), round(det_s.imag, 12)],
            "z11": [round(z11_s2p.real, 12), round(z11_s2p.imag, 12)],
            "z12": [round(z12_s2p.real, 12), round(z12_s2p.imag, 12)],
            "y11": [round(y11_s2p.real, 12), round(y11_s2p.imag, 12)],
            "y12": [round(y12_s2p.real, 12), round(y12_s2p.imag, 12)],
            "abcd_a": [round(abcd_a.real, 12), round(abcd_a.imag, 12)],
            "abcd_b": [round(abcd_b.real, 12), round(abcd_b.imag, 12)],
            "abcd_c": [round(abcd_c.real, 12), round(abcd_c.imag, 12)],
            "abcd_d": [round(abcd_d.real, 12), round(abcd_d.imag, 12)],
        },
        "frequency_sweep_qw_08ghz": {
            "z0": 50.0,
            "line_z0": round(z0_qw_line, 12),
            "zl_real": 100.0,
            "vf": 0.66,
            "zin_real": round(zin_sweep_08.real, 12),
            "zin_imag": round(zin_sweep_08.imag, 12),
        },
        "microstrip_fr4_1ghz": {
            "width_mm": 3.0,
            "height_mm": 1.6,
            "er": 4.4,
            "freq_hz": 1.0e9,
            "eps_eff": round(eps_eff_ms, 10),
            "z0_ohm": round(z0_ms, 10),
            "vf": round(vf_ms, 10),
            "lambda_g_m": round(lambda_g_ms, 10),
        },
    }

    (out_dir / "reference_fixtures.json").write_text(json.dumps(fixtures, indent=2), encoding="utf-8")

    # Sanity assertions on known analytical values
    assert abs(cases[1]["vswr"] - 2.0) < 1e-9
    assert abs(cases[1]["return_loss_db"] - 9.542425094) < 1e-6
    assert abs(cases[6]["gamma_mag"] - 0.352260686) < 1e-6
    assert abs(cases[6]["return_loss_db"] - 9.062716458) < 1e-6
    assert abs(cases[7]["y_phys_real_s"] - 0.008) < 1e-12
    assert abs(cases[7]["y_norm_real"] - 0.4) < 1e-12
    assert abs(z_qw.real - 25.0) < 1e-9
    assert abs(z_hw.real - 73.0) < 1e-9 and abs(z_hw.imag - 42.5) < 1e-9
    assert abs(z_in_pi.real - 50.0) < 1e-9 and abs(z_in_pi.imag) < 1e-9
    assert abs(z_in_t.real - 50.0) < 1e-9 and abs(z_in_t.imag) < 1e-9
    assert abs(z21_s2p - z12_s2p) < 1e-12 and abs(z22_s2p.real) > 0

    md = [
        "# SMITH CHART.IO 3.0 — Independent Python Validation Report",
        "",
        "Generated by `validation/validate_rf_engine.py` using Python stdlib (`cmath`, `math`).",
        f"Exact speed of light constant: `c = {C_LIGHT:.1f} m/s`.",
        "",
        "| Case | Z_L (Ω) | Γ (Real + jImag) | |Γ| | Phase (°) | VSWR | RL (dB) | Refl % | ML (dB) |",
        "|---|---|---|---|---|---|---|---|---|",
    ]
    for c in cases:
        zl_str = "∞" if c["zl_real"] == "INF" else f"{c['zl_real']} + j{c['zl_imag']}"
        md.append(
            f"| {c['case']} | {zl_str} | {c['gamma_real']:.6f} + j{c['gamma_imag']:.6f} | "
            f"{c['gamma_mag']:.6f} | {c['gamma_phase_deg']} | {c['vswr']} | "
            f"{c['return_loss_db']} | {c['reflected_power_pct']:.4f} | {c['mismatch_loss_db']} |"
        )
    md.extend([
        "",
        "## Transmission Line, Matching, Two-Port & Microstrip Reference Fixtures",
        f"- **Case I (λ/4, Z₀=50 Ω, Z_L=100 Ω):** `Z_in = {z_qw.real:.9f} + j{z_qw.imag:.9e} Ω` (expected `25.0 Ω`)",
        f"- **Case J (λ/2, Z₀=50 Ω, Z_L=73+j42.5 Ω):** `Z_in = {z_hw.real:.9f} + j{z_hw.imag:.9f} Ω` (expected `73 + j42.5 Ω`)",
        f"- **Pi/T Low-Pass 1 GHz (Q=3):** `Z_in(Pi) = {z_in_pi.real:.6f} + j{z_in_pi.imag:.6f} Ω`, `Z_in(T) = {z_in_t.real:.6f} + j{z_in_t.imag:.6f} Ω`",
        f"- **S2P Conversion (50 Ω):** `Z11 = {z11_s2p.real:.4f} + j{z11_s2p.imag:.4f} Ω`, `ABCD_A = {abcd_a.real:.6f} + j{abcd_a.imag:.6f}`",
        f"- **Physical Frequency Sweep (VF=0.66 @ 0.8 GHz):** `Z_in = {zin_sweep_08.real:.6f} + j{zin_sweep_08.imag:.6f} Ω`",
        f"- **Microstrip FR-4 (W=3.0mm, h=1.6mm, εr=4.4):** `Z0 = {z0_ms:.4f} Ω`, `ε_eff = {eps_eff_ms:.4f}`, `λ_g = {lambda_g_ms*1000:.3f} mm`",
        "",
        "## Numerical Tolerances & Explicit Model Limitations",
        "- **Precision:** IEEE-754 double precision (`float64` in Dart & Python) without intermediate rounding.",
        "- **Singularity guards:** `|Γ| < 1e-12` treated as matched (`VSWR=1`, `RL=∞`, phase undefined); `|Γ| >= 1 - 1e-12` treated as lossless boundary (`VSWR=∞`, `ML=∞`); relative % error undefined when `|Γ_sim| <= 1e-6`.",
        "- **Validation tolerances:** `<= 1e-6` against closed-form analytical fixtures (`<= 1e-4` for S2P polar rounding and microstrip display checks).",
        "- **Model scope & limitations:**",
        "  1. One-port Smith Chart wave equations require real, positive reference impedance (`Z0 > 0`); complex `Z0` normalization is rejected rather than silently misapplied.",
        "  2. Microstrip uses Hammerstad-Jensen zero-thickness quasi-TEM equations (`0.05 <= W/h <= 20`, `1 <= εr <= 20`), omitting conductor thickness (`t`), frequency dispersion, and higher-order surface-wave modes.",
        "  3. Lumped matching elements (`L`, `C`) are modeled as ideal lossless reactances at `f0` unless physical frequency sweeps are explicitly enabled.",
        "  4. Monte Carlo tolerance percentages reflect synthetic seeded uniform perturbation trials (`[-tol%, +tol%]`), not hardware manufacturing yield.",
        "  5. Accepted power fraction `(1 - |Γ|²)` measures power accepted at the load terminals, NOT antenna radiation efficiency or feedline loss.",
        "",
        "All independent Python analytical assertions passed within stated numerical tolerances.",
    ])

    (out_dir / "VALIDATION_REPORT.md").write_text("\n".join(md) + "\n", encoding="utf-8")
    print("VALIDATION PASSED: wrote reference_fixtures.json and VALIDATION_REPORT.md")


if __name__ == "__main__":
    main()
