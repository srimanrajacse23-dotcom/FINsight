# FINsight connected Personal ledger

Use synthetic data. This is a local development service. All payment confirmations simulate ledger entries. No payment provider is contacted.

## Starting the configured workspace

This workspace uses Homebrew PostgreSQL 17 on a Unix socket, Python 3.14, Flutter 3.47.9 and Dart 3.13.7. The connected release runs at [127.0.0.1 on port 8018](http://127.0.0.1:8018/). Use that exact host for the cookie and origin checks. Register a new fictional user, then create a bank or cash account. Leave opening balance blank for zero.

If the service is already running, open the URL directly. To restart after a reboot, run these commands from the repository root.

```sh
cd backend
export PATH="$(brew --prefix postgresql@17)/bin:$PATH"
export PGHOST="$PWD/.pgdata" PGPORT=55438
pg_ctl -D .pgdata status || pg_ctl -D .pgdata -l .pgdata/server.log -o "-k $PGHOST -p $PGPORT -h ''" start
source .venv/bin/activate
alembic upgrade head
WEB_DIR=../build/connected uvicorn app.main:app --host 127.0.0.1 --port 8018 --no-access-log
```

## Clean installation on Apple Silicon macOS

Install Flutter and Python 3.14 first. These commands assume a new checkout in a path without spaces. Skip cluster initialization, database creation and secret generation for an existing installation. Preserve the keys across restarts.

```sh
cd ~/Developer/finsight
brew install postgresql@17
cd backend
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.lock
export PATH="$(brew --prefix postgresql@17)/bin:$PATH"
export PGHOST="$PWD/.pgdata" PGPORT=55438
initdb -D .pgdata --auth-local=peer --auth-host=reject -E UTF8
pg_ctl -D .pgdata -l .pgdata/server.log -o "-k $PGHOST -p $PGPORT -h ''" start
createdb finsight
createdb finsight_test
umask 077
test -e .env || sed "s|/absolute/path/to/backend|$PWD|;s/SECURE=true/SECURE=false/;s/^JWT_SECRET=$/JWT_SECRET=$(openssl rand -hex 48)/;s/^POLICY_SECRET=$/POLICY_SECRET=$(openssl rand -hex 48)/" .env.example > .env
alembic upgrade head
alembic check
cd ..
flutter pub get
flutter build web --release --dart-define=BACKEND=true --no-web-resources-cdn --output=build/connected
cd backend
WEB_DIR=../build/connected uvicorn app.main:app --host 127.0.0.1 --port 8018 --no-access-log
```

Open a new window from a separate terminal with `open -na "Google Chrome" --args --new-window http://127.0.0.1:8018/`. For API-only development omit WEB_DIR. Docker was unavailable on the development Mac. The local database cluster uses peer authentication and disables TCP listeners. The development role owns the cluster. Provision a separate least-privilege service role and migration role for deployment.

The tracked dependency ranges are in requirements.txt. requirements.lock records the installed versions. Alembic reads DATABASE_URL from the environment or backend/.env. Keep .pgdata, .env, backups and virtual environments private. No seed runs on startup. Restarting preserves credentials, balances and documents.

## Configuration and clients

| Setting | Behaviour |
|---|---|
| DATABASE_URL | SQLAlchemy PostgreSQL URL with psycopg. Development DB must be named finsight for the test harness. |
| JWT_SECRET | Random signing key. Changing it invalidates access JWTs. Revoke the session rows too when rotating after compromise. |
| POLICY_SECRET | Separate persistent HMAC key for normalized policy number matching. Losing this key breaks duplicate matching. |
| WEB_ORIGIN | Exact trusted web origin without a trailing slash. Serve UI and API together. |
| COOKIE_SECURE | Defaults to true. Set false only for loopback HTTP development. |
| MAX_DOCUMENT_BYTES | Per-image server limit, default 3145728. Flutter also limits to 3 MiB. |
| WEB_DIR | Optional build output folder. Never point this at the repository, backend or data directories. |

Flutter defaults to independent demo mode. Build or run with `--dart-define=BACKEND=true` for connected mode. Web uses the current origin. A standalone Flutter web server needs a same-origin reverse proxy for /api. Native clients require API_URL without a trailing slash or API prefix. Use HTTPS on physical devices and outside local development.

```sh
# Run from the repository root with FastAPI running
flutter run -d chrome --dart-define=BACKEND=false
flutter run -d macos --dart-define=BACKEND=true --dart-define=API_URL=http://127.0.0.1:8018
flutter devices
# Substitute device IDs from the preceding command
flutter run -d "$IOS_SIMULATOR_ID" --dart-define=BACKEND=true --dart-define=API_URL=http://127.0.0.1:8018
flutter run -d "$ANDROID_EMULATOR_ID" --dart-define=BACKEND=true --dart-define=API_URL=http://10.0.2.2:8018
```

Native builds are unverified. Validate platform keychain entitlements, Android backup exclusions, simulator network policies, signing and device storage before distribution. Debug Android permits local HTTP. The macOS sandbox has outgoing network permission. The native refresh credential uses flutter_secure_storage. Web only accepts a rotating HttpOnly SameSite Strict cookie scoped to /api/v1/auth. Access JWTs stay in process memory. The web app has no localStorage token fallback. An expired session returns to login. Logout requires connectivity to revoke the session and expire the cookie. An offline error asks for a retry.

## API inventory

[Interactive API](http://127.0.0.1:8018/docs) and [OpenAPI schema](http://127.0.0.1:8018/openapi.json) describe payloads. GET /health checks database connectivity. All paths below start with /api/v1. Authentication uses a bearer JWT except for registration, login and refresh. Send JSON, including an empty object on web refresh. Native clients send X-Client set to native at login and submit the returned refresh value in the refresh body.

| Resource | Operations |
|---|---|
| auth | POST register, login, refresh, logout and change-password. GET me. Registration creates a Personal profile. Login issues a ten-minute JWT and a rotating refresh credential with a fourteen-day absolute deadline. Password change revokes all sessions. |
| snapshot | GET one consistent Personal ledger including budget periods, payments, goals, schedules and images. |
| accounts | POST, GET list and GET by ID, PUT rename, POST /{id}/archive on an empty account while another remains active. |
| transactions | POST, GET list and GET by ID, PUT with revision and POST /{id}/reverse?revision=N. Query start inclusive, end exclusive, kind, category, account, merchant, status, oldest, offset and limit. Use stable request IDs for retryable creates. |
| budgets | POST current month, GET list, GET and PUT by ID, POST /{id}/archive, GET /{id}/summary. |
| bills | POST, GET list, GET and PUT by ID, POST /{id}/archive, GET /upcoming and POST /{id}/pay with account and stable payment ID. |
| goals | POST, GET list, GET and PUT by ID, POST /{id}/contribute, /complete or /archive and GET /{id}/progress. |
| insurance | POST with optional base64 image, GET list, GET and PUT by ID, POST /{id}/archive. Multipart POST /{id}/document uses field file. GET that path downloads the private image. |
| payments | POST pending review, GET list or by ID, GET /{id}/review and POST /{id}/confirm or /cancel. Repeat confirmation returns existing state. |

Standard list pages default to 50 with a maximum of 200, except the complete budget collection, upcoming bills and snapshot. Use 401 for invalid sessions, 404 for absent or foreign records, 409 for conflicts, 413 for size errors, 422 for invalid inputs and 503 for database failures. Validation responses omit submitted values. Disable access logging to avoid query strings. The application records route templates, HTTP methods and response statuses.

## Implementation and safeguards

The app package separates FastAPI setup in main.py, authentication in auth.py, Pydantic contracts in schemas.py, financial endpoints in api.py, scoped reads and writes in repository.py, accounting in ledger.py and image handling in documents.py. database.py manages request sessions. models.py defines SQLAlchemy Core tables. The initial Alembic revision is 76b3af5f6105.

Users own profiles, sessions, accounts, transactions, budgets with budget_categories, bills, goals, policies with documents and payments. Owner and record ID form composite keys for financial references. Only the verified JWT subject determines scope. A shared user lock protects snapshot reads. Writes take an exclusive owner lock until commit. PostgreSQL rolls back incomplete changes when the session closes. The transaction ledger plus opening balances determines cash. Stored balances are updated atomically and reconciled by the Flutter adapter. A partial unique index prevents duplicate posted settlements. Calendar periods use Asia/Kolkata and timestamptz instants. Monetary values are integer paise.

Passwords use Argon2id. Only a digest of each refresh token is stored. Session checks apply to every protected request. Policy references retain the last four characters and a keyed fingerprint. The original reference cannot be recovered from those fields. PrivateDocuments validates and re-encodes still PNG/JPEG images, limits pixels and bytes, and generates opaque filenames. PostgreSQL BYTEA stores images outside the web root. User-selected filenames are ignored. Cloud storage, document-level encryption and malware scanning are absent. Use fictional documents only.

## Verification

From the repository root, with the local cluster running, execute the following. Tests apply migrations only to finsight_test and create random fictional identities there. They never truncate either database.

```sh
cd backend
source .venv/bin/activate
python -m pytest -q
ruff check app tests
alembic check
cd ..
flutter analyze
flutter test
flutter build web --release --dart-define=BACKEND=true --no-web-resources-cdn --output=build/connected
flutter build web --release --dart-define=BACKEND=false --no-web-resources-cdn
```

## Limits

The full snapshot includes all posted and reversed rows and active policy images. This is intended for small ledgers. Add paginated UI queries and on-demand private image loading before scaling. Archived accounts remain available for historical reconciliation, and the API rejects inactive account writes. Connected mode supports one Personal profile per user. Other profiles remain demo placeholders. Transfers, refunds, password changes and several administrative edits are API-only. There is no bank connectivity, live payment, password recovery, email verification, MFA, rate limiting, offline queue or trained model. Before public exposure add deployment controls, key management, backup and restore drills, independent security review and production monitoring.
