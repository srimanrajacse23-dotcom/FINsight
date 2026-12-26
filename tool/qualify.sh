#!/usr/bin/env bash
# Run from this checkout with the development PostgreSQL instance configured.
set -euo pipefail
cd "$(dirname "$0")/.."
(
  cd backend
  if [[ -d .venv ]]; then source .venv/bin/activate; fi
  ruff check app tests recovery_drill.py backup.py showcase.py
  alembic check
  python -m pytest -qs
  python recovery_drill.py
)
flutter analyze --no-pub
flutter test --no-pub --concurrency=2
flutter build web --release --no-pub --no-wasm-dry-run --dart-define=BACKEND=true --no-web-resources-cdn --output=build/connected
flutter build web --release --no-pub --no-wasm-dry-run --dart-define=BACKEND=false --no-web-resources-cdn
