"""Fail closed if the repository still holds the pre-v3 Flutter application."""
import pathlib
import sys

root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "smith_chart")
required = (
    "pubspec.yaml",
    "lib/config/app_environment.dart",
    "lib/data/repositories/local_classroom_repository.dart",
    "lib/data/repositories/firestore_classroom_repository.dart",
    "lib/core/rf/matching_solver.dart",
    "lib/core/rf/s2p_parser.dart",
    "lib/features/learning/learning_center_page.dart",
    "lib/features/learning/formula_explorer_page.dart",
    "lib/utils/file_manager_stub.dart",
    "lib/utils/file_manager_web.dart",
    "test/s2p_and_product_test.dart",
    "test/responsive_ui_test.dart",
)
missing = [name for name in required if not (root / name).is_file()]
if missing:
    print("STOP: upload the latest reviewed local Flutter v3 source before building.")
    print("\n".join(missing))
    sys.exit(1)
env = (root / "lib/config/app_environment.dart").read_text(encoding="utf-8")
if "APP_ENV" not in env or "local" not in env:
    sys.exit("STOP: offline environment configuration is missing.")
# This is a source-version guard, not evidence of offline runtime behavior.
print("Source structure accepted; run runtime, airplane-mode and AI checks separately.")
