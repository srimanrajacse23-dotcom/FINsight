#!/usr/bin/env bash
# Run from this checkout with the development PostgreSQL instance configured.
set -euo pipefail
cd "$(dirname "$0")/.."
if (( $# > 1 )) || [[ -n ${1:-} && $1 != --release ]]; then
  echo 'Usage: tool/qualify.sh [--release]' >&2
  exit 2
fi
beta=false
connected=build/connected
standalone=build/web
if [[ ${1:-} == --release ]]; then
  beta=true
  connected=build/qualified
  standalone=build/qualified-standalone
  flutter pub get --enforce-lockfile
fi
(
  cd backend
  if [[ -d .venv ]]; then source .venv/bin/activate; fi
  python -m pip check
  ruff check app tests *.py
  alembic check
  python -m pytest -q
  python recovery_drill.py
  python showcase.py --measure
)
python3 -m unittest tool.test_promote tool.test_preflight
flutter analyze --no-pub
flutter test --no-pub --concurrency=2
flutter build web --release --no-pub --no-wasm-dry-run --dart-define=BACKEND=true --dart-define=CLOSED_BETA="$beta" --no-web-resources-cdn --output="$connected"
flutter build web --release --no-pub --no-wasm-dry-run --dart-define=BACKEND=false --no-web-resources-cdn --output="$standalone"
if [[ ${1:-} == --release ]]; then
  flutter test --no-pub --dart-define=CLOSED_BETA=true test/connected_test.dart
  flutter test --platform chrome --no-pub test/review_test.dart test/demo_tools_test.dart test/centre_test.dart test/work_coach_test.dart test/studio_test.dart test/retail_metrics_test.dart
  tool/release_chrome.sh
  tool/android_preview.sh --connected https://example.invalid
fi
