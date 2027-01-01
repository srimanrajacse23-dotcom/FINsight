# FINsight project status

The sign-in banner and phone profile picker use the dashboard landscapes. Coach chat includes a motion-aware reply indicator, a compact keyboard layout and a return-to-latest control. Conversation retention and API consent rules are unchanged.

Money Centre now includes a date grid with entry counts, selection and a compact scheduled-day view for larger text. Cash-flow charts highlight the selected period and reveal each metric with a reduced-motion alternative.

Four Flutter-painted scenes now sit behind dashboard balances. Each uses a separate repaint boundary, capped pointer movement and a finite entrance. Controls retain their position. Action tiles use tinted gradient icons and a staggered entrance.

Dashboard Trends uses Money Centre monthly reports on demand across all four profiles. Merchant outflows include refunds and operating costs. Card masking hides the target, progress and Trends entry on work cards while other dashboard sections stay visible.

The shared dashboard provides mobile search and confirmed sign-out in Account settings. Planning and work shortcuts adjust to text size. Money centre, planning and payments use theme-aware contrast. Loading and retry panels cover accounts, business books, studios, registers and profile activity.

New connected simulations vary store visits, delayed returns, client jobs and costs, project stages and stock demand. The demo walkthrough offers monthly comparisons with totals hidden initially. Existing demo groups retain their records until the host chooses to reset.

Development branch — `feature/payment-ecosystem`, tracking `origin/feature/payment-ecosystem`. The integrated Personal application checkpoint `5511f6c` builds on `f3b87c5`. Use `git log -1 --oneline` for the current tip.

## Four-profile end-to-end qualification

