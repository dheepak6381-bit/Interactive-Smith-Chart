# SMITH CHART.IO 3.0 — Native Android Build & Signing Report

**Application:** SMITH CHART.IO 3.0 (`akatsuki.com`)  
**Version:** `3.0.0+1` (`APP_ENV=local`)  
**Publisher:** Akatsuki | RF Excellence  

## 1. Android Configuration & Toolchain Verified Locally

- **Flutter SDK:** `3.36.0-0.5.pre` (Dart `3.10.0`)
- **Android SDK / Build-Tools:** API `37.0.0` (`minSdk = 26`, Android 8.0+ required by `llama_flutter_android`)
- **Android NDK / CMake:** NDK `27.1.12297006` (16 KB page-size compliant) / CMake `3.22.1`
- **Kotlin Activity Alignment:** Moved `MainActivity.kt` to `android/app/src/main/kotlin/akatsuki/com/MainActivity.kt` (`package akatsuki.com`) to match `namespace` and `applicationId` (`akatsuki.com`), resolving launch-time `ClassNotFoundException`.
- **Native File I/O & Sharing:** Implemented `lib/utils/file_manager_io.dart` saving JSON, `.s1p`/`.s2p`, PNG, CSV, and PDF exports locally to `smith_chart_exports/` and invoking native Android share sheets (`share_plus`).
- **ProGuard / Signing:** Added `android/app/proguard-rules.pro` keep rules for `llama_flutter_android` Pigeon/JNI bindings and conditional `android/key.properties` signing inside `android/app/build.gradle.kts` (excluded from Git via `.gitignore`).

## 2. Built APK Artifacts & SHA-256 Checksums

All release APKs were compiled with `--dart-define=APP_ENV=local`:

| Artifact | Size | SHA-256 |
|---|---|---|
| `SMITH-CHART-IO-v3.0.0-Offline-TEST-DEBUG-SIGNED.apk` | `76,127,961 B` (`72.6 MB`) | `f5df7275d0d0a050656d62bd5b1e2a32010fdec16154b0c7368d0a2d408dc0e9` |
| `SMITH-CHART-IO-v3.0.0-Offline-TEST-DEBUG-SIGNED-arm64-v8a.apk` | `35,367,104 B` (`33.7 MB`) | `001198cc4108b8eb546811a74591c5179bb1d57748b0666274f4751163121879` |
| `SMITH-CHART-IO-v3.0.0-Offline-TEST-DEBUG-SIGNED-armeabi-v7a.apk` | `27,836,364 B` (`26.5 MB`) | `09b732b15f45938216d7a3daec448d48e4ebdda2e43f4bb39c4cd764d4b17937` |
| `SMITH-CHART-IO-v3.0.0-Offline-TEST-DEBUG-SIGNED-x86_64.apk` | `30,858,069 B` (`29.4 MB`) | `9b591398bc1b54e8e7793df08080a99d4d225283132f2c463307aebd3d97222c` |

- **Bundled Native Libraries (verified via ZIP inspection):** `arm64-v8a` includes `libapp.so`, `libflutter.so`, `libllama.so`, `libllama_jni.so`, `libggml.so`, `libggml-cpu.so`, `libggml-base.so`, and `libomp.so`, plus bundled `assets/flutter_assets/assets/data/rf_knowledge_base.json`.
- **Signing Disclosure:** Verified via `apksigner verify --print-certs`: `V2 Signer: certificate DN: C=US, O=Android, CN=Android Debug` (`SHA-256: ae69395632050737078c9dae05161b87e93dd84e68d59cda39a59216574b36c8`). Because no production release keystore was supplied in this environment, the APKs are honestly labeled **TEST-DEBUG-SIGNED** rather than Play Store release-signed. Configure `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, and `ANDROID_KEY_PASSWORD` in GitHub Secrets for official release signing.

## 3. Emulator Verification (Offline Airplane Mode)

- **AVD Tested:** `flutter_emulator` (`android-36`, `google_apis_playstore`, `x86_64`)
- **Network State:** `airplane_mode_on = 1`, Wi-Fi disabled, Mobile Data disabled.
- **Checks Executed:** Streamed `adb install -r` succeeded; cold launch `am start -W -n akatsuki.com/.MainActivity` completed cleanly (`TotalTime: 4022 ms`); navigated Landing -> Engineering Studio -> Offline RF Tutor (`Mode B: Local RF Knowledge + Engine`); `adb logcat -d -s AndroidRuntime:E FATAL:E` recorded zero exceptions.
- **Hardware Gap Disclosure:** Real on-device `.gguf` token streaming (Mode A via `libllama_jni.so`) targets `arm64-v8a` physical hardware and was not executed on the `x86_64` emulator; hardware/RAM capability inspection cleanly falls back to Mode B + Mode C on unsupported CPUs.
