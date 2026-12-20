# SMITH CHART.IO 3.0 — Offline release preparation

Target: [GitHub repository](https://github.com/dheepak6381-bit/Interactive-Smith-Chart).

**Current status:** this branch prepares build automation; it does not contain the newest v3 application source, a validated APK, a trained on-device model, or a live Pages deployment. The source guard intentionally blocks builds of the old repository version.

## Next steps

1. From the latest local Flutter project, copy reviewed source into this repository's `smith_chart/` directory on a branch. Preserve commit history; do not replace the remote history or publish debug logs, tokens, passwords, student records, signing keys, caches or private model weights. Inspect the staged diff.
2. Confirm the offline guest mode launches without Firebase, the native file manager works on Android, and the bundled analytical tutor answers supported RF questions without network access. This is a deterministic tutor, not proof of a generative LLM. Local model integration requires a licensed model, an actual inference runtime, device testing and a fallback.
3. Run the workflow on the updated branch and inspect the build results. The workflow is pinned to Flutter 3.38.5 as a candidate toolchain; confirm compatibility with the locally tested SDK and lockfile. Download the `smith-chart-android-test-apk` artifact from Actions. It is a debug test APK, not a stable signed release.
4. Test Android in airplane mode from first launch and after process restart. Verify RF engine, Tamil/English/Tanglish tutor, local storage, S1P/S2P import, PDF/CSV exports. Test missing optional AI model and low-memory fallback.
5. Test the web candidate online, wait until the service worker is activated and the static precache is complete, then close and reopen offline. The cache is scope-limited; first access requires network and browser storage can be evicted. Verify no runtime CDN dependencies, and check cache updates.
6. After merging reviewed source and workflows into main, configure Settings > Pages > GitHub Actions. Run **Offline web and Android release candidate** with deploy_pages enabled only after successful offline and security acceptance. Expected site: https://dheepak6381-bit.github.io/Interactive-Smith-Chart/.
7. Configure proper Android release signing outside Git, build and verify an official release APK and checksum, then attach them to a GitHub Release. Do not distribute debug signing as a stable release.

Firebase production is intentionally not deployed. Real classroom authentication, assignment synchronization and grading require a separately approved connected backend and network access. Never claim universal offline generative AI or real-time offline classroom sync.

The source guard and build automation do not substitute for scientific validation, browser/device testing, or a security review.