Chrome used disposable data and a separate browser session for each profile. Business and Freelancer used the same demo identity in separate sessions. The release run checked 20 destinations, financial review totals, pagination, session rotation and logout. The shared demo exercises are repeatable with the [Chrome test instructions](README.md#repeat-the-four-profile-chrome-checks).

| Area | Browser checks |
| --- | --- |
| Personal | Post ₹43.21, reconcile the wallet, find the entry in history, reverse it and verify the original total. Page history, change report periods, open forecast accuracy, budgets, bills, goals, insurance, loan planner, net worth, virtual gold, receipt intake and personal planning. Check balance visibility and spending analysis. |
| Merchant | Navigate overview, people, products, stock, sales, closing and insights. |
| Business | Navigate overview, people, invoices, statements and journal. Open payroll and operations. |
| Freelancer | Navigate overview, clients, projects, time, invoices and insights. Open proposals and retainers. |
| All work profiles | Switch main and reserve accounts, open and cancel five financial forms, and ask Coach about income. |
| All profiles | Check for residual sign-in fields, navigate six Money Centre sections, visit account settings and sign out. |
| Three concurrent sessions | Reconcile synthetic settlements and retry handling for three receiving profiles through browser API calls. Observe automatic refresh, Merchant reconnect and a recent gold quote. |

Sign-in now finalizes the browser autofill context. Monthly and category budget meters expose the same percentage as the ledger, including over-limit values. The monthly summary wraps large amounts at narrow widths. The insurance decoder test uses an embedded PNG so it runs in Chrome.

Flutter analysis was clean and all 186 tests passed. Chrome ran the widget and unit suites in batches, including 26 design and Personal checks after the final budget layout fix. All 87 backend tests and 16 closed-beta tests passed. The existing Starlette deprecation warning remains. The recovery drill, three promotion tests, standard backend Ruff check and Alembic drift check passed. The demo server was shut down after verification.

These checks combine UI navigation, browser API assertions, widget tests and backend tests. Opening or cancelling a form does not verify every submission. Device camera, microphone, print dialogs, native builds, real payment providers and a live Ollama response were outside this run.

## Shared interaction and accessibility pass

The app theme now applies page transitions, button press feedback, navigation controls, form styling, tabs, switches, cards and calendar styling across profiles. The native Apple transition remains in place during normal motion. With reduced motion enabled, routes render directly. The back button remains available. All 36 existing dialog calls and the three additional dashboard and spending sheets use shared motion preferences. The profile sheet keeps its existing accessible timing.

Twelve determinate progress bars now animate independently of their numeric labels. Workspaces, operations, accounts, reports and Money Centre use short transitions on selection changes. Business, Freelancer and Merchant metrics wrap long values. Section headings have accessibility semantics. No backend, authentication or financial logic changed.

Flutter analysis and 184 tests passed, including an iOS edge gesture, enlarged totals and reduced-motion progress. Standard backend lint, migration drift checks and 87 backend tests passed with the existing Starlette deprecation warning. Connected and shared demo web releases built. Chrome release checks opened all five destinations per profile, reconciled review totals and verified archive pagination, refresh and logout. A separate shared demo Chrome window captured 12 distinct views per profile, including all six Money Centre sections and settings. Browser coverage uses synthetic data. Native device haptics, frame timing and exhaustive feature permutations remain unverified.

## Mobile interaction refinement

The mobile dashboard uses a safe-area-aware dock with a moving selection highlight. Profile switching on connected phones opens a dismissible sheet with an active checkmark. Desktop keeps the popup. Tab and profile changes request selection haptics on supported devices. Payments give the QR scanner visual priority. On iOS scroll views default to keyboard dismissal on drag. No changes to payment logic or stored records.

Analysis and all 181 Flutter tests passed. Connected and shared demo web releases built. Chrome checks covered responsive layouts, all four profiles, 20 destinations, paged search and logout. Both runners completed assertions but stalled on shutdown and were stopped manually. Flutter widget tests cover profile selection, cancellation and an iOS platform variant with bottom and top insets. Xcode and an iPhone were unavailable, so physical haptics, native rendering and frame pacing remain unverified.

## Interface and motion refresh

Shared typography, tabular amounts, navigation, profile menus, action feedback and illustrated sign-in now use the same forest, ivory and gold palette. The Personal balance and work summaries use a painted surface. Business, Freelancer and Merchant have selectable monthly inflows and outflows with a report shortcut. Entry motion respects reduced motion and preserves the active route and input state. No schema, account or transaction logic changed.

Flutter analysis and 179 Flutter tests passed. Backend qualification passed 87 tests, the standard Ruff scope and Alembic drift detection. The existing Starlette warning remains. A wider Ruff scan found three import-order issues in unchanged migration files. Both connected and shared demo web releases built. Chrome checks used fictional records at 320, 390, 820 and 1200 pixels, including reduced motion. Physical-device frame timing remains unmeasured.

## Phase 15I · Shared mobile demo

Local qualification covered 177 Flutter tests, 87 backend tests, Flutter analysis, Ruff and Alembic drift checks. The existing Starlette TestClient deprecation warning remains. Gold tests cover unit conversion, rounding, price validation, stale and unavailable states, review controls and the separation of claims from gold activity. QR tests cover pending, offline, expired and settled states.

The disposable HTTPS demonstration uses three independent Chrome windows at mobile viewport sizes. Sign-in and navigation use the UI. The harness submits simulated orders through authenticated requests from each browser, checks the payer balance and receiver ledger, and waits for the receiver's automatic refresh. It checks merchant sales, Business invoice balances, Freelancer settlements, foreign request access, duplicate confirmation, a live INR quote, reconnection and web publication. All three windows saw the new release marker. Merchant reloaded and resumed its authenticated session. Actual phone cameras, device trust, LAN connectivity and background behavior still need a physical rehearsal. No production deployment.

To repeat, start tool/phones.sh in a private terminal on loopback. In a second terminal with playwright-core resolvable run `node tool/three_phones.cjs CERT_PATH ACCOUNT_FILE --publish` using the two paths printed by the launcher. The test requires a reachable quote feed, creates simulated payments and publishes a local build. Use fresh accounts for each run.

## Phase 15A–15H release preparation

See [release gates](DEVELOPMENT_ROADMAP.md#phase-15-release-gates) and the [rehearsal procedure](deploy/README.md#phase-15-production-rehearsal). The application remains a simulation for fictional information. Hosted approval and public launch are outstanding.

Revision 1220 adds rolling PostgreSQL rate windows for hosted workers. Public signup defaults to closed in hosted mode. The operator can provision individual synthetic testers. The connected release qualification build now uses the private beta sign-in screen. The local development build retains signup.

- A private backup preceded the local schema upgrade. Alembic check reported no drift. All 85 backend tests passed with the existing TestClient deprecation warning. Four out of 24 competing calls were admitted against a four-request quota.
- 170 Flutter tests passed, 16 connected tests repeated with CLOSED_BETA=true, analysis clean, both web releases built. The recovery drill restored 12,500 paise, replayed erasure and expired the aged archive.
- Loopback Caddy 2.11.9 passed HTTPS readiness, headers, origin and authentication probes. Public signup returned 403 while closed. Three isolated filesystem tests passed for promotion, rollback and mismatched identity using a simulated restart. Actionlint passed on the qualification template.
- 16 Flutter tests repeated in Chrome. Separate HTTPS Chrome window opened 20 destinations, reconciled four reviews, returned 40 unique archive records and passed refresh rotation and logout. The bounded loopback test issued 80 requests across eight threads with distinct response IDs. Median 50.8 ms and p95 71.0 ms cover readiness, health, denied profile access and closed signup only.
- The ARM64 preview passed apksigner and installed on a read-only Android API 37 emulator. After a Pixel Launcher timeout was dismissed, FINsight responded to an empty login with inline validation. The preview uses disposable signing and an inactive endpoint. No native authenticated flow was verified.
- The monitoring units, actual Linux service restart, external alert delivery, managed backup retention, proxy trust across multiple hosts, production load, hosted CI, Apple builds, physical devices, independent review, tester approval and signed distribution require external verification. No public deployment or tag.

## Phase 14 local release qualification

Local qualification ran against revision 1219 on 28 December 2026. The checks ran individually, with the same release settings documented in [the runner](README.md#phase-14-release-qualification).

| Check | Observed result |
| --- | --- |
| Flutter | 170 tests passed including accessibility checks, 16 of them also passed on Chrome, analysis clean, locked dependencies resolved, connected and standalone releases built |
| FastAPI and PostgreSQL | 82 tests passed, Ruff and pip check clean, no Alembic drift. The Starlette TestClient deprecation warning remains |
| Android ARM64 | Connected release preview compiled and passed apksigner with a disposable identity and an inactive example.invalid endpoint |
| Data recovery | Restored 12,500 paise, replayed a synthetic erasure and expired an aged backup in disposable databases |
| Chrome | Separate loopback HTTPS window at 1200 × 820 and 390 × 844. All 20 mobile destinations opened. Four reviews reconciled against monthly reports, and two archive pages contained 40 distinct items |
| Session and isolation | Secure HttpOnly SameSite Strict refresh cookie rotated on reload and cleared on logout. Hosted mode rejected demo generation. Checks covered foreign origins, required sign-in, private exports, malformed sizes and rate limits |

The stress fixture added 5,000 older entries. Chrome loaded ten recent transactions with no full history page requests at initial load. The sampled JavaScript heap rose from 15.5 MiB to a peak of 27.1 MiB and retained 22.3 MiB after collection. On this development machine, median API search times at offsets 0, 2,500 and 4,980 were 48.78, 56.44 and 42.24 ms respectively. With 1,001 active bills and 1,000 linked reviews the measured snapshot took 128.46 ms. Concurrent builds affected these local samples. Production performance remains unmeasured.

The release candidate uses simulated financial operations. A production decision still needs a managed staging environment, proxy and retention checks, physical camera and biometric tests, Apple builds with full Xcode, distribution credentials and hosted CI. The Actions configuration remains a template. No deployment or release tag is implied.

## Phase 13.5 · financial review and usability

One combined change across the four connected profiles. See [Financial review](README.md#financial-review) and [review calculations](ARCHITECTURE.md#financial-review-and-simulation-controls). The new controls share the existing ledgers and the optional simulation namespace. Release qualification remains open.

Verification included 170 Flutter tests, 78 backend tests, static analysis, Ruff, Alembic drift check, connected and standalone web releases, and an Android arm64 debug build with APK signature verification using JDK 21. Native packaging was compile-only with no configured API endpoint. The existing Starlette test client deprecation warning remains. Isolated Chrome checks at 390 × 844 and 1200 × 820 included all four reviews, demo generation, reset and restoration, opt-in search, PDF preview, ledger download, presentation, masking, theme and freelance pricing. A separate 5,000-entry archive check exercised paged search. Device authentication, live device scanning, offline speech packs, installed Ollama alternatives, system printing and Apple builds need separate hardware or runtime checks. Review preferences and masking apply to that screen, and the cover is session-only. Unencrypted JSON covers core ledgers only.

## Advanced Demo Tools

See the [account settings workflow](README.md#advanced-demo-tools) and [isolation and table coverage](ARCHITECTURE.md#isolated-six-month-simulations). The rolling simulation is an optional local and showcase feature. Hosted access is disabled. Schema 1219 remains unchanged in the original workspace.

The 28 December 2026 sample included 292 Personal and counterparty transactions, 291 work entries, 732 planning and operations records and 12 forecast snapshots. Counts vary with the generation date. Checks passed for 166 Flutter tests, 77 backend tests, analysis, Ruff, migration drift and the connected web build. A separate Chrome window exercised confirmation, cancellation, all 20 profile tabs, reports, reload and clearing to the original balance. The API tests cover isolation, idempotence, rollback, balance reconciliation and stale workspace rejection. The existing Starlette TestClient warning remains.

## Work profiles · Phases 11 through 13

[Merchant deliveries and checkout](README.md#merchant-deliveries-and-checkout) and [Work Coach](README.md#work-coach) extend the connected app. The schema remains at 1219. Read the [operating limits](ARCHITECTURE.md#retail-order-state-and-work-diagnostics) before interpreting short backtests or stock variances.

Verification passed 164 Flutter tests, 75 backend tests, static analysis, Ruff, Alembic drift checks and both web builds. Chrome covered 147 tests across runs. The broad run passed 146 and failed one incomplete stock fixture. All five retail metrics tests passed on Chrome after adding the missing empty document collection. The Personal file with native file access ran in the Flutter VM suite. The existing Starlette TestClient warning remains.

A separate Chrome window with disposable data covered receipt of 5 out of 12 ordered units, ₹50 change for ₹200 tendered on a ₹150 sale, and a one-unit shelf shortage at ₹40 cost. A Merchant scenario changed ₹480 to ₹609.75 without posting. The seeded forecast showed ₹460 net and two rolling tests. Business and Freelancer showed their own evidence. Both an unavailable model and a local Gemma response were exercised.

The 12-prompt development benchmark includes rule-covered and unmatched questions. With the 2048-token work configuration, gemma3:1b scored 8/12 alone and 12/12 with routing. gemma3:4b scored 9/12 alone including one timeout and 11/12 with routing. The small synthetic set was used during development and cannot establish general accuracy. The default stays gemma3:1b and local classification is opt-in.

## Business and Freelancer · Phases 9 and 10

See [payroll and client work](README.md#payroll-and-client-work) and [operating workflows](ARCHITECTURE.md#operating-workflows). Verification passed 161 Flutter tests, a 41-test Chrome subset, 72 PostgreSQL API tests, Flutter analysis, Ruff, Alembic drift checks and both web release builds. Starlette still reports the existing TestClient deprecation warning.

A separate Chrome window with disposable data covered desktop navigation and phone-sized payroll approval, departmental results, proposal acceptance and retainer invoicing. A second run showed ₹2,500 for a ₹2,000 retainer with one extra hour at ₹500 and withheld the next issue action until the new month. Review is owner-operated. Physical-device and hosted verification remain open.

## Work profiles · Phases 7 and 8

The [connected navigation guide](README.md#connected-workspaces) covers the new tabs, account management, receipt review, CSV matching, balance checks and monthly limits. Existing work registers feed the account views. Schema 1219 remains current. See [accounting boundaries](ARCHITECTURE.md#work-accounts).

Local verification passed 159 Flutter tests and 69 backend tests. A 39-test subset passed in Chrome. Flutter analysis, Ruff, Alembic drift checks and both web release builds passed. The backend retains a Starlette TestClient deprecation warning. A separate Chrome window with disposable records covered desktop Business and phone layouts across all three work profiles. Matching a ₹252 receipt kept the ₹458 Main balance unchanged. A ₹100 internal transfer preserved ₹958 total funds. A Merchant expense of ₹80.25 left ₹119.75 of a ₹200 budget and a ₹249.50 count against ₹249.75 recorded a −₹0.25 difference.

Physical-device and hosted qualification remain open. Simulated transfers stay within a single profile. Statement review uses the documented CSV layout and requires manual confirmation.

## Personal and shared services · Phases 5 and 6

The [connected workspaces](README.md#connected-workspaces) now include Personal receipt review and planning, plus a Money centre for each profile. Update the backend dependencies and migrate to 1219 before serving the rebuilt client. Keep the existing policy secret available for vault reads.

Local qualification passed 155 Flutter tests and 66 PostgreSQL backend tests. A 26-test subset also passed in Chrome. Flutter analysis, Ruff, Alembic drift checks, dependency checks and both release web builds passed. Starlette reports a TestClient deprecation warning.

A separate Chrome window used synthetic accounts and the release bundle at desktop and phone sizes. Checks covered macOS Vision extraction, confirmation, duplicate warning, loan and subscription scheduling, reserve target creation, calendar, persisted read state, audit search, comparison, Coach evidence in all profiles and vault upload, viewing and deletion. A ₹1,100 instalment plus a ₹150 renewal reduced the fixture’s safe amount from ₹4,250 to ₹3,000. No real provider was contacted. Linux OCR, physical devices and hosted deployment still need qualification.

## Freelancer and Merchant expansion · Phases 3 and 4

The connected release includes **Freelance studio** and **Retail desk**. The original project and product registers share the same data. See [workspace instructions](README.md#connected-workspaces) and [accounting rules](ARCHITECTURE.md#freelancer-and-merchant-workspaces). These phases shipped on revision 1218.

Verification covered 148 Flutter tests and 50 backend tests. A subset of 34 Flutter cases also ran on Chrome. Static analysis, Ruff, Alembic drift checks, and both demo and connected web builds passed. The backend suite reports an existing Starlette TestClient deprecation warning.

Separate installed Chrome windows used disposable records at 1200 × 820 and 390 × 844. A 90-minute session billed at ₹120.50 per hour produced ₹180.75. A partial receipt of ₹80.75 left ₹100. A two-line ₹100 sale with ₹10 off and 5% tax closed at ₹94.50. Its full return restored both stock counts. Another run confirmed independent payer and recipient sessions, ₹94.50 and ₹55 invoice requests, QR-linked closing, supplier receipt, thumbnail upload, and refreshed balances. Chrome automation rendered the invoice and receipt sheets to PDF. The tests used QR request strings for settlement. Physical scanning, native device builds and the system print dialog were outside this pass.

Payments are simulated. The posted return workflow covers full settled bills. Record customer reimbursement separately. Inventory age and demand are estimates. Closing is repeatable, and the workspace loads the owner’s register in memory. High-volume performance and native qualification remain open.

## Business expansion · Phase 2

Open **Business → Business books · Invoices & reports** in connected mode. Add contacts in People. Create or revise an invoice draft, issue it and record partial receipts. The invoice also provides a single-use QR request, credit notes, printable records and a copy-only overdue reminder. Record vendor expenses as payables and classify direct costs separately from overheads. Statements and Journal show the resulting postings. The original cash dashboard and invoice register remain available.

All 138 Flutter and 45 backend tests passed. Flutter analysis, Ruff, schema drift checks and connected and demo web builds passed. The automated checks cover invoice lifecycle rules, cross-owner denial, repeat payment attempts, QR settlement, reconciliation, forecasts, overdue boundaries and break-even rounding. A standalone installed Chrome window used disposable records at 1200 × 820 and 390 × 844. Checks included customer and vendor creation, invoice editing and issue, bank and cash settlement, credits, QR display, cash warnings and statement totals. Chrome rendered the generated invoice sheet to PDF through automation. The operating system print dialog and native device builds were outside this pass.

This is an educational simulation. PDF output uses the browser print flow. Reminders require user action. Forecasts are descriptive estimates. The journal is generated from supported activity. See [assumptions and limits](ARCHITECTURE.md#business-books).

## Payment ecosystem · Phase 1

The connected app now supports simulated transfers by shared FINsight ID, saved and favourite payees, recent and frequent recipients, and single-use personal and merchant QR requests. Requests can specify an amount or let the payer enter one. Confirmation validates the request again and records both sides atomically. Payment history includes search, pagination, receipts and status events.

Bill providers and mobile plans are simulated. Reviewing a new bill saves a one-time obligation even if payment is cancelled. No automatic debit occurs. Users select operators manually and share IDs directly. There is no device contact import.

Verification covered 135 Flutter tests, 44 backend tests including concurrent settlement, Flutter analysis, Ruff, migration 1218, recovery and both web builds. Separate Chrome windows covered phone and desktop layouts, synthetic camera scans, payment confirmation, history and HTTPS session checks. Physical camera controls and native builds remain unverified.

## Payment ecosystem · Own-account transfers

On `feature/payment-ecosystem`, connected Personal Pay shows the ledger total and per-account balances with a visibility toggle. Create a second account if needed, select the two accounts, enter INR and an optional note, review the direction and amount, then confirm the simulation. Track holds the posted transfer. The receipt appears after confirmation. These are simulated ledger balances.

The existing transaction contract needs no migration. Server checks now prevent a transfer from exceeding available funds and block reversal if the destination can no longer cover it. A retry retains the reference and timestamp. The transfer changes neither total cash nor income and expenses.

Flutter analysis passed, 133 Flutter tests and 41 backend tests passed. One Starlette deprecation warning remains. Connected web built. Separate Chrome testing at 390×844 and 1200×820 verified a ₹25.50 transfer from Daily account to Reserve, leaving ₹5,74,183.50 and ₹25.50 respectively. The total stayed at ₹5,74,209. Mobile history reached rows 41–42. The revised pagination coordinates were exercised manually and the script syntax checked. The full HTTPS harness and native builds were not rerun in this batch.

QR, registered recipients, external beneficiaries, recharge plans and the other expansion phases are pending. See [the implementation sequence](DEVELOPMENT_ROADMAP.md#product-expansion-sequence).

## Pre-qualification update · Planning, evidence and account controls

Backend `c3fb586` and Flutter `4be1a79` extend Personal and all three work profiles. Upgrade to schema 1217 before starting the connected build. See the [demonstration, verification results and remaining proposals](IMPROVEMENTS.md).

Flutter analysis passed and 132 Flutter tests and 40 backend tests passed. The backend still reports a Starlette deprecation warning. Both web releases and a disposable Android arm64 preview built. The signature verified. Ruff, Alembic, recovery and local HTTPS checks passed.

In the final separate Chrome run the small HTTP and large HTTPS dashboards each retained approximately 20.9 MiB of JavaScript heap after collection. Peaks sampled during sign-in were 23.7 and 23.9 MiB. No full transaction continuation was requested. These samples exclude GPU, native memory and unsampled peaks. Schedule paging still reduced the 1,001-bill fixture from 323,273 bytes to 19,762 bytes.

The disposable Chrome fixture showed ₹19,750 in current spending. The Coach follow-up returned ₹21,850 for the prior month, matching the seven-entry export preview. Importing a single ₹12.34 expense twice changed the displayed count from 5,146 to 5,147 only once. All disposable showcase databases were removed after testing. The connected service returned ready. Distribution and final release qualification remain open.

## Milestones 15 and 16 · Schedule paging and release preparation

The connected dashboard requests ten active bills at a time. With 1,001 active bills and no linked reviews, the synthetic snapshot fell from 323,273 bytes for the original paged payment endpoint (173,119 with the lean option) to 19,762 with schedule paging. Server reserve calculation still reads the schedule set. This measures response size, not constant-time query performance.

Flutter analysis passed, 125 Flutter tests and 34 PostgreSQL backend tests passed. The backend emitted one Starlette test client deprecation warning. Tests covered concurrent review creation and confirmation in two authenticated sessions, stale page rejection, and agreement between analytics and the snapshot after a reversal. Alembic reported no drift. The recovery drill restored 12,500 paise, replayed erasure and expired an aged archive.

Both web release builds succeeded. Separate Chrome windows exercised local HTTP and Caddy HTTPS, mobile transaction pages 1, 2, 250 and back, 42 payment rows, refresh rotation and logout. In the 21-bill fixture, confirming the second page's Service 11 simulation reduced the daily balance by one rupee and left 20 unpaid bills.

Android arm64 connected release packaging and APK signature verification passed with a disposable key and example.invalid. No live endpoint or store signing was exercised. Hosted CI is still a template pending workflow permission. Apple builds, physical hardware, systemd deployment and managed staging retention remain unverified. No release tag.

## Milestone 14 · Reconciliation and active reviews

PostgreSQL groups posted movements and monthly spending. The dashboard keeps every active schedule for reserve calculations, displays ten at a time and loads a linked review on demand. Legacy snapshot options remain available. No migration is required.

| Active bills | Linked reviews | Before bytes | After bytes | Reconciliation ms before / after | Snapshot ms before / after |
|---:|---:|---:|---:|---:|---:|
| 1 | 0 | 6,462 | 6,308 | 68.75 / 21.27 | 80.15 / 33.10 |
| 101 | 0 | 37,972 | 22,818 | 72.22 / 29.98 | 93.79 / 45.13 |
| 101 | 100 | 68,051 | 23,508 | 72.45 / 25.66 | 98.27 / 41.20 |
| 1,001 | 0 | 323,273 | 173,119 | 50.34 / 33.74 | 257.77 / 76.61 |
| 1,001 | 1,000 | 626,052 | 181,009 | 50.76 / 17.88 | 240.93 / 61.81 |

The [benchmark](backend/README.md#deep-history-benchmark) used 5,146 synthetic transactions with unchanged posted balances and five timed requests per workload after warm-up. The baseline used the previous implementation with the new measurement harness. Timings are local medians and vary with cache and host load. Sizes are uncompressed response bytes. These timings exclude browser and network latency.

- Flutter analysis, 124 Flutter tests, both release web builds, Ruff, Alembic check, 32 backend tests and the recovery drill passed. The Starlette warning remains. Tests cover cross-month refunds, exact month boundaries, reserve totals across pages and read-only review loading.
- Separate visible Chrome testing at 1200 × 820 and 390 × 844 covered deep search, 42 distinct payment records, local HTTPS, session rotation and logout. A second fixture had 21 active bills and 20 pending reviews. Confirming Service 11 on page two reduced the fictional balance from ₹5,74,250 to ₹5,74,249 and left 20 active bills. After reload, Service 12 opened on page two and was dismissed. The final build cleared the progress indicator before the review dialog. No observed browser errors. Disposable databases were removed.
- No signing identity, attached Android hardware, full Xcode or managed staging host was available. The inactive workflow template still requires GitHub workflow write access. No release tag.

## Milestone 13 · Payment history and completed schedules

Connected Pay and Plan request 20 payments per page. Plan filters to bill-linked payments with due dates and frequency. Pending reviews sort first. The initial dashboard keeps active commitments and pending reviews linked to those commitments. Confirmation reads the selected payment status directly. Legacy servers and the demo retain their local lists. No migration is needed.

- Flutter analysis, 123 Flutter tests, both release web builds, Ruff, Alembic check, 31 backend tests and the disposable PostgreSQL recovery drill passed. The Starlette warning remains. Test clients now have isolated rate windows because the combined suite exhausted the login allowance. Production limits are unchanged.
- Separate visible Chrome testing covered 1200 × 820 and 390 × 844, local HTTPS, refresh rotation, logout, transaction pages 1, 2, 250 and 1, and 42 distinct payments over three pages. After a long pause an expired session returned 401, refreshed and retried successfully. The clean repeat passed without browser errors. Confirming the pending ₹1.50 simulation reduced ₹5,74,209 to ₹5,74,207.50. Plan showed 41 bill payments and the active ₹1,000 Phone commitment. The last bill opened on page three. Disposable databases were removed.
- The [benchmark](backend/README.md#deep-history-benchmark) measured 323,273 uncompressed bytes with 1,000 extra active schedules. After the 1,000 settlements the legacy response used 625,847 bytes and the paged response used 18,479 bytes with identical balances. The final 20 bill payments remained accessible. Active schedules still grow with the number of commitments. Server reconciliation still scans history.
- No distribution identity, attached Android hardware, full Xcode or managed staging host was available. Hosted Actions remains inactive pending workflow write access. No release tag.

## Milestone 12 · Deep search and metadata growth

Connected Personal history now shows the filtered total and supports direct jumps to the first and last pages for results spanning more than two pages. Older servers retain previous and next controls. No migration is required.

- Flutter analysis, 121 Flutter tests, connected and offline web releases, Ruff, Alembic check, 30 backend tests and the restore drill passed locally. The existing Starlette warning remains. Search tests cover tied dates, both sort directions, partial pages, offsets outside the result set and stale versions.
- A separate visible Chrome window exercised 146 rows over HTTP and 5,146 over local HTTPS. At 1200 × 820 and 390 × 844 the run verified snapshot sizes, no continuation requests, HSTS, secure cookie attributes, rotation and logout. Archive matched 5,000 transactions. The test checked pages 1, 2, 250 and 1, including the last 20 IDs and equality of the two first pages. There were no observed browser errors.
- The final [local benchmark](backend/README.md#deep-history-benchmark) measured medians of 17.26 ms on page 1, 21.76 ms on page 126 and 16.91 ms on page 250. These exclude browser and network time. A concurrent run during other checks measured 32.68, 56.91 and 20.69 ms respectively. Treat these as local observations.

| Extra records per group | Snapshot bytes | Payment bytes | Category list bytes | Schedule bytes |
|---:|---:|---:|---:|---:|
| 0 | 6,413 | 2 | 83 | 311 |
| 100 | 65,382 | 29,691 | 1,173 | 28,501 |
| 1,000 | 599,082 | 297,891 | 11,973 | 283,201 |

Payment and schedule metadata accounted for most of the growth. The preview stayed at ten entries and posted balances remained unchanged. All disposable showcase databases were removed.

Production signing and target hardware were unavailable. Only Apple Command Line Tools were installed. Hosted Actions still requires workflow write access. The local HTTPS proxy and recovery drill do not establish managed staging readiness. No release tag.

## Milestone 11 · Personal history on demand

The connected dashboard reconciles ledgers above 200 records on the server. The initial preview contains up to ten posted transactions. Track and account history fetch 20 matches per page. See [architecture and limitations](ARCHITECTURE.md#connected-history-memory) and [reproduction instructions](deploy/README.md).

- Flutter analysis, 121 Flutter tests, both web releases, Ruff, Alembic check, 30 backend tests and a disposable PostgreSQL restore passed. The Starlette deprecation warning remains. No migration was necessary. Tests cover stale revisions, literal search, date bounds, transfers, over-refunds, reversals, bill settlement, balance divergence and compact summaries.
- In a separate Chrome window, the 5,146-row fixture loaded without the 25 continuation requests recorded in Milestone 10. Mobile Track found a December 2024 income on the second Archive page. Reversing ₹1 reduced the fictional balance from ₹5,74,250 to ₹5,74,249. Searching the ID showed the reversed row. Account history opened and a simulated ₹1,000 bill settlement reduced the balance to ₹5,73,249, cleared the unpaid bill and opened the correct receipt. The offline Personal demo retained its seven-row local history.
- A clean Chrome regression at 1200 × 820 and 390 × 844 verified both snapshot sizes, two non-overlapping 20-row Archive pages, HSTS, cookie flags, refresh rotation and logout. No browser errors were observed. The HTTP fixture (146 transactions) used 20.3 MiB after GC with a sampled peak of 22.6 MiB. The HTTPS fixture (5,146 transactions) used 20.4 MiB after GC with a sampled peak of 22.9 MiB. These are single JS heap observations, not whole-process limits. Test databases were removed.
- Local HTTPS used Caddy on loopback. No managed staging target, distribution signing identity, connected Android device or full Xcode was available. The Actions template is still inactive pending workflow write access. No native distribution build, hosted qualification or release tag is claimed.

## Milestone 10 · Connected qualification and memory

- Flutter analysis, 120 Flutter tests, connected and offline web builds, the connected Android debug build, Ruff, Alembic check, 30 backend tests and the PostgreSQL recovery drill passed. The Starlette warning remains. CI template syntax parsed locally.
- Connected Android debug on a fresh API 37 ARM64 emulator used adb reverse and the 146-row fixture. Initial automated input attempts failed validation or authentication. After rotating the fictional password through the API and entering it again, sign-in succeeded. A cold restart refreshed the session and displayed the same ₹5,74,250 balance and ₹6,250 available. Logout returned 200. The emulator and both showcase databases were removed.
- Separate visible Chrome windows measured the connected release at 1200 × 820. The second HTTPS run reloaded at 390 × 844 and verified refresh rotation and logout. Caddy served a loopback-only certificate. Hosted mode returned HSTS and a Secure, HttpOnly, SameSite Strict cookie. The API rejected a foreign origin with 403. The successful runs had no observed browser errors. The first automation attempt timed out because the matcher ignored the analytics query string. The corrected script compares URL paths.

| Synthetic rows | Continuations | Sampled peak MiB, runs 1 / 2 | Post-GC MiB, runs 1 / 2 |
|---|---|---|---|
| 146 HTTP | 0 | 22.7 / 28.8 | 20.3 / 20.5 |
| 5,146 HTTPS | 25 | 27.1 / 27.7 | 21.3 / 21.3 |

Initial heap measured 14.4–14.5 MiB. Samples cover sign-in through two seconds after analytics, with a 100 ms delay between measurements. Runtime.getHeapUsage excludes GPU and process memory. Sampling misses short peaks. Transport, GC timing and machine load varied. These observations do not establish a speedup or a fixed memory ceiling. See the [reproduction guide](deploy/README.md).

The staging rehearsal was local. Hosted Actions remains inactive because the configured GitHub credential previously lacked workflow permission. No distribution identity or full Xcode was available. Store verification, Apple builds, physical devices and public staging remain open. No release tag.

## Milestone 09 · Deployment and demonstration

- Flutter analysis, 119 Flutter tests, both web releases, Ruff, Alembic check and 30 backend tests passed locally. The Starlette test-client warning remains. A fresh restore retained 12,500 paise, removed the erased owner and old sessions and expired the simulated 31-day archive. A second showcase verified SIGTERM cleanup after a fix to signal handling.
- In a separate Chrome window at 1200 × 820, post-GC JSHeapUsedSize measured 14.6 MiB before login and 21.5 MiB after loading 5,146 Personal transactions with 25 continuation requests. This single observation excludes GPU and native memory and does not measure peak usage. At 390 × 844, Coach returned a labelled calculated ₹22,950 estimate without inference. Transactions, Business net ₹710 and logout worked. No observed browser errors or failed requests.
- The signed offline ARM64 preview passed apksigner verification, installation and cold launch on a fresh API 37 emulator. Connected Android, physical devices, Apple builds, production signing, hosted CI and public deployment remain unverified. Xcode and a distribution key were unavailable. No release tag.
- See the [demonstration and operations guide](deploy/README.md).

## Milestone 08 · Release qualification

Connected web now pages Work activity and Personal snapshot transactions, fetches policy documents on demand and provides password-confirmed account erasure. The API applies process-local limits on selected operations. No schema change is required after 1207.

- 119 Flutter tests and 27 backend tests passed. Flutter analysis, changed-file formatting, Ruff, Alembic check and both release web builds passed. The Starlette test-client deprecation warning remains. Automated accessibility checks covered labelled controls and Android tap target size on Business Home.
- Separate Chrome QA used disposable identities at 1200 × 820 and 390 × 844. Revoking the ₹555 Business total removed it on refresh. Merchant Track showed ₹352 across 23 entries including page two. Confirmed deletion of the fictional signed-in account returned to login. No console or failed-request errors were observed. Cross-owner document access, invalid confirmation, stale sessions and changed ledger pages were covered by automated tests.
- A local PostgreSQL test with 10,000 Merchant entries returned 20 rows in 19.7 ms and 2,519 bytes on the first request. The last page showed the same full-day total. This single in-process measurement excludes browser and network latency. The Personal fixture returned 405 distinct transactions across three pages.
- A fresh database migrated to 1207. A synthetic pg_dump restored into a second disposable database retained 12,500 paise. The exercise replayed a simulated erasure, kept a fresh archive and expired it after simulated ageing of 31 days. No existing ledger was restored over or purged.
- The Android API 37 disposable emulator passed the native credential write/read/delete probe. The configured GitHub token lacks workflow scope, so tool/qualification.yml is an inactive template. The local checks ran individually. Xcode is incomplete on this machine, so macOS and iOS remain unverified.
- Distribution remains pending. The Personal client assembles all pages in memory. A production erasure register, scheduled expiry, distributed rate limits, wider accessibility coverage and release signing remain open.

## Milestone 07 · Connected work profiles

Revision 1207 adds a separate work ledger. Existing Personal accounts, forecasts and balances remain independent. The three new connected profiles share navigation and use deterministic Coach summaries. The offline demo retains its previous placeholders.

- 116 Flutter tests and 24 backend tests passed. The suite covers all 15 work tab combinations at 320 pixels, duplicate writes, ownership, invalid activity, refund bounds, target isolation and viewer revocation. Flutter analysis, Ruff, Alembic check and both web releases passed. One Starlette test-client deprecation warning remains.
- A new Google Chrome window at 1200 × 820 and 390 × 844 exercised profile switching, all five tabs, data entry, sign-out and two synthetic identities. A ₹60 payment reduced Business net to ₹650. A ₹125.25 client receipt brought recorded income to ₹645.25 against a ₹1,000 target. A ₹30 refund reduced net sales to ₹300. Personal retained ₹3,93,750. The viewer saw a separate ₹0 ledger and the shared ₹650 net. The owner revoked access. No browser console errors or failed requests were observed.
- Scope is one workspace of each type per account. No multi-company team editing, invoice lifecycle, tax calculation, real settlement, automatic account erasure or native device qualification. Work history currently loads in full. Outstanding retention controls are documented in ARCHITECTURE.md.

## Milestone 06 · Saved forecast accuracy and history controls

The connected Personal app compares saved estimates with closed-month actuals, evaluates trend ranges and supports confirmed snapshot deletion. Existing revision 1205 suffices.

- 23 backend tests and 100 Flutter tests passed. Ruff, Flutter analysis, both web releases and Alembic check passed. The Starlette test client still issues a deprecation warning.
- A separate Chrome window at 1200 × 820 and 390 × 844 showed seven eligible synthetic months with ₹200 mean absolute error. Removing one older observation preserved all seven. Cancelling individual deletion preserved the record. Confirming removed it and left six eligible months. The browser recorded no console errors or failed requests.
- On 11 declining synthetic backtest months, trend coverage was 100% and rolling coverage was 0%. Both averaged ₹200 width. Mean miss was ₹0 versus ₹100. This fixture rewards continuation. Reversals can instead favour the rolling range. The experiment does not justify changing live forecasts.
- Native builds and real-data qualification remain outstanding. Automatic expiry, backup erasure and full account deletion are separate retention concerns.

## Milestone 05 · Forecast and score history

The connected Personal app now supports explicit daily snapshots, comparisons with closed months, paginated report details and historical range coverage by income pattern. Revision 1205 adds forecast_history.

- 21 backend and 98 Flutter tests passed. Ruff, Flutter analysis, both web release builds and Alembic check passed. The existing Starlette test client deprecation warning remains.
- Separate Google Chrome QA at 1200 × 820 and 390 × 844 exercised sign-in, empty history, save, duplicate save, sign-out and restoration on a new login, quarter details, page two, Food & Dining filtering and variable-income coverage. No console errors or failed requests were observed. The saved example contained a 98/100 score, ₹27,450 forecast and ₹1,000 in unpaid bills.
- On alternating income and steadily declining spending, all 11 scored months fell below the reconstructed ranges. Mean width was ₹200. Flat spending fixtures had 100% coverage. The tests also cover gaps, missing income, simulated month close, later corrections and cross-user isolation.
- An offline synthetic spending-mix experiment compared the production category rule with multinomial naive Bayes using category and description tokens. The rule matched 6 of 12 examples, abstained on five and missed one. The classifier matched 11 of 12. Its richer input and tiny hand-labelled sample preclude a production decision. Classification remains rule-based.
- Native platforms, real-data readiness, large operational snapshot pagination and automated daily capture are outside this checkpoint.

## Milestone 04 · Forecast evaluation and local Coach

Connected Personal includes on-demand forecast accuracy in Reports and opt-in local Ollama in Coach. No schema migration is required. The production forecasting rule remains unchanged.

- 18 backend and 96 Flutter tests passed. Ruff, pip check, Flutter analysis, both release web builds and Alembic check passed. The Starlette test client still emits a deprecation warning.
- A separate Chrome window used 20 closed synthetic months and one open month. At 1200 × 820 the report matched the API across 11 paired months. Last-month MAE was ₹100. Rolling mean and nearest neighbours each had ₹200 MAE. This steadily declining fixture favours the most recent month. It does not establish a general winner.
- At 390 × 844 the November detail showed ₹21,850 actual against ₹21,950 and ₹22,050 predictions. A typed request with local Gemma 3 returned a ₹27,450 spending forecast. Its suggested budget follow-up showed ₹2,750 remaining of ₹27,000. The repeated flow after a focus fix produced no console or network errors. Offline and invalid model responses were exercised with test doubles.
- Evaluation reconstructs transaction dates and excludes scheduled charges. Historical snapshots and native-device validation remain future work. Use only fictional questions and records.

## Milestone 03 · Personal intelligence

Connected mode adds a dedicated report from Home and Track, a monthly outlook, scoring factors, save and dismiss actions, planning alerts, seven read-only scenarios and supported English Coach intents. The independent demo retains its local views and simulator. New intelligence services require PostgreSQL and a signed-in Personal session.

### Verification

- All 14 backend tests and 94 Flutter tests passed. One Starlette test client deprecation warning remains. Ruff and Flutter analysis passed. Both release web builds succeeded. Alembic upgraded development and test databases to 1203 and detected no schema drift.
- A separate Chrome window used a fictional seven-month ledger on the isolated test database at 1200 × 820 and 390 × 844. Login, Home, Track reports, week and quarter filters, merchant and category values, Plan, Coach, health details, saved insight restoration, dismissal and logout were exercised. No console or network failures were observed. Custom date boundaries and all scenario types have automated coverage. The browser check used the purchase scenario.
- Income ₹50,000 less expenses ₹24,250 gave ₹25,750 current net. Prior full-month spending was ₹21,850. Quarter-to-date net was ₹81,950. The model estimated ₹27,450 monthly expenses with a ₹27,350–₹27,550 range, including an unpaid ₹1,000 bill. The budget was ₹27,000. Shopping used ₹6,000 of ₹4,000. The budget factor was 93 and the illustrative overall score was 98. The ₹10,000 preview changed available headroom from ₹1,750 to −₹8,250. Coach reproduced the forecast. QA records stayed in finsight_test.
- The sample size and rule thresholds are engineering heuristics. There is no trained predictor, validated risk score, live financial integration or external model. Monthly evidence and comparisons are calendar-based. Sparse months can still be incomplete. The full operational snapshot and distinct-merchant report size remain scalability limits. Native devices were not tested.

## Previous connected milestone

Backend and Flutter are integrated in a separate connected build. All five Personal tabs use the same authenticated snapshot. The [runbook](backend/README.md) includes exact build, start, migration, configuration and test commands. The default Flutter mode retains the independent demo.

- Python 3.14, PostgreSQL 17, SQLAlchemy 2, FastAPI and Alembic. The initial migration ran on separate development and test databases. Alembic detected no schema drift.
- Seven PostgreSQL integration tests passed. Coverage includes registration, password hashing, login failure, expiry, refresh rotation, revocation, cookie restoration, owner isolation, document validation, rollback, refunds, transfers, reversals, bill recurrence, savings and concurrent payment confirmation. The test client reported one httpx deprecation warning.
- Flutter analysis found no issues. All 89 tests passed, including HTTP failures, serialization, reconciliation, session cleanup, authentication gating and rejecting cross-session write replay. Connected and demo web release builds succeeded. The macOS entitlements passed plutil. Native runners remain untested.

### Browser evidence

A new Google Chrome window exercised desktop 1200 × 820 and mobile 390 × 844 against finsight_test. Registration opened an empty ledger. An account with zero opening balance received ₹10,000 salary. A ₹500 expense was edited to ₹600. A ₹5,000 budget was raised to ₹5,500. The ₹800 recurring bill posted once and advanced into January. A ₹1,000 contribution toward a ₹2,000 goal reserved cash. A ₹250 simulated payment left ₹8,350 balance, ₹1,650 expenses and ₹3,850 remaining budget. Coach matched those figures. A later mobile budget change to ₹5,600 produced ₹3,950 remaining.

The first browser pass exposed a non-UTC refresh cookie expiry and a provider read on logout. Both were corrected. The repeated login, refresh, server restart, logout, second-user registration and first-user return checks showed the expected data and no application console or HTTP failures. The second user had an empty ledger. API tests separately rejected direct access to foreign records. No overflow was observed in the checked layouts. The connected policy document path was verified by API tests. Native file selection was not tested.

## Independent demo

- Onboarding, four profile choices, responsive navigation and five working Personal tabs. The other profiles have placeholder destinations.
- Home shows shared account balances and histories, monthly totals, budget, commitments, cash-flow and trend bars, an illustrative health breakdown, highlights and transaction actions.
- Pay offers simulated recipient and bill payments with pending review, cancellation, insufficient-funds failure, successful posting and linked reversal. No money moves.
- Track supports income and expense entry, editing, reversal, details, merchant search and filters. Posted transactions drive totals. Reversed records stay in history.
- Plan supports the current month and category limits, budget archive, scheduled bills and payment history, savings reserves, fictional insurance policies and an independent purchase preview.
- Coach answers supported questions from the current snapshot and keeps session answers. Estimates require recorded spending in each previous three months. No model is installed.

Home and Coach share profile and review controls. Quick access links to Plan sections, Pay preselects demo recipients, and Track and Coach show the same monthly category breakdown. The responsive design was checked on Home and Coach in Chrome at 390 × 844.

## Previous demo verification

Flutter 3.47.9 stable and Dart 3.13.7 with Riverpod 3 and GoRouter. Dart formatting completed, Flutter analysis returned no issues, all 84 tests passed and the release web build succeeded. Both macOS entitlement files passed plutil validation. Milestone 01 passed 67 tests. The Personal suite adds payment lifecycle and reconciliation, scheduled commitments, goal and budget changes, policy validation, analytics, cross-tab workflows and narrow-screen tests.

Separate macOS Chrome window, desktop 1200 × 820 and mobile viewport 390 × 844. A ₹1,000 simulated payment lowered the bank balance to ₹1,83,250. Track found the linked expense by merchant. Plan and Coach both showed a ₹1,200 shortfall for a ₹10,000 purchase. Paying the ₹1,750 utility bill lowered balance to ₹1,81,500 and raised expenses to ₹41,200. Safe to spend remained ₹8,800 because the bill was already reserved. The next occurrence appeared in January. Chrome initially rejected valid image dimensions on web. After replacing the unsupported descriptor check with header validation and codec decoding, the final build attached, saved and displayed a synthetic PNG under a masked policy number.

## Demo limits

In demo mode reloading resets all records and images. The seeded month stays fixed for the session. Whole-history calculations target demo-sized datasets. New manual rows are limited to income and expenses. Refunds and internal transfers have accounting rules but no dedicated entry forms. Accounts are fixed demo accounts. Categories are manual. Insurance supports a single still PNG or JPEG per policy, without PDF support, encryption or durable storage. Use fictional samples only.

## Remaining work

Use fictional records only. No live payments, trained AI, account recovery or production deployment. Test native secure storage and backup restoration, add operational controls and rate limiting, and scale snapshot reads before broadening access. Connected history currently loads in full, including active policy images. Several operations are available only through the API, including password changes, transfers and refunds. See the [backend limitations](backend/README.md#limits).

## Phase 16 · Connected candidate

- Account settings now includes session-level dark appearance, English/Malay navigation and tours, reorderable shortcuts and review reminders for the four profiles. Browser notices require permission and an open session.
- Personal has retryable draft sync, opt-in monthly budget renewal, searchable correction records and fresh-quote gold alerts with recorded price comparisons. The local Coach routes next-month spending questions to forecasts even if the model selects budget.
- No schema change. Existing profile preferences hold synced drafts and renewal settings. Transactions consume reviewed drafts in the posting transaction. Budgets and categories hold renewed limits, wallet events record corrections and plans supply gold history. No real settlement.
- Local gates passed with clean Flutter analysis, 189 Flutter tests, 89 Python backend tests, Ruff, Alembic drift check, recovery drill, three promotion tests and release web builds. Starlette reported a test-client dependency deprecation. Chrome release checks reconciled four reviews and opened 20 main destinations, checked pagination, refresh rotation and logout. Local HTTPS smoke sample of 80 requests at concurrency eight had a 121.7 ms p95. This sample does not establish production capacity.
- Android arm64 preview built and verified with a disposable signature and a placeholder HTTPS endpoint. No production key or store upload. A generated receipt exercised local OCR. Local Ollama responded and deterministic topic routing has a regression test.
- Release gates still open include physical multi-phone testing, iOS build and native camera, microphone and biometric checks, screen-reader and user trials, independent security/privacy review, representative load tests, hosting, monitoring and release signing. Use synthetic data only. See README for session and offline limitations.
- Four isolated Chrome journeys passed, including shortcut ordering and dark/Malay settings per profile, Personal offline draft sync followed by explicit posting and reversal, and workspace-specific navigation. A second run with three concurrent browser sessions reconciled simulated Merchant, Business and Freelancer payments once each, obtained a recent gold quote and refreshed Merchant after reconnect.

## Closed pilot deployment preparation

Added a deployment archive builder, systemd configuration preflight, isolated two-worker rehearsal and cross-profile authenticated read checks. Follow deploy/README.md for the procedure and prerequisites. No production host, secrets or distribution credentials are in the archive.

Local results include 189 Flutter tests, 16 closed-beta tests, 16 Chrome tests, 89 backend tests and five operator-tool tests. All four isolated Chrome journeys passed. Three concurrent browser sessions reconciled simulated payments and Merchant reconnected. The quote feed reported stale during this run. The release test reconciled all four reviews, opened 20 destinations and verified session rotation and logout. The 80-request HTTPS sample had p95 37.4 ms and 48 authenticated reads had p95 57 ms. A disposable hosted-mode database outage returned 503 and recovered. These samples do not measure public capacity.

Physical phones, iOS toolchain, hosted CI, release identities, real staging infrastructure and independent security, accessibility and privacy reviews remain external release gates. Session-only reminders and drafts pending sync, partial translation and biometric cover limitations from Phase 16 remain. No public launch or real-money processing.

## Cloud phone demo preparation

Added an isolated Render Blueprint, container definition and persistent synthetic bootstrap for three accounts. Local PostgreSQL rehearsal rejected an unrelated database, seeded three owners and verified access and polling after repeated startup. The Docker build and actual hosted rollout still require verification. Local Wi-Fi data stays on the Mac.

## Direct Android distribution

The hosted demo was launched on Render. The universal APK 1.0.0 (1) uses that public HTTPS origin for native calls and join QR, keeps incoming payment polling enabled and limits web reload prompts to browsers. Analysis and 189 tests passed. The APK passed signature and checksum checks, installed and reinstalled on an Android API 37 emulator and reached the login screen. Emulator system apps briefly stalled. Physical device sign-in and a higher-version upgrade remain unverified. Signing materials and binaries stay outside the repository.

## Android self-registration

Version 1.0.1 enables Android signup and automatic sign-in on the phone demo. Cloud rehearsal covers new and duplicate accounts, fresh empty history, native refresh, browser rejection and existing demo identities. The service still stores fictional finances only. No mailbox verification or email recovery service is configured.

## Android 1.1.0 · four-profile demo improvements

The hosted-mode rehearsal generates six months in a private schema, checks all four activity counts and Coach responses, compares revisions after a write, resets the simulation, rejects stale requests and restores a fresh account. The three seeded accounts remain distinct. The cloud launcher opts in explicitly. Other hosted deployments retain closed simulation access. No schema migration is required.

Local Chrome qualification checked all four reviews and 20 destinations, two archive pages, refresh and logout. The synthetic run does not prove mobile hardware compatibility or guarantee every workflow. Android permissions, system printing, device unlock, local speech, alarm delivery and concurrent real handsets still require acceptance. See DEVELOPMENT_ROADMAP.md for the outstanding items in phases 17–25.

## Android 1.2.0 · shared simulation and planning

This is an incremental demo release covering parts of phases 17–25. Use README.md for the three-phone setup and DEVELOPMENT_ROADMAP.md for outstanding work. No new paid providers are required.

The cloud bootstrap adds phone_demo.invites and phone_demo.members. An invite is consumed transactionally. The host owns the isolated schema and guests have separate fictional user IDs within it. Worksheets are stored with profile preferences, with optimistic version checks. Device-only Coach bookmarks keep up to 20 answers per workspace and profile. The embedded model recognizes selected Malay, Tamil, Hindi and Malayalam phrases and answers in English.

Qualification uses synthetic accounts. The hosted launcher regression covers repeat startup, code replay, guest isolation, duplicate payment confirmation, guest exit and host reset. Chrome release checks cover all four reviews, 20 destinations, archive pagination, refresh and logout. Android permissions, speech support and notification delivery require testing on target hardware.

Local 1.2.0 checks passed 200 Flutter tests and 106 backend tests. Flutter analysis, Ruff and the Alembic check passed. Four isolated Chrome journeys opened their respective worksheets and signed out. Three separate sessions verified settlement, replay protection and reconnect. The signed build 4 installed over build 3 on an Android emulator.

## Android 1.3.0 · incremental delivery for phases 17–25

The existing free cloud demo adds phone_demo.recovery and phone_demo.gold_daily at startup. The code digest is tied to the current password hash. Session revocation requires an authenticated owner, and recovery revokes all sessions. A local restore rehearsal checks accounts, profiles, gold observations and invalidation of sessions, invitations and recovery codes. It does not create a durable hosted backup.

Ten explicit worksheet conversions use the existing domain commands. Each destination and its worksheet link share a transaction. The server checks the current worksheet version, requires approvals where applicable and rejects a second conversion. Foreign receipts and promotional sales affect the simulated ledger immediately on confirmation. Linked payables, bills and projects do not directly move funds.

The Android app adds connection-time sign-in alerts, offline monthly summaries, opt-in Coach history and an observed daily gold-price view. Four selected languages have monthly cash-flow replies. There is no new external model or email provider. See DEVELOPMENT_ROADMAP.md for the remaining production and device work.

Local qualification passed 111 backend tests, 204 Flutter tests and a disposable hosted database restore. The Chrome release check reconciled four profile reviews, opened 20 destinations, read two archive pages and verified session refresh and mobile logout. The APK upgrade verifier matched the existing signer, accepted build 5 and rejected the downgrade fixture.

Four isolated Chrome journeys passed, including worksheet access and sign-out. Three simultaneous sessions verified simulated settlement and reconnect. Android 1.3.0 installed over 1.2.0 on the emulator and opened the updated login screen.

## Android 1.4.0 · build 6 · phases 17–25 follow-up

- Hosted optional authenticator sign-in, replay protection, recovery and login address change. No mailbox verification. Keep the existing policy secret stable. Team access uses workspace-scoped profile preferences for three revocable roles, a 100-event history and merchant alias points. Four profiles have interactive scenarios and historical forecast comparisons.
- Local checks passed for 114 backend tests, migration drift, hosted setup and restore rehearsal, static analysis, 206 Flutter tests and four extra Settings widget tests. Isolated Chrome covered all four profiles, 20 navigation destinations, archive paging, offline draft and reversal, three concurrent sessions, single settlement and reconnect. The hosted retry on build 5 also passed and removed its three synthetic accounts.
- Signed update package and checksum checked against build 5. Use synthetic data only. Physical acceptance, production operations, remaining profile workflows and provider gaps are tracked in DEVELOPMENT_ROADMAP.md. No new service configured.

## Android 1.5.0 · build 7 · phases 17–25 follow-up

- Added session-scoped device trust and selective revocation, a bounded deployment monitor, encrypted offline Money Centre detail, forecast trend fitting and shortfall scenarios, plus an optional Android background gold threshold.
- Added reviewed base payroll and retainer invoice runs, purchasing stages, location-level activity, delegated stock receipt permission and non-cash points redemption. Existing plan, worksheet and profile records remain authoritative. Hosted startup creates phone_demo.trusted with session deletion cascades.
- Passed Flutter analysis and 215 Flutter tests, 117 backend tests, Ruff, migration drift, monitor fault checks, disposable cloud startup and restore, four isolated mobile Chrome journeys, 20 navigation checks, settlement and reconnect across three sessions. Verified signing identity, checksum and emulator upgrade from build 6 to build 7 with sign-in screen launch.
- Physical Android background scheduling, actual delivery on three phones and full device acceptance remain unverified. See DEVELOPMENT_ROADMAP.md for outstanding workflows, provider limitations and operational gaps. Use only fictional records.

## Connected app follow-up to 1.5.0

See [sections 14–30](DEVELOPMENT_ROADMAP.md#sections-1430-follow-up-after-150) for the scope and gaps. This source update adds 21 projections and trackers across four profiles, receipt reviews, payment caps, location stock controls, loyalty history, worksheet transitions, vault image checks and a simulation walkthrough. Existing tables hold scoped events and versioned profile preferences. No schema upgrade or new provider is required. Old servers lack the new routes. Deploy the matching server before distributing a new client.

Local verification used synthetic data. All 142 backend and 218 Flutter tests passed. Ruff, Flutter analysis and Alembic drift checks passed. The web release opened 20 destinations and reconciled each profile. The local cloud rehearsal checked shared QR activity and database restoration. No hosted rollout or physical phone certification is included.

Four isolated mobile Chrome journeys checked worksheet availability, profile navigation and settings. Three concurrent Chrome sessions verified single settlement on retry for Merchant, Business and Freelancer, automatic refresh and Merchant reconnect. An ARM64 debug build compiled against a loopback test URL with JDK 21. It is for build verification only.

## Android 1.6.0 · build 8

Packages the connected worksheet update. The release endpoint, authenticated pulse, Flutter app version and guide identify build 8. Continue to use fictional data only.

## Critical batch after Android 1.6.0 · source only

Added shared startup readiness checks, recovery-code step-up authentication, recovery status and invalidation on email change. Explicit Android logout clears current workspace worksheet drafts and cached worksheet and overview data. Only the existing services were used.

Local checks passed for 223 Flutter tests, 142 backend tests, static analysis, Ruff, schema drift, Android ARM64 debug compilation and the cloud restore rehearsal. The isolated Chrome test injected a 502 before sign-in, verified one login and reconciled simulated payments across three accounts and all four profiles. The cloud rehearsal checked authenticator enforcement, recovery rotation, replay, revocation and email changes.

No physical phones were connected. Independent review, physical acceptance and mailbox delivery remain open. Free hosting can still sleep. The installed app and hosted backend need a coordinated release to pick up these changes.

## High-priority batch after the critical fixes · source only

The connected app adds household invitations, scoped shared expenses, evidence-based Coach scenarios across four profiles, a 90-day commitments view and private payment case states. Android worksheets now queue up to 20 drafts per profile. Transaction draft conflicts no longer block later entries. Backup supervision and optional verified Android downloads are documented in README.

Passed 230 Flutter and 151 backend tests, Flutter analysis, Ruff, migration drift, ARM64 debug build and mobile web compilation. Four isolated Chrome journeys exercised the Coach and profile navigation. Three concurrent Chrome sessions checked household sharing and revocation, four forecast requests, readiness retry, single payment settlement and reconnect. A disposable PostgreSQL rehearsal verified archive reuse, isolated restore, credential invalidation and detection of an altered archive.

No hosted rollout, backup service activation or release publication in this batch. A live signed APK download and physical Android acceptance remain unverified. See the high-priority roadmap table for the exact limits. Continue using fictional data.

### Medium-priority connected review tools after 1.6.0

Portfolio analysis, business close snapshots and GST estimates, account-based contract acceptance, merchant scan and receipt tools, document warranties, forecast scenarios and Malay review labels are on the development branch. Data uses existing profile preferences, worksheets, journal and Vault records.

Verification passed 234 Flutter tests and 157 backend tests, Flutter analysis, Ruff, an Android ARM64 debug build and a release web build. Four isolated Chrome journeys exercised the profiles on disposable local data. A separate three-account Chrome run verified settlement, refresh and reconnect. The narrow layout comparison control was moved above the forecast and covered by Flutter regression tests.

No deployment or signed release in this batch. Physical barcode capture, paper output and assistive technology still need device testing. See README for operational limits.

## Android 1.8.0 (10) — Hybrid AI Coach

The phone backend runs a pinned quantized FLAN-T5 Small model for constrained next-step suggestions. Ledger calculations stay deterministic. All four profiles support opt-out and fallback. The hosted path needs internet access and can experience a free-tier cold start. Ollama is optional for local routing only.

Local verification passed 168 backend and 234 Flutter tests, static checks, migration checks, four isolated Chrome journeys with model responses, and signing and version checks against Android build 9.

## Faster startup and conversational follow-ups

The phone build generates 104 reviewed FLAN-T5 selections once. No raw question or account enters catalog generation. API requests use fresh ledger figures, one prior topic and the appropriate selection. Local direct model inference remains available without the catalog. Anonymous readiness overlaps credential reads and the sign-in animation runs for 350 ms. Emulator trials did not establish faster Android cold starts. The experimental native and Flutter replacement loading screens were removed.

Local checks passed 235 Flutter tests, 172 backend tests, a focused rerun of 15 hybrid tests, four isolated Chrome journeys, Flutter analysis, Ruff, Alembic checks and Android preview compilation. Three alternating forecast request pairs per synthetic profile gave median TestClient times in milliseconds (direct inference → catalog): Personal 421 → 13, Business 410 → 11, Freelancer 484 → 9, Merchant 407 → 9. These exclude network, host wake-up and device rendering. Deployment and phone distribution are separate from the Git push.

Android 1.9.0 (11) pairs the faster Coach catalog with the updated session and follow-up controls. Release checks cover the 104-entry catalog and 15 hybrid tests.

## Groq GPT-OSS 120B integration

Optional server-side explanations are off by default and require separate user consent. No Groq key was available for a live provider test. Verification covered 184 backend tests including mocked provider calls, 235 Flutter tests, Flutter analysis, Ruff, Alembic and a release web build. Four isolated Chrome journeys checked default-off consent and the existing Coach fallback with no key. No hosted configuration was changed.

Android 1.10.0 (12) includes optional Groq explanations. Activation requires the two documented backend settings and per-chat consent.

## Streaming Coach chat

Dedicated chat views for Personal, Business, Freelancer and Merchant keep up to twenty turns in session memory and forward up to six bounded recent cloud turns with explicit consent. The server streams screened Groq content, keeps ledger figures separate and replaces interrupted generations with Hybrid Coach answers. The existing shared Free plan limits apply.

Local checks passed 239 Flutter tests, 190 backend tests, Flutter analysis, Ruff, Alembic and the release web build. Four isolated Chrome journeys opened chat, checked the displayed fallback and cleared chat. Streaming tests used synthetic provider events. Live Groq streaming, deployment and a matching signed Android release remain unverified.

Android 1.11.0 (13) includes the six dashboard, simulation, calendar and Coach upgrades through 16d6f70. Use the existing direct-update signing identity.
