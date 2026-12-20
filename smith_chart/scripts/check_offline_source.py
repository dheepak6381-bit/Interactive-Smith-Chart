"""Verify required offline v3 source structure and absence of cloud GenAI SDKs."""
import pathlib
import sys

root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()
required = (
    "pubspec.yaml",
    "assets/data/rf_knowledge_base.json",
    "web/sqlite3.wasm",
    "web/sqflite_sw.js",
    "lib/config/app_environment.dart",
    "lib/ai/offline_rf_tutor.dart",
    "lib/ai/rf_knowledge_loader.dart",
    "lib/data/local/local_database_service.dart",
    "lib/utils/file_manager.dart",
    "lib/utils/file_manager_io.dart",
    "lib/utils/file_manager_web.dart",
    "android/app/src/main/kotlin/akatsuki/com/MainActivity.kt",
    "test/offline_ai_and_storage_test.dart",
)
missing = [name for name in required if not (root / name).is_file()]
if missing:
    print("ERROR: Missing required offline v3 source files:")
    print("\n".join(missing))
    sys.exit(1)

pubspec = (root / "pubspec.yaml").read_text(encoding="utf-8")
if "google_generative_ai" in pubspec:
    sys.exit("ERROR: External google_generative_ai package must not be present.")

print("Offline v3 source checks passed.")
