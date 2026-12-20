# SMITH CHART.IO 3.0 — Security Audit & Test Report

**Date:** 2026-12-19  
**Environment:** Local repository audit (no production rules or data modified)

## Summary of Implemented Security Controls

| Control | Status | Location |
|---|---|---|
| Fail-closed faculty/admin login | **Implemented** | `lib/state/auth_state.dart` |
| Remove client self-assignment of `role: 'faculty'` | **Implemented** | `lib/state/auth_state.dart` |
| 4-role model (`guest`, `student`, `faculty`, `admin`) | **Implemented** | `lib/state/auth_state.dart` |
| Deny-by-default Firestore rules draft | **Drafted (NOT deployed)** | `firestore.rules` |
| Institution & course-level isolation in rules | **Drafted (NOT deployed)** | `firestore.rules` |
| Hardcoded third-party LLM secret scan | **Clean** | No `AIza` LLM keys, `sk-`, or `gsk_` found in `lib/` |
| Password storage check | **Clean** | Passwords handled solely via Firebase Auth, never written to Firestore |

## Remaining Before Production Deployment

1. Deploy and test `firestore.rules` inside **Firebase Emulator Suite** (cross-student read denied, cross-institution read denied, student self-escalation denied, client score tampering denied).
2. Provision faculty/admin custom claims strictly via a trusted backend/Admin SDK script or Cloud Function.
3. Implement server-side Cloud Functions for authoritative graded-assessment scoring.
4. Keep browser focus-change events strictly informational and transparent — never auto-penalize students.
