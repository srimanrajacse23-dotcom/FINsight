# Milestone 09 demonstration and release guide

## Five-minute demonstration

Use the [backend setup](../backend/README.md) with a disposable local PostgreSQL cluster. Set PGHOST, PGPORT and PGUSER to select it and grant database creation there. From the repository root with Flutter packages installed, run

```sh
flutter build web --release --no-pub --no-wasm-dry-run --dart-define=BACKEND=true --no-web-resources-cdn --output=build/connected
cd backend
. .venv/bin/activate
python showcase.py --large
```

Open http://127.0.0.1:8039 in a new Chrome window. Read the generated login file privately at the printed path. Omit the large flag for a smaller fixture. Stop with Ctrl+C. The launcher drops its unique database and removes the temporary login on graceful shutdown. After a machine crash, check for orphaned fs_show_ databases before repeating.

1. Sign in and compare Personal cash flow with the Transactions list. Show how a posted entry differs from an unpaid commitment.
2. Ask Coach “How much might I spend by month-end?” The showcase requests an unavailable model. Explain the calculated estimate, range and historical assumptions. No model download is needed.
3. Switch to Business and show ₹710 net receipts. Compare Freelancer and Merchant activity. Return to Personal and sign out.

### Questions for the viva

- **Can an AI reply change a balance?** Ledger commands validate ownership and amounts. The optional text interpreter has no ledger write command.
- **How is forecast accuracy checked?** Compare earlier forecasts to closed months. Report the sample count with errors and interval coverage. Synthetic examples cannot establish performance for real households.
- **Why measure heap after pagination?** The browser now requests a bounded preview on large ledgers. Check retained memory separately from sampled peak usage and verify how many requests reached the server. See [measured results](../PROJECT_STATUS.md).
- **What happens after an old backup is restored?** The restore tool replays independently stored erasure requests and invalidates sessions before returning the new database name.

## Hosting rehearsal

Use a separate staging host with synthetic data. Install the locked backend dependencies and migrate the target schema. Supply DATABASE_URL, JWT_SECRET and POLICY_SECRET privately as described in the backend guide. Set WEB_DIR to the absolute connected build directory, FINSIGHT_DEPLOYMENT=hosted, COOKIE_SECURE=true, WEB_ORIGIN to the exact HTTPS origin without a trailing slash and ERASURE_DIR to a durable private absolute directory (0700) outside database and archive storage. Bind uvicorn app.main:app to 127.0.0.1 port 8018 with --no-access-log. Allow forwarded headers only from the local proxy. Set FINSIGHT_HOST to the matching DNS name for the supplied Caddyfile. Verify TLS, blocked foreign origins, secure cookie rotation and logout on the target. The templates have not been installed on a public host.

## Archive and recovery

Use one independent journal per database. Protect and replicate it separately, including the hidden .journal-id. Keep the policy encryption key available independently. Use encrypted storage for archives and journal. Archives contain sensitive data.

The Linux service assumes /opt/finsight, a finsight OS user, a private /var/backups/finsight directory and PostgreSQL client binaries on PATH. Set PGHOST, PGPORT, PGUSER, PGPASSFILE and the same ERASURE_DIR in /etc/finsight/backup.env with restricted permissions. Install both units under /etc/systemd/system and enable finsight-backup.timer with systemctl enable --now after daemon-reload. Run the service once and monitor failures. Each successful dump checks its table of contents and expires matching archives aged at least 30 days by modification time. Missed runs delay expiry. Check for interrupted partial files.

With writes stopped, point PostgreSQL client variables at an isolated compatible cluster with database creation rights. Run `python backup.py restore /absolute/path/to/archive.dump` from the activated backend using a trusted, unmodified dump and the latest journal. Verify journal continuity independently. Filename matching alone cannot detect missing markers. Verify removed accounts, sessions, totals and documents before switching DATABASE_URL. Never serve a raw restore. Keep the source offline for rollback and replay any later erasures before reopening. Run recovery_drill.py regularly against a disposable cluster.

## Android and release gates

Set JAVA_HOME to JDK 21 and ANDROID_HOME to the SDK. Run tool/android_preview.sh with build tools 36.0.0 or set BUILD_TOOLS. The offline ARM64 APK uses a separate .preview identity and a disposable signing key. A later preview needs a fresh install. For distribution leave FINSIGHT_PREVIEW unset and inject FINSIGHT_KEYSTORE (absolute path), FINSIGHT_KEY_ALIAS, FINSIGHT_STORE_PASSWORD and FINSIGHT_KEY_PASSWORD from protected storage. Build with flutter build appbundle --release using the intended environment. Verify the signing certificate against the registered identity and test upgrades before publishing.

Keep release tags on hold until the hosted workflow runs successfully for the candidate SHA, deployment and recovery are exercised on staging, distribution credentials are verified and targeted native platforms pass qualification. The workflow template in tool/qualification.yml needs GitHub workflow write permission to install under .github/workflows.

