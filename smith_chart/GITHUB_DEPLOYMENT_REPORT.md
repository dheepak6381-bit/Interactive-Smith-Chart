# SMITH CHART.IO 3.0 — GitHub Repository, Pages PWA & Release Report

**Repository:** https://github.com/dheepak6381-bit/Interactive-Smith-Chart  
**Branch:** `main` (fast-forward commit history preserved: `03b862b` → `83c9811` → `243b438` → `99afad5` → `c3a8d0a`)  
**GitHub Pages URL:** https://dheepak6381-bit.github.io/Interactive-Smith-Chart/  
**GitHub Release (`v3.0.0` prerelease):** https://github.com/dheepak6381-bit/Interactive-Smith-Chart/releases/tag/v3.0.0  
**Existing Firebase Production Hosting (`smith-chart-90050`):** Completely untouched by this offline GitHub release.

## 1. Automated Workflows Executed on GitHub Actions

1. **`Deploy Offline Web PWA to GitHub Pages` (`.github/workflows/deploy-web.yml`):**
   - Verified Run ID: `50572299914` (`build_and_test` in `2m59s` + `deploy_pages` in `11s`, conclusion: `success`).
   - Built `--dart-define=APP_ENV=local --base-href /Interactive-Smith-Chart/ --no-web-resources-cdn --pwa-strategy=none` with `scripts/prepare_offline_web.py`.
   - Live browser verification against `https://dheepak6381-bit.github.io/Interactive-Smith-Chart/` confirmed: `title = "SMITH CHART.IO 3.0"`, `swActive = true`, `hasController = true`, cache `smith-chart-offline:https://dheepak6381-bit.github.io/Interactive-Smith-Chart/:8e63a22cf122accbeee6`, `external_urls_requested = []`, and `runtime_exceptions = []`.
2. **`Build Native Android APKs & Checksums` (`.github/workflows/build-android.yml`):**
   - Verified Run ID: `50572976985` (conclusion: `success`).
   - Ran `check_offline_source.py`, `flutter analyze`, `flutter test --reporter expanded`, NDK `27.1.12297006` + CMake `3.22.1`, universal + split-per-ABI release APKs, and `SHA256SUMS.txt`.
   - Artifact uploaded as `smith-chart-android-apks` (`95,637,459` bytes) and published to GitHub Release `v3.0.0`.

## 2. CI-Built GitHub Release `v3.0.0` Assets & SHA-256 Checksums

- `SMITH-CHART-IO-v3.0.0-Offline-TEST-DEBUG-SIGNED.apk` — `c6ca000f4c547d5cecccba7016e39a1b1c929a8de1d4ef80c48581ed5741c6ba`
- `SMITH-CHART-IO-v3.0.0-Offline-TEST-DEBUG-SIGNED-arm64-v8a.apk` — `b62efa49e7329b96bd0aed172cb44691c1ec2a6ce2a94bc4fae43b476cd65d8f`
- `SMITH-CHART-IO-v3.0.0-Offline-TEST-DEBUG-SIGNED-armeabi-v7a.apk` — `0cf932bc4cab05abce1af049086b01355ea7c2ff58bf8e33eec108303bbc2753`
- `SMITH-CHART-IO-v3.0.0-Offline-TEST-DEBUG-SIGNED-x86_64.apk` — `4eea90c45748411a50b800923a158fdab1c132c8cfded806cef931a66e3fb856`
- `SHA256SUMS.txt`

> **Release Signing Notice:** GitHub Release `v3.0.0` is transparently marked as a prerelease with `TEST-DEBUG-SIGNED` artifacts because repository release keystore secrets (`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`) have not yet been configured in GitHub Repository Settings.

## 3. Repository Hygiene Verified

- Excluded `.dart_tool/`, `build/`, `.firebase/`, `node_modules/`, `release-candidate/`, `android/key.properties`, `*.jks`, `*.keystore`, `.env*`, and emulator logs from Git tracking.
- Removed `google_generative_ai` and direct `http` dependencies cleanly from `pubspec.yaml`.
