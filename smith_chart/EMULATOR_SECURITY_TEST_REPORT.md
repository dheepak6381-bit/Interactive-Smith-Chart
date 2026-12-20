# SMITH CHART.IO 3.0 — Firebase Emulator Security Test Report

**Date:** 2026-12-19  
**Project ID:** `demo-smith-chart` (isolated local Emulator — production **NOT** touched)  
**Emulator:** Cloud Firestore Emulator `v1.21.0`  
**Command:** `firebase.cmd emulators:exec --project demo-smith-chart --only firestore "npm.cmd --prefix emulator_tests test"`  
**Result:** **`17/17 PASSED (fail 0, exit code 0, 5.4s)`**

## Passed Cases

1. Unauthenticated users cannot access private classroom records
2. Students cannot self-escalate to faculty role on profile creation
3. Students cannot read another student's private submission
4. Students cannot modify marks on their submission
5. Students cannot read confidential answer keys
6. Students cannot access unrelated classrooms
7. Faculty cannot access classrooms they do not manage
8. Faculty cannot access another institution's data
9. Revoked faculty cannot access protected resources
10. Enrolled student can submit a valid laboratory record
11. Unauthorized student cannot submit assignment
12. Submission with unexpected grade field is rejected
13. Authorized faculty can grade and publish valid marks
14. Grade values outside `[0, 100]` are rejected
15. Students cannot read unpublished grades
16. Students can read their own published grades
17. Faculty can create assignments in their own course

## Remaining Backend Verification

- Separate Cloud Functions unit/emulator tests (`npm install` + Functions emulator execution against `demo-smith-chart`) for `provisionRole`, `redeemInvitation`, and `publishGrade`.
- Separate tests for expired/revoked invitation redemption inside the `redeemInvitation` callable function.