## Milestone 10 local staging rehearsal

Use the connected release and the same disposable PostgreSQL setup as the showcase. With Caddy 2 and OpenSSL 3 on PATH, run each command in its own terminal at the checkout root.

```sh
backend/.venv/bin/python --version
(cd backend && .venv/bin/python showcase.py --port 8039)
(cd backend && .venv/bin/python showcase.py --port 8040 --proxy-port 8443 --large --history)
tool/stage_local.sh
```

The proxy uses the deployment upstream with a temporary loopback certificate. No system trust installation is needed. With Chrome installed and playwright-core available to Node, pass the certificate and the two generated login file paths printed by those processes in this order.

```sh
node tool/profile_chrome.cjs "$CERT" "$SMALL_LOGIN" "$LARGE_LOGIN" --history
```

The script launches visible Chrome with an exception scoped to the temporary certificate key. It samples JS heap during sign-in until two seconds after analytics loads. It checks snapshot sizes, continuation counts, browser errors, HSTS, refresh cookie attributes, rotation on narrow-screen reload, two disjoint stress ID search pages, the exact last 20 IDs on page 250, return to page one and sign-out. The history flag checks three payment pages containing 41 completed schedules and one pending review. Use a fresh showcase before manual payment tests. The click coordinates assume the default text scale and English layout. Use only the generated credentials. Stop all three terminals with Ctrl+C when done.

For Android use a disposable emulator with the small showcase running. Replace the serial with the one shown by adb devices.

```sh
flutter build apk --debug --dart-define=BACKEND=true --dart-define=API_URL=http://127.0.0.1:8039
adb -s emulator-5586 reverse tcp:8039 tcp:8039
adb -s emulator-5586 install build/app/outputs/flutter-apk/app-debug.apk
adb -s emulator-5586 shell am start -n com.finsight.app.finsight/.MainActivity
```

Sign in with the small fixture, stop and reopen the app to check session restoration, then log out. Remove the port mapping with adb reverse --remove tcp:8039 on that emulator. Release Android continues to disallow cleartext. The CI template also describes connected debug compilation on Android, iOS simulator and macOS. Apple compile jobs use a reserved invalid host and cannot validate a live session.

## Active review rehearsal

From the activated backend, run `python showcase.py --large --reviews --port 8042` and use the printed temporary sign-in file at http://127.0.0.1:8042. The fixture adds twenty linked pending payments and retains the original Phone bill. In Pay move to the second group of bills, open Service 11 and check the account and ₹1.00 amount. Dismiss to keep it pending or confirm the simulation. After confirmation expect twenty active bills and a ₹1.00 reduction in balance. Stop the fixture with Ctrl+C.

## Milestone 16 staging checks

Install finsight.service alongside the backup units on Linux. Supply the hosted settings above in a root-only /etc/finsight/web.env and set ERASURE_DIR=/var/lib/finsight/erasure. Create that directory owned by finsight with mode 0700 on storage independent of the database. Publish only Caddy. Preserve the public Host header and use a canonical origin without an explicit default port. The service binds loopback on port 8018.

After migration and startup run `tool/verify_staging.sh https://your-staging-host`. For the local proxy pass https://127.0.0.1:8443 and the printed temporary certificate path as the second argument. The probe checks readiness, security headers and rejection of a foreign origin. Readiness requires schema head 1220 and hosted journal access. Update the expected revision with the next migration. Keep traffic off a failed candidate and restore the previous compatible release.

Use `tool/android_preview.sh --connected https://your-staging-host` with a publicly trusted test endpoint for the disposable arm64 preview. The workflow template uses example.invalid only for compilation and signature verification. Do not distribute this build as a store release.

## Phase 15 production rehearsal

Keep the first rollout closed and use synthetic records. Registration defaults to closed under hosted mode. Issue synthetic test accounts privately, one per tester, and revoke them after the pilot. Build with BACKEND=true and CLOSED_BETA=true as in tool/qualify.sh --release. The matching connected Android preview also hides registration. The browser uses its own origin. Only an approved signup rollout should set FINSIGHT_REGISTRATION=open and rebuild without CLOSED_BETA.

### Prepare staging and monitoring

1. Create separate staging and production infrastructure. Use separate managed databases, keys and journals. Verify TLS to the database, least privilege, restricted inbound access, off-host encrypted backups and expiry. Test restore and erasure replay before admitting any users. Drain writes and take a backup before Alembic upgrades. Revision 1220 creates the rate window table. Check migration drift.
2. Configure the service and proxy as above. Confirm that separate workers see the same client address through the proxy, that credentials persist across restarts, and that client-supplied forwarding headers cannot override that address. Check limits from two workers and simulate a database outage on staging. Verify 503 handling and recovery.
3. Install finsight-probe.service and finsight-probe.timer on the Linux host. Set only WEB_ORIGIN in /etc/finsight/probe.env. Enable the timer and route failed units to the on-call system. Test a failed probe and recovery. Check response logs by request ID. Alert on failed backups, sustained 5xx, elevated latency and disk or connection pool exhaustion. Keep secrets and user records out of monitoring.
4. Run tool/verify_staging.sh against staging. Confirm access to the private pilot, blocked public registration, session expiry and sign-out in a separate browser. Repeat with a mobile device and screen reader. Test large text, keyboard navigation, camera denial, biometric fallback, poor connectivity and receipt printing. Record OS, browser, candidate SHA, result and owner.

