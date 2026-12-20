# SMITH CHART.IO 3.0 — Faculty User Guide

## Access & Authorization

- Faculty and Institution Administrator accounts require server-verified role assignment (`faculty` or `admin` custom claim or authorized Firestore profile).
- Failed role checks fail closed and deny dashboard access.

## Classroom Presentation Mode

- Click the **Classroom Presentation Mode** icon (`present_to_all`) in the Studio toolbar for a projector-friendly, high-contrast whiteboard view with a **Hide / Reveal Values** toggle for interactive discussion.

## Virtual Lab & Assignments

- Assign any of the 15 structured experiments in the **Virtual RF Laboratory**.
- Students record genuine simulator outputs alongside their hand calculations and export PDF/CSV reports with timestamps and RF engine version metadata.
- Production dashboards never show fake/mock statistics — real class analytics appear only when authorized submission records exist.

## Numerical Verification Notes

- Reference convention: real, positive `Z0`, `Γ = (Z − Z0)/(Z + Z0)`, `Y = 1/Z` (S), `y = Z0/Z`.
- Accepted power fraction `1 − |Γ|²` excludes antenna radiation efficiency and external losses.
