# SMITH CHART.IO 3.0 — Isolated Staging Setup & Production Deployment Plan

> **CRITICAL RELEASE GATE:** Production project `smith-chart-90050` (`https://smith-chart-90050.web.app/`) has **NOT** been modified or deployed. Do NOT create paid cloud resources or deploy without explicit owner review and approval.

---

## Part 1 — Isolated Firebase Staging Setup (Requires Owner Action & Approval)

The application already ships with build-time staging isolation in [app_environment.dart](file:///e%3A/whatsapp/smith_chart%20%282%29/smith_chart/lib/config/app_environment.dart) and [main.dart](file:///e%3A/whatsapp/smith_chart%20%282%29/smith_chart/lib/main.dart). Passing `APP_ENV=staging` without dedicated non-production defines intentionally **fails closed**.

### 1.1 Firebase Console Steps for Staging Project (`e.g. smith-chart-staging`)

1. Open [Firebase Console](https://console.firebase.google.com/) → **Add project** → Name: `smith-chart-staging` (do **NOT** reuse `smith-chart-90050`).
2. **Billing & Budget Alerts (Review Before Upgrading):**
   - Cloud Functions v2 (Node 22) requires the **Blaze (Pay-as-you-go)** plan (`cloudbuild.googleapis.com` / Artifact Registry).
   - Set a GCP Billing Budget Alert first (e.g., **\$5 USD/month** with 50%, 90%, 100% email thresholds) and review Firestore (`50k` reads / `20k` writes/day free quota) and Functions (`2M` invocations/month free quota) limits before enabling Blaze.
3. **Firebase Authentication:**
   - **Sign-in method** → Enable **Email/Password** (leave Anonymous disabled for institutional staging if guest access stays local-only, or enable Anonymous for public guest preview testing).
   - **Settings → Authorized domains** → Ensure `<staging-project>.web.app`, `<staging-project>.firebaseapp.com`, and `localhost` are listed.
4. **Cloud Firestore:**
   - Create database in **Production mode** (select region nearest cohort, e.g., `asia-south1` or `us-central1`).
5. **Register Web App:**
   - Project Settings → Add **Web app** → copy `apiKey`, `appId`, `messagingSenderId`, `projectId`, `authDomain`, `storageBucket` (keep strictly out of git or inject via CI/build flags).

### 1.2 Deploy Rules, Indexes & Cloud Functions to Staging ONLY

After adding staging alias cleanly (without making staging the default `.firebaserc` alias):

```powershell
firebase.cmd use --add   # Map alias 'staging' -> your isolated staging project ID
firebase.cmd deploy --project staging --only firestore:rules,firestore:indexes,functions
```

### 1.3 Provision Synthetic Staging Accounts (Never Real Student Data)

Create synthetic accounts (e.g. `faculty.stage@example.edu`, `student.stage@example.edu`, `outsider.stage@example.edu`) via Admin SDK or authorized `provisionRole` callable with institution claims (`role: "faculty"`, `institutionId: "demo_college_stage"`).

### 1.4 Build & Deploy Staging Web App

```powershell
C:\flutter\bin\flutter.bat build web --release `
  --dart-define=APP_ENV=staging `
  --dart-define=STAGING_PROJECT_ID=<your-staging-project-id> `
  --dart-define=STAGING_API_KEY=<your-staging-api-key> `
  --dart-define=STAGING_APP_ID=<your-staging-app-id> `
  --dart-define=STAGING_MESSAGING_SENDER_ID=<your-sender-id> `
  --dart-define=STAGING_AUTH_DOMAIN=<your-staging-project-id>.firebaseapp.com

firebase.cmd deploy --project staging --only hosting
```

### 1.5 Mandatory Staging Acceptance Checklist (To Execute After Staging Provisioning)

- [ ] Guest access, Student sign-in, Faculty sign-in (`APP_ENV=staging` banner visible, project verified as staging).
- [ ] Faculty creates course, section, invite code, and assignment → Student redeems code from separate device/browser context → submits circuit → Faculty grades & publishes → Student receives grade live + after browser reload.
- [ ] Cross-section and cross-institution unauthorized attempts rejected by Firestore & Cloud Functions.
- [ ] PDF and CSV exports tested in desktop PDF viewer and spreadsheet software across `360px`, `768px`, and `1440px` layouts.

---

## Part 2 — Production Deployment & Rollback Plan (`smith-chart-90050`)

**Do NOT run any command below until Staging verification passes cleanly and the owner grants explicit production approval.**

### 2.1 Pre-Deployment Backup & Compatibility Check

1. **Firestore Production Backup (Required First Step):**
   ```powershell
   gcloud firestore export gs://smith-chart-90050-backups/pre-v3-$(Get-Date -Format yyyyMMdd-HHmmss) --project=smith-chart-90050
   ```
2. **Existing Data & Schema Compatibility:**
   - Legacy `users/{uid}` documents: `AuthState` falls back safely when legacy documents lack `institutionId` and resolves custom claims cleanly. Existing user accounts are never deleted or overwritten.
   - Saved circuits (`users/{uid}/projects`, `designs`): `CircuitState` maintains versioned schema migration (`projectSchemaVersion = 3`).
   - Legacy collections (`schedule`, `malpractice_logs`, `password_requests`): Denied by default-deny rules once v3 rules deploy; ensure historical archive export is taken if still needed prior to rules rollout.
3. **Cloud Functions Compatibility:**
   - Ensure `smith-chart-90050` is on Blaze if deploying Node 22 v2 `onCall` Cloud Functions (`createCourse`, `createClassroom`, `generateInvitation`, `revokeInvitation`, `redeemInvitation`, `createAssignment`, `submitAssignment`, `returnSubmission`, `draftEvaluation`, `publishGrade`, `provisionRole`).

### 2.2 Exact Production Build & Deployment Commands

> **Guardrail:** NEVER deploy an `APP_ENV=emulator` or `APP_ENV=local` build to `smith-chart-90050`.

```powershell
# 1. Verify production FirebaseOptions match smith-chart-90050 in lib/firebase_options.dart
C:\flutter\bin\flutter.bat analyze
C:\flutter\bin\flutter.bat test --reporter expanded
C:\flutter\bin\flutter.bat build web --release --dart-define=APP_ENV=production

# 2. Deploy backend rules, indexes, functions, then web hosting
firebase.cmd deploy --project smith-chart-90050 --only firestore:rules,firestore:indexes,functions
firebase.cmd deploy --project smith-chart-90050 --only hosting
```

### 2.3 Rollback & Recovery Procedures

- **Hosting Rollback (Instant via Firebase Console or CLI):**
  ```powershell
  firebase.cmd hosting:rollback --project smith-chart-90050
  ```
- **Firestore Rules Rollback:**
  - Keep previous rules revision or roll back cleanly in Firebase Console → Firestore Database → Rules → **Version History → Restore**.
- **Cloud Functions Rollback / Traffic Cutoff:**
  - Redeploy previous tagged commit (`git checkout <last-good-tag>`) with `firebase.cmd deploy --project smith-chart-90050 --only functions`, or delete faulty callable endpoints (`firebase.cmd functions:delete <name>`).
- **Database Restore (Disaster Recovery):**
  ```powershell
  gcloud firestore import gs://smith-chart-90050-backups/<backup-timestamp> --project=smith-chart-90050
  ```

### 2.4 Post-Deployment Smoke Tests (Read-Only / Synthetic Account)

1. Load `https://smith-chart-90050.web.app/` — verify NO `EMULATOR` or `STAGING` banner appears and console has zero errors.
2. Verify Guest access opens Studio & Virtual Lab cleanly and calculates `50 Ω`, `100 Ω` (`VSWR = 2.0`), and exports PDF cleanly.
3. Verify unauthenticated request to `/institutions/demo/courses` is denied (`PERMISSION_DENIED`).
4. Using a designated synthetic verification faculty + student pair, confirm real-time grade workflow and clean archive/deletion afterward.

---

## Part 3 — Supported Browsers & Platforms

- **Web (Primary Release Target):** Google Chrome (latest), Microsoft Edge (Chromium), Mozilla Firefox (desktop & Android mobile), Safari 16+ (macOS/iOS). Viewports tested at `360×800` (Mobile), `768×1024` (Tablet), and `1440×900` (Desktop/Projector).
- **Desktop / Mobile Source Targets:** Pure-Dart RF engine (`lib/core/rf/`) and cross-platform conditional `FileManager` stubs compile across Dart VM, Windows/macOS/Linux, Android, iOS, and Web (`Wasm dry run succeeded`).