### Deploy a compatible release

Use a trusted, drained Linux host. Prepare root-owned immutable directories /opt/finsight-releases/<full-commit-sha> containing that revision's backend, installed backend/.venv, tool directory and the verified beta artifact under build/qualified. Validate artifact provenance against the approved successful workflow run. The release.txt marker confirms identity only. Set WEB_DIR=/opt/finsight/build/qualified. Bootstrap /opt/finsight as a symlink to a known good release of the same schema, with its own release.txt. The earlier 1219 readiness check cannot serve as a fallback for 1220.

From a trusted checkout run `python3 tool/promote.py FULL_SHA https://staging.example.org` with the target origin. The tool locks promotion, validates both trees, atomically switches the symlink, restarts the service and checks the served identity and HTTPS probe. Failure restores the old link and rechecks it. A failed fallback requires manual intervention with traffic still drained. This tool never migrates or rolls back databases. Rehearse a failed candidate on staging. Run the same command with the prior SHA for a planned rollback. Verify the actual active link and readiness after host interruption.

### Pilot and go-live decisions

Have testers reconcile a Personal transfer, settle a Business invoice, bill Freelancer time and return a Merchant sale with fictional funds. Confirm unchanged balances on cancellation. Collect feedback without raw financial data. Record defects, accessibility findings, consent and explicit acceptance per platform. Block release for mismatched balances, privacy failures, crashes, failed recovery or missing sign-offs.

Before promotion record security, privacy, infrastructure and product approvals, CI URL, verified SHA, signed artifact identity, staging results, recovery evidence and rollback owner. Release only approved platforms. Keep real payments disabled. After rollout repeat HTTPS and session checks, monitor error and latency changes, and restore the previous compatible release if acceptance fails. Tag only the verified deployed revision.

### Provision a synthetic tester

Use an isolated pilot database with FINSIGHT_DEPLOYMENT=hosted and explicitly set FINSIGHT_REGISTRATION=closed. In a private operator terminal with recording disabled, run `python beta_account.py` from backend after applying the migrations. Verify the target before typing CREATE. This inserts one fictional user through the normal registration function and prints the random credentials once. Store them securely and ask the assigned tester to change the password before entering synthetic records. Rotation is manual. Never send credentials in issues, logs or screenshots. Erase each disposable account through Settings at pilot close.

## Package and rehearse a closed pilot

From a trusted checkout run `tool/package_release.sh`. It builds the committed HEAD from a clean export with closed registration and the same-origin backend. The archive and SHA-256 checksum are under `build/releases/`. Verify the full commit against the approved ref and compare the checksum with a trusted independent copy. The checksum alone cannot establish authorship. Only unpack a trusted archive.

The package contains the connected web build, application, migrations, locked dependency list, provisioning and backup commands, deployment units and operator tools. Install Python 3.14 and the locked dependencies in a dedicated environment. Keep operational configuration outside the archive. For a rehearsal, activate that environment on a nonproduction machine with PostgreSQL tools, OpenSSL and curl available. Run the extracted `tool/rehearse.sh` as an unprivileged user. It needs free loopback port 8467. It creates a private temporary PostgreSQL cluster, migrates it, starts two workers, exercises HTTPS and readiness, stops its own database, checks four 503 responses and verifies recovery. It removes its temporary data on exit. This test uses direct TLS. Test the actual reverse proxy, DNS and ingress separately.

The web service runs `tool/preflight.py` under the service identity before starting. Install this script in the rollback release too, or restore its original service unit when rolling back. Use the following settings in the service environment.

- Explicitly set FINSIGHT_DEPLOYMENT=hosted, FINSIGHT_REGISTRATION=closed and COOKIE_SECURE=true. Leave FINSIGHT_DEMO_ADMINS unset.
- Use a lower-case HTTPS WEB_ORIGIN without a path or explicit default port. Set WEB_DIR=/opt/finsight/build/qualified. Keep ERASURE_DIR private, writable and separate from the served directory.
- Supply independently generated JWT_SECRET and POLICY_SECRET from protected storage. Retain keys for existing encrypted data.
- Set DATABASE_URL to a postgresql+psycopg URL for the finsight database, matching the backup service. A local socket or loopback is supported. For a remote database set sslmode=verify-full and configure its trusted CA. Check the actual backup destination separately.

Follow the staging and promotion sections above. A successful local rehearsal does not authorize public traffic.
