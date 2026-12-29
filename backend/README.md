# FINsight connected Personal ledger

Use synthetic data. This is a local development service. All payment confirmations simulate ledger entries. No payment provider is contacted.

## Planning and statement upgrade

Back up the previous database, stop writes, run `alembic upgrade head` in the activated backend environment and check `alembic check`. Readiness requires revision 1220. The planning and wallet migrations add owner-scoped planning and simulation records and lookup indexes. Downgrading the wallet discards receiving addresses, requests and audit events. Downgrading would discard the planning register. Keep the backup private and follow the documented restore and erasure procedure before serving a recovered database.

All routes below are under `/api/v1` and require the authenticated owner. The [engineering notes](../ARCHITECTURE.md#planning-records-and-statement-integrity) explain what changes cash.

| Route | Purpose |
|---|---|
| GET or POST `/planner/{profile}` | Read the register or append an action with a stable ID. The API explorer lists each action schema. |
| GET `/schedule/calendar` and POST `/schedule/{key}/{action}` | List active and paused occurrences. Pause, resume, skip or end after resolving pending reviews. |
| POST `/transactions/batch/add` | Submit 1–100 manual income or expense entries atomically. Keep IDs identical across retries. |
| GET `/reconcile/{key}?day=YYYY-MM-DD` | Read the end-of-day account balance in paise. |
| GET `/analytics/export` | Supply inclusive start and end dates and optionally category. Narrow the period when the 10,000 row limit is exceeded. |
| POST `/work/merchant/lookup` | Find refundable sales by label, reference or India calendar date, in groups of 20. |
| PUT `/auth/me`, GET `/auth/sessions`, POST `/auth/sessions/end-others` | Update display name, inspect session dates or revoke other sessions. Changing the password revokes all sessions. |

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

The Android native storage probe passed on a disposable API 37 emulator. The offline ARM64 release preview passed cold launch. Connected native distribution remains unverified. Validate platform keychain entitlements, Android backup exclusions, simulator network policies, signing and device storage before distribution. Debug Android permits local HTTP. The macOS sandbox has outgoing network permission. The native refresh credential uses flutter_secure_storage. Web only accepts a rotating HttpOnly SameSite Strict cookie scoped to /api/v1/auth. Access JWTs stay in process memory. The web app has no localStorage token fallback. An expired session returns to login. Logout requires connectivity to revoke the session and expire the cookie. An offline error asks for a retry.

## API inventory

[Interactive API](http://127.0.0.1:8018/docs) and [OpenAPI schema](http://127.0.0.1:8018/openapi.json) describe payloads. GET /health checks database connectivity. All paths below start with /api/v1. Authentication uses a bearer JWT except for registration, login and refresh. Send JSON, including an empty object on web refresh. Native clients send X-Client set to native at login and submit the returned refresh value in the refresh body.

| Resource | Operations |
|---|---|
| auth | POST register, login, refresh, logout and change-password. GET me. Registration creates a Personal profile. Login issues a ten-minute JWT and a rotating refresh credential with a fourteen-day absolute deadline. Password change revokes all sessions. |
| snapshot | GET Personal metadata, attachment identifiers and up to 200 transactions. Continue via snapshot/history. |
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

The connected dashboard opts into server reconciliation for more than 200 transactions. Legacy full-history consumers still assemble all pages. Archived accounts remain available for historical reconciliation, and the API rejects inactive account writes. Connected mode supports one Personal ledger and three work profiles per user. Transfers, refunds, password changes and several administrative edits are API-only. There is no bank connectivity, live payment, password recovery, email verification, MFA, distributed rate limiting, offline queue or trained model. Before public exposure add deployment controls, key management, backup and restore drills, independent security review and production monitoring.

## Milestone 03 intelligence API

Apply `alembic upgrade head` before serving. Revision `1203` adds only insight_history. The owner and deterministic insight fingerprint form its primary key. A saved row holds dated evidence. Dismissal hides that fingerprint for the month. A change in severity or title creates a fresh signal. Live reports are recalculated from the ledger, never from old bookmarks. There is no background financial writer.

All endpoints require the current bearer session. The prefix is `/api/v1`. Use the authenticated Swagger session at /docs to experiment with fictional records.

| Method and path | Inputs and result |
|---|---|
| GET /analytics/overview | period defaults to month. week, quarter, year and custom select other windows. Custom requires inclusive start and end in YYYY-MM-DD, at most 366 days. Returns one consistent comparison, breakdown and chart payload. Current month includes forecast, health, commitments, goals-based recommendations and signals. |
| GET /intelligence/insights | Current visible signals with title, supporting description, confidence, period, creation time, severity, action and saved state. |
| POST /intelligence/insights/{key}/save | Save evidence from an owner-scoped calculation. No client-supplied amounts or text are accepted as evidence. |
| POST /intelligence/insights/{key}/dismiss | Persist dismissal. A changed severity can reappear. |
| GET /intelligence/saved | Historical bookmarks for the signed-in user. Treat saved evidence as dated. |
| POST /coach/query | JSON body `{"question":"What changed last month?"}`. Returns a calculated answer and source. |
| POST /what-if/simulate | JSON body `{"kind":"purchase","amount":1000000}`. Use positive integer paise. Kinds are purchase, unexpected, recurring, commitment, savings, income_gain and income_loss. Returns an explanation and impact values. |

Read [the design and methods](../ARCHITECTURE.md#personal-intelligence-engine) for interpretation. Authentication, the owner lock and scoped SQL queries are reused. The engine selects only relevant posted activity, without tokens, policy numbers or documents. The refund join requires both owner and original expense ID. It aggregates current balances in SQL. It does not issue queries per merchant or transaction. Intelligence queries use the existing owner/date ledger index and calendar windows. The report can still be large when a user has many distinct merchants. Frontend bars start with five rows and expand on demand.

Run `python -m pytest -q tests/test_engine.py tests/test_api.py` from the activated backend environment. The test harness migrates finsight_test. Tests use ephemeral identities, clock-relative expenses and fixed calendar examples. Browser checks use a separate test-server process with DATABASE_URL pointing at finsight_test, WEB_ORIGIN matching its loopback port and WEB_DIR pointing at the connected build. Never seed a personal account with QA transactions.

## Local Ollama and backtesting

Install the updated requirements lock in the backend environment. No schema changes are required. Run the full suite with `python -m pytest -q`. The tests mock Ollama.

For live Coach testing, run Ollama on the backend machine at `127.0.0.1:11434`. Check `ollama list` for a local `gemma3:1b` installation or set `OLLAMA_MODEL` to another installed local name and tag before starting FastAPI. Use local weights only. FINsight does not download models. The HTTP client ignores environment proxies and uses a 12-second timeout. Check the source label to distinguish local inference from fallback.

- Authenticated `POST /api/v1/coach/query` accepts `{"question":"Why?","local_ai":true,"previous":"forecast"}`. Omit previous for the first message. Only explicit true enables inference. Successful plans return answer, explanation, source, topic and follow_up.
- Authenticated `GET /api/v1/analytics/backtest` returns folds, metrics, paired and skipped counts, coverage and a conclusion. See [evaluation methods](../ARCHITECTURE.md#forecast-evaluation).

## Milestone 05 history API

Apply `alembic upgrade head` before running the connected build. Revision 1205 creates forecast_history. Downgrading drops saved observations. Run `python -m pytest -qs` to include the offline classifier comparison.

- `POST /api/v1/analytics/history` saves the first server-calculated observation for today and returns day and created. An empty profile without a score or forecast returns 409.
- `GET /api/v1/analytics/history?page=0` returns dated observations newest first. Actual, error and inside are nullable until measurable.
- `GET /api/v1/analytics/entries?start=2026-01-01&end=2026-01-31&page=0` accepts up to 366 days through today and an optional category. Both lists return items and more, ten records per page.
- `GET /api/v1/analytics/backtest` includes calibration groups. See [daily evidence and drill-downs](../ARCHITECTURE.md#daily-evidence-and-drill-downs).

## Milestone 06 accuracy and cleanup

No additional migration is required. The first page of `GET /api/v1/analytics/history` returns performance with selected months, MAE, RMSE, bias and coverage when data exists. The response also supplies cutoff, the first day of the earliest eligible month. `GET /api/v1/analytics/backtest` adds ranges and per-fold trend bounds.

Authenticated `POST /api/v1/analytics/history/remove` requires day (ISO calendar date), before (boolean) and confirm (true). With before false it removes the named observation. With before true it deletes only observations strictly earlier than day and rejects cutoffs later than the reporting window's start. It returns removed, the number of deleted records. Use fictional data for testing.


## Milestone 07 work API

Use `alembic upgrade head` (revision 1220). The authenticated prefix is `/api/v1/work/{profile}` where profile is business, freelancer or merchant. All writes derive the owner from the active session. A GET returns entries, daily net, six monthly aggregates, recurring target and applicable viewer information.

- POST `/entries` accepts id, label, kind, day (India calendar date), positive amount in integer paise and optional sale ID. Business supports receipt/payment, Freelancer receipt/expense and Merchant sale/refund. Use the original sale ID for a refund. Retry an unchanged request with the same id.
- POST `/target` accepts a positive amount in paise.
- POST `/api/v1/work/business/viewer` accepts email for one registered viewer or null to revoke. The viewer refreshes Business Plan to obtain current shared totals. Already displayed values cannot be recalled. Test with fictional accounts. Email verification and distributed limits remain release prerequisites.


## Release qualification

- GET `/api/v1/work/{profile}?page=0` includes 20 activities, more and six months of totals independent of page. The newest activity comes first. Refresh after concurrent writes.
- Add `lean=true` to a paged snapshot to receive active bill details and pending_id instead of inline payment records. A null ID means no linked pending payment. GET `/api/v1/payments/{key}/review` loads one payment. Always check the pending status, bill ID and amount before confirmation. Multiple reviews for the same bill remain available in payment history.
- GET `/api/v1/snapshot?compact=true&paged=true` returns active bills, their pending reviews and payment_version. Paid schedules trigger server reconciliation even below 201 entries. GET `/api/v1/history/payments` requires version and accepts offset and bills_only. It returns total and at most 20 payments. Encode version as a query parameter. Refresh on 409. The payment review endpoint remains available by ID.
- GET `/api/v1/snapshot?compact=true` returns a summary above 200 entries, with at most ten posted transactions, a version and more set to false. Smaller ledgers retain the full snapshot shape. Deploy the API before updating the web client.
- POST `/api/v1/history/search` reads a page under the authenticated owner. Supply the snapshot version and optional term, kind, category, account ID (account), start, end, oldest and offset. Pagination returns up to 20 transactions, a more flag and the exact filtered total. Offsets beyond the last match return an empty page with the same total. A changed version returns 409. Refresh the dashboard and restart at offset zero.
- GET `/api/v1/snapshot/history?offset=200` continues the initial snapshot. Require the same version across all pages. GET `/api/v1/insurance/{id}/document` streams the selected owner's policy image.
- POST `/api/v1/auth/erase` requires the active session, current password and confirmation field equal to DELETE. This transaction removes all active account records, sessions and viewer references. Restoring an old backup can reintroduce erased rows unless the operator separately tracks and reapplies erasures.
- Hosted workers share PostgreSQL limits. Local processes independently limit requests by client IP in rolling 60-second windows. Login, registration and Coach each allow 30. Business viewer changes allow 15. Erasure and password changes each allow five. A 429 response includes Retry-After. Only local windows reset on restart. Verify trusted proxy configuration before deployment. Hosted registration defaults to closed. Set FINSIGHT_REGISTRATION=open only for an approved open signup deployment.

Run from the activated backend folder with PostgreSQL client tools on PATH and PGHOST, PGPORT and PGUSER set for a local disposable cluster with database creation privileges. The recovery drill creates two unique databases, migrates an empty one, inserts fixtures, dumps and restores them, replays a simulated erasure, checks the retained total and tests fresh versus 31-day archive expiry. It cleans up its own databases. Never point this drill at production.

```sh
ruff check app tests recovery_drill.py backup.py showcase.py measure_history.py
alembic check
python -m pytest -qs
python recovery_drill.py
```

Run `tool/qualify.sh` from the checkout root with the local database settings above, installed dependencies and migrated development schema. The inactive GitHub Actions template at `tool/qualification.yml` describes the same checks for an isolated service. Publishing under .github/workflows requires workflow permission. The local native storage probe uses a random key. Run `flutter run -t tool/storage_probe.dart` only on a disposable emulator. Success prints a fixed marker after a write, read and delete.

## Deep history benchmark

Run `python showcase.py --measure` from the activated backend with the disposable PostgreSQL settings above. This command creates a unique database, seeds 5,000 older Archive rows plus recent activity, measures search at three offsets and adds synthetic pending payments, distinct older categories and future recurring bills in two steps. It checks the posted balance, field counts and ten-entry preview. It drops its database on exit. No browser or web build is required.

The search timer covers in-process HTTP through response serialization. Discard one warm-up and take the median of seven requests per offset. Snapshot size measures uncompressed response bytes. Field sizes use compact UTF-8 JSON. The script prints counts and timings without credentials or ledger contents. Fixture size, cache state and host load affect results. See [measurements](../PROJECT_STATUS.md).

The final benchmark step settles the generated bills against the synthetic account, compares balances and payload sizes for legacy and paged snapshots, and verifies the last page at offset 980. These direct database fixtures run only in the disposable showcase.

The benchmark also measures active schedules with unlinked and linked pending payments. The reconciliation timer wraps the compact calculation including its SQL queries. The snapshot timer covers the entire in-process HTTP request, including authentication, account and schedule reads and serialization. Each profile reports the median of five requests after one warm-up. Compare payload sizes separately from timings. These are local measurements, and simultaneous builds can affect timings.

## Payment simulation API

The authenticated prefix is `/api/v1/wallet`. Use `GET /home` for selectable accounts, recipient lists and demonstration plans. Use `POST /receive` to generate a request, `POST /lookup` to check a code or exact public ID and `POST /contact` to save, favourite or remove a beneficiary. Use `POST /review` with a stable client ID and reuse the existing payments confirm and cancel routes. A repeat submission must use exactly the same body. Responses from lookup exclude email, balances and destination account keys.

`GET /history` accepts term, status and a zero-based page. `GET /receipt/{key}` returns an owner-scoped payment timeline. `GET /incoming/{profile}` pages Personal receipts or Merchant sales. Use the local API explorer for schemas. The demo catalogue is defined in `app/wallet.py`. Amounts are integer paise. Requests support 1, 24 or 168 hours of validity. Do not use real phone numbers or billing details.

## Personal planning and Money centre upgrade

Install the updated pinned dependencies with `python -m pip install -r requirements.lock` inside the service environment. Back up the database and preserve its secrets separately. Upgrade to 1220 before restarting. Dropping the new vault table discards stored documents. A restore needs the original policy secret.

For English receipt images install Tesseract with English language data on the service host, or use macOS Vision through the Swift toolchain when Tesseract is absent. Warm Swift with a synthetic sample before first use. Image processing times out after 12 seconds. Pasted receipt text works without either engine.

All paths use the authenticated `/api/v1` prefix. Use personal, business, freelancer or merchant for the profile.

- `/receipts` provides extract, suggest, check and review. Only the ordinary transaction service posts an expense.
- `/personal-plan` returns debts, recurring obligations and candidates. Explicit actions create subscriptions or fixed instalments, or stop a debt schedule.
- `/insights/{profile}` returns the agenda, active alerts, Coach evidence and cash flow. Use POST for search, read acknowledgements and the separate `/insights/compare` request with `includeAll` set to true.
- `/vault/{profile}` lists or stores documents. GET or DELETE a single document by appending its ID. Use synthetic PNG or JPEG files up to 2,000,000 bytes.
