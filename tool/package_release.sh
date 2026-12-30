#!/usr/bin/env bash
# Build from a clean export so ignored development files cannot enter the archive.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
sha=$(git rev-parse HEAD)
dest="$PWD/build/releases"
mkdir -p "$dest"
tmp=$(mktemp -d "$dest/.stage.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/src" "$tmp/$sha"
git archive "$sha" pubspec.yaml pubspec.lock lib web | tar -x -C "$tmp/src"
git archive "$sha" backend/app backend/migrations backend/alembic.ini \
  backend/requirements.lock backend/backup.py backend/beta_account.py \
  deploy tool/rehearse.sh tool/preflight.py tool/promote.py tool/verify_staging.sh | tar -x -C "$tmp/$sha"
(
  cd "$tmp/src"
  flutter pub get --enforce-lockfile
  flutter build web --release --no-pub --no-wasm-dry-run --no-web-resources-cdn \
    --dart-define=BACKEND=true --dart-define=CLOSED_BETA=true --output=build/qualified
  printf '%s\n' "$sha" > build/qualified/release.txt
  mkdir "$tmp/$sha/build"
  mv build/qualified "$tmp/$sha/build/"
)
cd "$tmp"
export COPYFILE_DISABLE=1
chmod -R a+rX "$sha"
tar -czf "$sha.tar.gz" "$sha"
shasum -a 256 "$sha.tar.gz" > "$sha.tar.gz.sha256"
mv "$sha.tar.gz" "$sha.tar.gz.sha256" "$dest/"
echo "Closed pilot package $dest/$sha.tar.gz"
