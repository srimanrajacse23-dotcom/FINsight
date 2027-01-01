# FINsight — Unified Intelligent Financial Management Platform

Tap the active profile name to switch workspaces. The gold check marks the current profile. In Coach chat, open Session privacy for sharing and history details, or use Latest reply to return to the end of a conversation. Groq sharing starts off.

Open Money centre → Calendar to browse the schedule. Swipe or use the arrows to change months. Tap a marked date to see its entries, use Jump to month to find scheduled months, or choose All dates to restore the full list. The calendar uses India time.

The dashboard balance cards feature a lakeside sunrise for Personal, a city skyline for Business, moonlit hills for Freelancer and a golden orchard for Merchant. Touch or hover over a card to move the scenery. The system’s reduced motion setting keeps the illustrations and shortcuts still.

In a connected dashboard, tap **Trends** on the balance card to explore six months of cash flow. Choose Net, Money in or Money out, then tap a month or drag across the line. The latest month is partial. The eye hides figures on this card only.

On connected phones, tap the magnifying glass in the dashboard header to search your current profile. Clear the query with × or enable **Include my other profiles**. To sign out, open **Account settings → Log out** and confirm.

In the connected app, authorised hosts can open **Profile → Advanced Demo Tools** and choose 3, 6 or 12 months, a personal spending level and an income and demand trend. Open **Demo guide & health check → Present all four profiles** to compare months. The eye reveals the figures. Resetting replaces demo edits and ends guest access.

FINsight is a Flutter engineering project for understanding spending, commitments and affordability. Choose a local demo or the authenticated four-profile app backed by FastAPI and PostgreSQL. Both modes simulate payments. Use fictional data only.

In the connected app, tap the profile name to switch workspaces. On phones, a sheet shows the current profile with a checkmark. Swipe down or tap Cancel to stay in that workspace. On iOS, drag a scrollable list to dismiss the keyboard. Open search from the desktop sidebar or press Ctrl+K (⌘K on Mac). On Business, Freelancer and Merchant home screens, select a month in the six-month chart to compare incoming and outgoing amounts. Open the chart’s report button for the full breakdown. Page transitions, workspace changes, dialogs and progress meters follow your device’s reduced-motion preference. In the native iOS layout you can swipe from the leading edge to return from eligible detail pages. Progress bars animate while the accompanying figures and accessibility values show the current result immediately.

[Run the Milestone 09 showcase, review the architecture and rehearse deployment](deploy/README.md)

## Connected mode

Follow the [backend setup, database and test guide](backend/README.md) for first installation and exact startup commands. After setup, visit [the connected app](http://127.0.0.1:8018/), register and create your first account. New profiles start empty. Connected mode does not switch to demo on network failure.

Build from the project root with `flutter build web --release --dart-define=BACKEND=true --no-web-resources-cdn --output=build/connected`. Serve that directory through FastAPI on the same origin. View the [API explorer](http://127.0.0.1:8018/docs) and [engineering results](PROJECT_STATUS.md).

## Connected workspaces

| Profile | Second tab | Third tab | Fourth tab |
|---|---|---|---|
| Business | Payments opens invoices and payables | Books opens statements | Planning |
| Freelancer | Clients | Projects | Finance |
| Merchant | POS opens sales | Inventory opens stock | Finance |

Each work profile keeps Home and Coach. Select **Activity** for the cash register, **Targets** for goals and Business viewer access, or **Payments** above a workspace for standalone payments. Use the document workflow to settle existing invoices and sales.

Open **Planning** or **Finance** to track accounts. Main starts with existing activity. Choose **New account** to add an opening balance and **Transfer** to move tracked funds internally. Select an activity to change its category or account. **Reconcile** compares a counted balance with the recorded one. **Set budget** sets a monthly category limit across accounts. These management balances are separate from the Business journal.

Use **Scan receipt** to review a PNG or JPEG before posting. Use **Import CSV** with the [statement fixture](IMPROVEMENTS.md#statement-fixture). Select each row to match a same-day entry or post a new one. Verify the selected account first. A match locks the reference and leaves the balance unchanged. Closing the preview discards unprocessed rows.


- On **Personal → Home**, choose **Receipts & review**. Upload a sample receipt or paste its text. Check the date, amount, merchant, category and account before saving. The inbox lists possible duplicates and expenses needing review.
- **Personal planning** schedules fixed loan instalments, compares repayment strategies, tracks subscriptions and sets an emergency fund goal. Review suggestions before adding a schedule. Payments remain simulations.
- Open **Money centre** from the calendar icon in any connected profile. Review upcoming commitments, mark alerts as read, search records, inspect the audit view, view Coach calculations or save private images. **Reports → Compare all four of my profiles** opens a temporary comparison. Close it with **Show only**. Browser printing includes the currently displayed profiles.


- In **Freelancer → Clients**, add a client, create a project with a budget and log billable time. Open the project to invoice hours, a fixed amount or a completed milestone. **Invoices** shows receipts, outstanding balances, QR requests and printable invoices. **Time** groups work by week and month.
- In **Merchant → Inventory**, add a supplier in **People**, then add a product and choose **Set SKU & price**. Use **Stock** to transfer units or receive orders. **New sale** opens the cart. Review the total, issue the bill and record payment in **Sales**. **Closing** compares counted net receipts with the ledger. Returns record the refund in the merchant ledger. Any customer reimbursement is separate.
- For either document, choose **Payment QR** and use another fictional user's Personal Pay screen to scan or paste the request. Confirm the simulation, then close the QR or refresh the receiver's workspace. These codes expire after 24 hours and cannot be saved as reusable beneficiaries. For PDF export use **Print / PDF** in Chrome and choose **Save as PDF**.

## Payment ecosystem · Connected simulation

Use two fictional users on separate browser profiles. Open **Personal → Pay** and create a ledger account if needed. On the receiving side, choose **Receive** for a Personal account or **Merchant → Pay → Receive by QR** for a merchant sale. An amount is optional. Select a validity period and generate a request. The FINsight ID is reusable and the QR request is single-use.

On the payer side, use **Scan QR** on HTTPS or localhost. Allow camera access and centre the code. Move closer or farther away if the image is unclear. Alternatively paste the request in **Pay anyone**. Verify the display name, profile and ID. A saved beneficiary uses the reusable ID for a new payment. Enter the source and amount, review, then confirm or cancel. A dismissed review stays pending. **Receipts** provides search, status filters and a timeline. The destination can refresh **Received payments** to see incoming entries.

**Bills & recharge** offers demonstration prepaid and postpaid plans and one-time bills. Enter fictional numbers and choose an operator manually. Reviewing a bill adds an obligation to Plan. If you cancel the payment, pay the outstanding bill from Plan or end the schedule. **Transfer between accounts** moves funds between your own accounts without changing your spending.

All operations are simulated. There is no real carrier, bank or UPI connection. See [routing, accounting and QR limitations](ARCHITECTURE.md#simulated-payment-routing).

## Planning and reporting update

Upgrade to Alembic head 1220 and rebuild before using the connected app. The [demonstration and verification guide](IMPROVEMENTS.md) covers the tested paths and the remaining roadmap.

- **Personal Home** opens the Safe to spend calculation and review list. From an account, use **Check statement** to compare a daily closing balance.
- **Track** imports a statement from the upload icon. Use **Reports & analytics** to select a period, inspect a category and export CSV or print in the browser. **Coach** opens supporting records for simple ledger questions.
- **Plan** includes net worth, loan instalments, virtual gold, budget reuse, goal pacing, schedule controls and insurance claims. Other profiles have their own Plan registers for invoices, projects and stock.
- **Account settings** offers display name, password, active sessions, motion controls and a visual cover. Continue using fictional information.

## Milestone 08 · Release qualification

In connected mode, Track pages through work activity in groups of 20. Merchant Pay also searches refundable sales by reference, date or label. Personal downloads transaction pages for reconciliation and fetches policy images only on **View attachment**.

**Account settings** beside Switch profile permanently erases the signed-in account and its four profiles after password verification and typed confirmation. Existing backup copies may remain. Use disposable accounts. See [qualification results and limits](PROJECT_STATUS.md) and the [recovery drill](backend/README.md#release-qualification).

## Milestone 07 · Connected work profiles

Run `alembic upgrade head` in the activated backend environment and rebuild connected web. Sign in, then use **Switch profile** beside Log out. Each profile opens its own Home, Pay, Track, Plan and Coach tabs.

| Profile | Record in Pay | Review and plan |
|---|---|---|
| Business | Receipts and payments | Monthly net cash flow and one optional read-only viewer in Plan |
| Freelancer | Dated client receipts and expenses | Monthly receipt target and variation over the preceding five months |
| Merchant | Sales and partial refunds against a sale | Daily and monthly net sales, refundable amounts and net sales target |

Track shows six months and the underlying activity. Coach uses each profile’s own figures. Entries are append-only records, and targets repeat monthly. Business sharing reveals your account name and current monthly net to the selected registered account until revoked. Use fictional accounts only.

## Milestone 06 · Saved forecast accuracy and history controls

Open **Reports & analytics → Forecast & score history → Monthly errors**. The first saved spending forecast from each of the last 12 closed months counts once. Months without an estimate are skipped. Under **Manage saved history**, confirm removal of observations older than that window, or delete a single dated snapshot on its card. Deletion is permanent for the active history. Ledger transactions remain unchanged.

**Forecast accuracy → Rolling vs trend ranges** compares two methods on reconstructed day-15 forecasts. This experiment leaves live forecasts unchanged.

## Milestone 05 · Forecast and score history

Apply `alembic upgrade head` in the activated backend environment. Open **Reports & analytics → Forecast & score history** and choose **Save today’s snapshot**. This keeps the first observation of each India calendar day, including the illustrative score and any available spending estimate. Returning after month-end shows actual net spending and the difference. No historical scores are invented.

Use **View transactions** under a period summary to page through posted activity or select a spending category. **Forecast accuracy** groups historical range coverage by prior income pattern.

## Milestone 04 · Forecast accuracy and local Coach

Open **Track → Reports & analytics → Forecast accuracy** in connected mode. Expand a month to compare reconstructed predictions with actual spending. Four consecutive closed expense months unlock baseline results. Ten unlock the first paired machine learning comparison. The experiment leaves the live forecast unchanged.

In **Coach**, enable **Local AI · Ollama** to try “How much might I spend by month-end?” and select a suggested follow-up. The switch starts off. With it enabled, question text with digits masked and limited context goes to Ollama running on the backend host. Avoid personal details. See the [local setup](backend/README.md#local-ollama-and-backtesting).

## Milestone 03 · Personal intelligence

After applying the migrations, sign in and select **Reports & analytics** on Home or Track. Compare the current week, month, quarter or year with the preceding period, or choose a custom date range. Open Financial health to inspect available factors. Use the monthly feed to save or dismiss evidence. Month-end scenarios need posted expenses in all three preceding months. Empty histories display an explanation.

In Plan, preview a purchase, monthly charge, savings reserve or income change. Coach can answer questions such as “What changed last month?” and “How much might I spend by month-end?” Figures come from deterministic ledger services.

See [methods and assumptions](ARCHITECTURE.md#personal-intelligence-engine) and [the endpoint guide](backend/README.md#milestone-03-intelligence-api).

## Repeat the four-profile Chrome checks

Start a fresh disposable server with `tool/phones.sh` on loopback. With Chrome installed and `playwright-core` resolvable, run the following from a second terminal using the temporary paths printed by the server.

```sh
node tool/three_phones.cjs CERT_PATH ACCOUNT_FILE --profiles
```

Each profile gets a separate Chrome window and session. Freelancer uses the seeded Business identity in its Freelancer workspace. The test posts and reverses a fictional income entry, so use disposable records only. The test also checks for leftover password fields after login. For simultaneous settlement and reconnect checks, use a fresh demo and run the same command without `--profiles`. The optional `--isolated` flag selects a separately launched loopback test instance on port 8461 instead of 8460.

## Run the independent demo locally

Use Flutter 3.47.9 stable with Dart 3.13.7, the verified SDK pair. From this directory run

```sh
flutter pub get
flutter analyze
flutter test
flutter run -d chrome
```

For a release web build run `flutter build web --release`. Android, iOS and macOS runner projects are included. See [project status](PROJECT_STATUS.md) for native build limitations.

## Try the Personal demo

1. Select Personal. Home shows ₹1,84,250 from ₹1,60,700 opening balance plus ₹62,000 income less ₹38,450 spending.
2. Choose See all to inspect seven initial transactions in Track. Search by description or merchant, combine filters, or change the date order.
3. Open Plan. A ₹50,000 budget leaves ₹11,550. Reserving ₹1,750 for utilities leaves ₹9,800 safe to spend.
4. Enter `12000.25`. The preview leaves ₹1,72,249.75 in the account and shows a ₹450.25 budget shortfall. It creates no record.

## Test a transaction

From Home or Track choose Add Expense. Enter `500`, a description and optionally a merchant. Choose Bank or Cash, a category and a date. Save with today's date. Home now shows ₹1,83,750 balance and ₹38,950 expenses. Plan shows ₹11,050 of budget and ₹9,300 safe to spend. Open the record in Track to edit it or confirm Reverse. Reversal restores the totals and retains a marked record. Add Income credits the selected account.

Use only fictional data. This demo has no persistence or backend integration. A page reload resets all changes. No backend or model installation is needed. Business, Freelancer and Merchant remain placeholders.

## Explore the other Personal workflows

- **Home** shows account histories, cash flow, budget progress, commitments and an illustrative four-factor score. Missing trend months are marked as missing.
- **Pay** simulates a transfer to a demo recipient as a spending transaction. Review, confirm or cancel. Dismiss review to keep the request pending. The initially empty Cash account demonstrates failure without a debit. Reverse a completed payment from history.
- **Plan** starts on What if. Use Budgets for the current month and optional category allocations. Bills supports editing and simulated settlement. Goals reserves contributions inside the existing balance. Insurance holds fictional policy metadata and one optional PNG or JPEG per policy, up to 3 MiB and 16 megapixels. Never attach private documents.
- **Coach** answers supported spending, savings, budget, category, purchase and commitment questions using local calculations. Answers capture the figures when asked. A three-month average estimate appears only with spending records in each preceding month. No trained AI is running.

## Engineering references

- [Architecture and financial rules](ARCHITECTURE.md)
- [Verified status and next milestone](PROJECT_STATUS.md)
- [Development roadmap](DEVELOPMENT_ROADMAP.md)
- [Contributor and agent instructions](AGENTS.md)

## Payroll and client work

In connected Business Home, open **Payroll & operations**. Add an employee and prepare monthly pay or submit a reimbursement. Review the net amount in Approvals. Confirming creates a payable that you can settle in Books. Accounting shows department spending, period results and journal detail. Add a customer in Books to create itemised quotes. Issue each invoice manually after checking totals and the next due date.

In connected Freelancer Home, open **Proposals & retainers**. Convert a lead or use an existing client, then record an accepted proposal to create a project. Log changes in Delivery. For hourly invoices, select the individual unbilled sessions you want to include in the project workspace. For a monthly retainer, finish logging time before issuing the cycle. The invoice consumes all remaining billable sessions for that service month and adds overtime above the included hours. Later entries require separate review and billing.

Use Collections to log follow-ups. Search within a section and use the browser print action to save the filtered report. These workflows record the owner's decisions locally in the connected service. They do not send messages, collect signatures or move real money.

## Merchant deliveries and checkout

Open Merchant → Inventory → Stock. Tap a purchase order to receive all or part of the outstanding quantity. Cancel the remainder with a reason if the supplier cannot deliver. Use **Count shelf** to record a physical count, review the variance and inspect shelf count history. Stored units stay separate.

Open Sales → Record payment to enter a partial or full payment. For cash, enter the amount applied to the bill and optionally the cash tendered. Check change before recording. Only the applied amount enters simulated sales.

## Work Coach

In connected Business, Freelancer or Merchant, open Coach → **Ask Coach & explore scenarios**. Review the current month and operational alerts. Try an additional receipt and cost under **What if?** to see their impact without saving them. The forecast card compares a three-month average with a last-month baseline when enough activity exists.

Ask about income, outgoing cash, operations, health, comparisons or forecasts. “Tell me more” uses the latest topic. The last ten exchanges stay in the open screen. Clear the conversation or leave the screen to discard them.

Optional local routing requires Ollama on the API host with the configured OLLAMA_MODEL (default gemma3:1b). For unmatched financial questions, only the masked wording and previous topic are sent to loopback. Avoid private details. A model can choose the wrong topic. Check the figures against the underlying records. The Coach cannot execute financial commands.

From the backend environment run `python evaluate_work_coach.py` to compare raw classification and the combined router on synthetic questions. The showcase disables local inference by default.

## Advanced Demo Tools

In a connected local development instance, open the account settings icon in the profile header. At the bottom, choose **Advanced Demo Tools → Generate demo**. The app returns to Home with a simulation banner. Switch profiles normally. The same workspace survives reload and login. To restore the original workspace, return to the same control and choose **Clear demo**. This also removes edits made inside the simulation. Reload other tabs for the same administrator after either switch.

The disposable local `backend/showcase.py` account is enabled automatically. For a local development server, set `FINSIGHT_DEMO_ADMINS` in the backend environment to a comma-separated list of trusted existing user IDs. Restart the backend and refresh the browser. Keep identifiers out of version control. The default is no access. Hosted deployments and the standalone Flutter fixture app do not offer this feature. The local database role needs permission to create schemas. Clear the simulation before disabling the allowlist, changing schemas or sharing a backup.

Choose 3, 6 (default) or 12 rolling months ending today in India time. A rolling interval may include a partial month at each end. Spending style scales variable Personal purchases. Growth, seasonal and declining scenarios affect salary and Business billings. The six-bar charts include the current month and five earlier months. The first and last calendar periods can be partial. The demo does not run a background clock. Reset simulation replaces only the simulated workspace after confirmation. The demo guide shows activity counts and a sample recipient QR. Use Financial review for presentation mode and a printable sample statement.

## Financial review

In the connected app select the graph icon in the header or press Alt+R. Choose a date range or an April–March financial year. Tap activity tiles and spending labels, preview a cash statement and use browser print to save PDF. Drag handles reorder cards. Swipe or use the chevron to fold a card. Star shortcuts to prioritise them. Order, favourites and scenario drafts last for the current signed-in workspace session. Dark theme and masking apply to the review screen. The cover in Settings hides the whole app and can activate after five idle minutes. A six-digit screen PIN is a convenience feature that resets on reload. Sign out on shared devices.

Ctrl+K opens search. Try “show expenses last month” or “find sales today”. Turn on **Include my other profiles** to preview up to 20 results per additional profile. Settings offers recent sign-ins, a guide and a confirmed unencrypted JSON download of the core ledger. It excludes files, policy references, login records and specialist plan histories.

In Merchant, scan into the cart search and check the product before adding it. Opening cash is recorded once per day and stays separate from closing net receipts. In Business, approved payroll cards offer printable payslips. In Freelancer, use the review to model rates and see payment delays, workload and concentration.

Work Coach can select installed, configured local models. Use OLLAMA_MODEL and optional comma-separated OLLAMA_ALTERNATIVES for locally provisioned model tags. The displayed time includes network and calculation time. Optional chat memory retains up to ten answers in this session. Dictation is disabled by default. With FINSIGHT_LOCAL_DICTATION=1 the browser may offer on-device dictation if local speech recognition and a matching language pack are available. A transcript fills the question field for review. No question is sent automatically.

After setting a session PIN on Android, iOS or macOS, the cover can offer biometric reveal if the platform reports enrolled biometrics. It uses the device prompt and retains the session PIN fallback. The cover does not replace account authentication.

## Phase 14 release qualification

Run `tool/qualify.sh --release` from a configured development checkout. This checks Python dependencies, lint, migration drift, API and financial regressions, archive recovery, large-history performance, Flutter analysis and tests, both web builds, a browser test subset, a Chrome walkthrough and an ARM64 Android preview. Install the locked dependencies and migrate the development schema first. Follow [backend setup](backend/README.md) for PostgreSQL, including the dedicated finsight_test database. Use a role that can create disposable databases. Never point the test environment at customer data.

The release run needs Flutter, the Android SDK with ANDROID_HOME, JDK 21, Node with playwright-core resolvable, Chrome, curl and OpenSSL with -addext support. It writes build/qualified and build/qualified-standalone separately from the connected preview. The Android preview has a disposable signing identity and an intentionally inactive API host.

To repeat only the interactive checks after building, run `tool/release_chrome.sh`. It binds HTTPS to 127.0.0.1 on port 8458, creates its own synthetic account and opens a separate Chrome window. Leave the window at its automated size. The test certificate is scoped to this run. Neither system trust settings nor existing browser profiles need changes. A normal exit stops the server and removes the temporary database and key. The [qualification record](PROJECT_STATUS.md#phase-14-local-release-qualification) lists the remaining deployment requirements.

## Phase 15 private beta

The release runner builds the connected web and Android previews with CLOSED_BETA=true and tests both forms of the sign-in screen. Hosted signup is closed by default. See [pilot provisioning, rollout and rollback](deploy/README.md#phase-15-production-rehearsal) and [remaining external gates](DEVELOPMENT_ROADMAP.md#phase-15-release-gates). Use synthetic data only.

## Phase 15I · Three-phone demo

Use the connected development setup, OpenSSL 3 or later, a running local PostgreSQL cluster with disposable database creation rights and the installed backend environment. From the repository root run `tool/phones.sh` for local testing. The default listener binds only to 127.0.0.1 with a temporary certificate. For actual phones on a private Wi-Fi network use the Mac's LAN IP and absolute paths to an existing matching certificate and key. The certificate must be trusted on all three phones and cover the IP address. Keep keys outside the project and web directory.

```sh
PHONE_HOST=192.168.1.20 PHONE_CERT=/private/path/chain.pem PHONE_KEY=/private/path/key.pem tool/phones.sh
```

1. Open the address printed by the launcher on the first phone. Allow inbound TCP 8460 on the private network only. Do not expose the server publicly. If clients cannot see each other, check Wi-Fi client isolation. The default loopback address only works on the Mac.
2. Read the temporary JSON file privately on the host. Give each tester their own generated email and password. Use separate browsers or devices. The top demo strip opens a join QR with the server origin only.
3. The first user opens Personal, the second Merchant and the third Business. The third can switch to Freelancer. Each account has six rolling months of fictional history. The users are saved Personal beneficiaries. Use a Merchant or invoice QR to credit that workspace. A beneficiary transfer credits the recipient's Personal account.
4. Create a Merchant payment request. In Personal → Pay scan or paste the request, review and confirm. Check the receiver and the resulting sale. Repeat using Business and Freelancer invoice QRs. Active receivers check for changes every three seconds. Connection loss retries reads. Check receipt history before manually retrying a payment.
5. Run `tool/phones.sh publish` in another terminal after web changes. A successful web build switches the shared release link. Each active tester can save edits and tap the update prompt to reload. The running database stays in place. A backend restart creates a new disposable session. This command never updates installed APKs.
6. In the original interactive terminal type RESET for new accounts and history or STOP to finish. Both remove the current temporary database and credentials. No recovery is provided for a discarded demo. Graceful shutdown is required. After a machine crash inspect orphaned fsphones databases and temporary files privately.

Use Personal → Plan → Virtual gold for the [Gold API](https://gold-api.com/assets/gold) XAU/INR reference. The screen shows quote time, indicative 24K holding value, change from cost and a 24K, 22K or 18K weight calculator. Review and save to change the recorded valuation. The feed requires internet access from the backend. It checks once per minute while the screen is open, with a shared per-process cache. Old quotes and fetch failures disable price adoption. The quote excludes retail charges. Trades remain simulated.

## Phase 16 connected workflows

Open **Account settings → Personalise** in any workspace. Choose dark appearance, switch navigation, shortcuts and tours to Bahasa Melayu, reorder the four Home shortcuts, or schedule a review. Other content remains in English. The tour links into the selected workspace. Preferences, scheduled notices and gold thresholds last for the current session. Changing accounts or demo datasets clears them.

Review reminders work while the app is running. Optional browser notifications require permission and browser support. Background tabs may delay them. Personal gold alerts watch fresh indicative quotes while Personal is active. The history lists recorded buy, sell and price entries, so it can differ from a continuous market series. No alert initiates a trade.

In Personal, **Save draft** on a new, unsplit manual income or expense keeps the entry out of the ledger. When offline, keep the page open and signed in until Track → Drafts shows Synced. Pending drafts retry every 30 seconds or on Sync drafts. Closing or reloading before sync loses unsynced edits. Review and explicitly post or delete each draft. Each account can store up to 20 synced drafts.

Enabling budget renewal copies the most recent active budget and category limits into an empty month on login or session refresh. An archived latest plan stops renewal. Existing months, balances and transactions stay unchanged. Money centre search includes previous revisions from edits and reversals made after this upgrade.

### Deployment candidate

Use the [closed pilot packaging and rehearsal guide](deploy/README.md#package-and-rehearse-a-closed-pilot) to build a commit-specific archive, verify its checksum and simulate a database outage in an isolated cluster. The deployment target is the connected web app with synthetic accounts and public registration closed.

### Three phones on different networks

The Render Blueprint in `render.yaml` targets the feature/payment-ecosystem branch. Use a fresh dedicated database and only synthetic records. The web service builds Flutter and serves it alongside the API on the provider's HTTPS origin. Check /ready before sharing the URL. Sign in as personal@example.com, merchant@example.com and business@example.com with the corresponding generated PERSONAL_DEMO_PASSWORD, MERCHANT_DEMO_PASSWORD and BUSINESS_DEMO_PASSWORD values from the private service environment. These initialize accounts only once. Changing an environment variable later does not reset a password. Keep the database and generated keys across restarts. The local Wi-Fi login sheet is separate.

Active phones check incoming payments roughly every three seconds. This short-lived demonstration has no durable erasure journal, external Ollama service or production backup guarantee. Review the free database expiry date before scheduling the demo. For a local bootstrap check, build with tool/phones.sh publish and run tool/test_cloud_demo.sh in the activated backend environment with PostgreSQL tools installed.

### Direct Android installation

For the three-account Render demo, run `tool/android_demo.sh 1.0.0 1` with Flutter dependencies installed, Java 21 and ANDROID_HOME set. Share only the APK from the sibling FINsight-APK folder with testers. The direct build uses the hosted API, native refresh storage and incoming payment polling. It requires an internet connection.

Keep the entire private signing directory backed up securely outside source control. It defaults to `~/Developer/.finsight-android-signing`. To use another location, set FINSIGHT_SIGNING_DIR to the restored directory before building. A missing directory creates a new identity, which cannot update previous installations. Never share the signing directory with testers.

For an update, use the original signing identity and an increased build number, for example `tool/android_demo.sh 1.0.1 2`. Install the new APK over the previous copy. The app does not automatically install Android updates. The .preview build has a separate application ID.

### Android sign-up

Android 1.0.1 adds **Create an account** below Log in. Enter a display name, email and matching password (12–128 characters). Registration signs the new user in with an empty Personal workspace. Use simulated financial records only. This demo does not verify email ownership or send reset emails. Never reuse an important password.

The Render phone service enables self-registration for native requests without a browser Origin. The web client stays login-only. This is a public registration endpoint with rate limits. The native header is a client convention, not device attestation. Other hosted pilots retain their existing registration settings. For direct updates keep the original key and increment both version and build number.

### Android 1.1.0

Build with `tool/android_demo.sh 1.1.0 3`. Install over 1.0.1 using the same signing identity. Sign out and back in after a server update if Settings is missing the simulation option. Open Account settings, scroll to Advanced Demo Tools and select Generate demo. Six months is the default. Reset replaces the current simulation and Clear demo removes it and returns to the original account. Credentials and enrollment are unchanged. The sandbox is private to one account, including all four of its profiles. For transfers between accounts, exit private simulations first. The phone server serializes generation and permits up to 12 simultaneous private datasets for the whole service. Clear unused simulations to release space.

From Android 1.8.0 the phone service combines nearest-example routing, ledger calculations and server-hosted FLAN-T5 guidance. It uses no external AI API. Try “What is my daily allowance?” in Personal or Operations in the other three Coaches. Local Ollama remains available in separately configured local builds.

Use Android's document picker for ledger JSON and Personal CSV, and system Print for PDF. Dictation requires Android 12 or later and an available on-device recognition service. Review reminders use inexact Android alarms and notification permission. Reopen after a reboot to reschedule. Gold thresholds are checked only with an active quote feed. Preferences and pending drafts use device secure storage per workspace. Reopen Track to resume pending draft sync after restart. Unsynced changes can be lost after uninstall, storage failure or clearing app data. These drafts never post money automatically.

Require device unlock is optional. Android's enrolled credentials protect the local view on launch and after a pause. This is separate from account authentication. Newer APK notices use the backend build number. Distribute signed updates separately. See DEVELOPMENT_ROADMAP.md for remaining work.

### Android 1.2.0 · build 4

Build with `bash tool/android_demo.sh 1.2.0 4` using the existing signing key. Install over 1.1.0. Use the matching cloud_demo.py server. Only use fictional financial details.

For three phones, sign in with separate accounts. On the first phone open Settings → Advanced Demo Tools and start six months of activity. Use Invite a phone. On the second phone, outside a simulation, choose Join a simulation and enter the code. Issue a fresh code for the third phone. Each code lasts ten minutes and replaces the last code. Invite only people you trust.

Each guest gets a distinct fictional account. Use simulated QR payments between members. Leaving disconnects the guest and retains their fictional history in the group until the host clears or resets it. A group allows three guest entries in total. Clearing or resetting disconnects everyone. Sign back in if prompted. These changes leave the original accounts separate.

Open Settings in each profile to use planning worksheets. Saved rows belong to that workspace. Calculations and approval labels are for planning only. They do not issue pay, post sales, settle invoices or change stock. Rates are entered manually. The last saved worksheet view can be read on Android after a connection failure. Photos, default profile and saved Coach answers are device preferences. Sharing sends a copy outside FINsight.

### Android 1.3.0 · build 5

Install over build 4 with the same key. Build with `bash tool/android_demo.sh 1.3.0 5`. Run `bash tool/verify_android_update.sh ../FINsight-APK/FINsight-1.2.0.apk ../FINsight-APK/FINsight-1.3.0.apk` to compare package, signing identity and version against a trusted prior installer. The tool prints a checksum and never installs automatically.

- Outside a simulation, open Account settings → One-time recovery code. Enter the current password and save the code privately outside the app. On the sign-in page, Use a recovery code requires the email, code and a new password. Changing the password or generating a replacement invalidates the prior code. Recovery signs out every session. There is no email-based reset. Keep the code private.
- During an active online session outside a simulation the connection banner flags newer sign-ins. Review sessions in Account settings and sign out unfamiliar sessions individually. Login times do not identify physical hardware.
- In each profile, open Money centre while connected to cache monthly totals on Android. A connection failure while signed in offers the most recent available read-only summary. Offline login, automatic payment posting and unattended transfers are unsupported.
- Personal subscriptions can create monthly bills. Business attendance, approved orders and positive tax balances can create payables. Freelancer pricing, opportunities, contracts and retainers can create projects. A foreign receipt can record converted income using a manual rate. Merchant promotions can record a sale against selected stock. Expand a saved worksheet and confirm the destination and amount. Two phones cannot link the same row twice. Removing a worksheet leaves its linked entry intact. The 1.2.0 planning-only description above applies to the older build.
- Gold history distinguishes saved valuations from observed market quotes. The cloud demo keeps the last recent quote seen per UTC day and shows up to 365 observations. No historical prices are invented.
- In Saved replies, opt in to keeping up to 20 distinct answers per profile on the device. Clear saved history also stops automatic saving. With embedded topic matching, selected questions about monthly flows can receive figures in Malay, Hindi, Tamil or Malayalam.

Only fictional records belong in the hosted demo. Linked actions affect simulated records. They never instruct an external bank, brokerage or tax agency.

### Android 1.4.0 · build 6

Install over build 5 with the same signing key. Build with `bash tool/android_demo.sh 1.4.0 6` and compare with `bash tool/verify_android_update.sh ../FINsight-APK/FINsight-1.3.0.apk ../FINsight-APK/FINsight-1.4.0.apk`.

- Upgrade all your phones before enabling authenticator codes. Outside a simulation, generate a recovery code in Settings and keep it privately. Choose **Authenticator app**, scan the QR or enter the key, then confirm within ten minutes. A used code cannot sign in again. Wait for the next code. Enabling or disabling ends other sessions. Recovery removes the authenticator. Replace the recovery code after changing your password. **Change login email** ends all sessions. It changes your sign-in identifier without checking mailbox ownership.
- Hosted startup creates `phone_demo.factors`. Preserve POLICY_SECRET securely across deployments and restores. A different key cannot read existing authenticator secrets. The backup rehearsal invalidates recovery codes, so arrange access to authenticators before restoring.
- In Business, Freelancer or Merchant, open **Team access** in Settings. Use the other person's teammate ID in the same workspace. In a group simulation join the room first, then use the ID shown inside it. Grant one role per teammate per profile. A reviewer decides pending requests. The owner retains payable creation. A timekeeper logs billable minutes for one project. A cashier records sales of one item at the owner's price, optionally earning points for a fictitious alias. Revoke access from the owner's screen. Refresh before retrying a stale action.
- Expand **Cash flow scenarios** in a single profile report with three consecutive completed active months. Adjust projected inflows and outflows independently. The preview repeats the next month's estimate for three months. It leaves the ledger unchanged. The mean, recent weighted mean (3/2/1) and median are scored by absolute net error on older consecutive windows. The mean wins ties and is the default without test history. The printed baseline remains a simple average.

### Android 1.5.0 · build 7

Build with `bash tool/android_demo.sh 1.5.0 7`. Compare with `bash tool/verify_android_update.sh ../FINsight-APK/FINsight-1.4.0.apk ../FINsight-APK/FINsight-1.5.0.apk`. Install over the previous signed version.

- **Settings → Active sessions**. Outside a simulation, mark your phone trusted using a password and an authenticator code when enabled. Selective sign-out preserves the current session and trusted sessions. Trust attaches to a session in `phone_demo.trusted`, expires with it and never bypasses authentication.
- **Gold market → Gold price alert**. Android 8+ can schedule one device-wide 24K INR per gram threshold. The phone contacts Gold API directly without FINsight credentials. Checks run roughly every 30 minutes when Android permits. Quotes older than five minutes are ignored. Sign-out leaves the alert in place. Clear it on a shared phone. A reboot ends the watch.
- **Money Centre**. Open a profile while online to refresh its encrypted Android cache. While signed in but disconnected, view monthly flows, up to 40 entries each for alerts, calendar and coach, and run local scenarios. The fourth forecast method fits a line through the previous three active consecutive months. The shortfall preview subtracts one observed mean absolute error. These estimates do not post entries.
- **Business → Payroll**. Check the run list, then prepare up to 20 current-month drafts using base pay. Prepare individual adjustments first. Pending and approved pay for that month is skipped. Approve drafts individually. In Purchase approvals link an approved order to a payable, then track ordering, receipt and closure. Stage changes only update the worksheet.
- **Freelancer → Retainers**. The run lists the next eligible cycle per retainer including overage. Issue up to 20 invoices with a common due date. Insufficient budget rolls back the run. Review any older outstanding cycles before running another batch.
- **Merchant → Team access**. Set a location and optionally permit stock receipts for a cashier's assigned product. Location summaries count delegated activity against shared stock. Owners redeem non-cash rewards by alias, points and description. Redemptions update the rewards register without changing receipt totals.
- **Release verification**. Run `backend/.venv/bin/python tool/watch_release.py 7 --commit "$(git rev-parse HEAD)"` after deployment. Add `--samples 5` to check once per minute for five samples. Any failed readiness, health, version or sign-in boundary check yields a nonzero exit. This tool schedules no recurring hosted jobs.

### Connected worksheet and demo tools after 1.5.0

Run the matching backend and Flutter client together. Open Account settings and select the worksheet entry in each profile. Personal has 18 forms, Business and Freelancer have 7 each and Merchant has 6. On Android, load the worksheet online first to use a cached form offline. Review pending drafts in order after reconnecting before saving. Signing out clears private local drafts.

Use the payment receipt area to set optional limits or flag and resolve a successful simulated payment privately. Notes never initiate refunds. In Merchant, allocate stock from Main to a named location before assigning that stock to local operations. Use the same location name for the team member. In a simulation, open the guide for the four-profile walkthrough. See the [coverage and limitations](DEVELOPMENT_ROADMAP.md#sections-1430-follow-up-after-150).

### Android 1.6.0 · build 8

Build with `bash tool/android_demo.sh 1.6.0 8`. Verify upgrade compatibility with `bash tool/verify_android_update.sh ../FINsight-APK/FINsight-1.5.0.apk ../FINsight-APK/FINsight-1.6.0.apk`. Check the matching deployment with `python tool/watch_release.py 8 --commit "$(git rev-parse HEAD)"` from this release commit using the backend environment.

### Critical reliability and recovery changes after 1.6.0

With LIVE_DEMO enabled, the sign-in screen starts a bounded readiness check. Sign-in, registration, session refresh and code-based recovery share that check. Only anonymous GET requests to /ready repeat while the host wakes. A recent success is reused for 30 seconds. A gateway failure after form submission can still require manual review. For example, try signing in before repeating a registration whose outcome is uncertain.

On Android, open Settings → One-time recovery code while signed in. Enter your password and a fresh authenticator code if enabled. Store the generated code outside the app. The Authenticator app settings show whether a recovery code exists. Generate another after changing your email or password. On the login screen, choose Use a recovery code. A successful reset consumes the code, revokes sessions and clears the authenticator. Set it up again after signing in. FINsight does not send recovery emails or verify mailbox ownership.

Save pending worksheet drafts before explicitly signing out on Android. This clears the current workspace's local worksheet drafts, cached worksheets and Money Centre overviews. Account preferences, opt-in notes and the separate transaction draft queue have their own retention rules.

### Physical Android acceptance checklist

Use three phones, three distinct fictional accounts and different networks on the same candidate version. Record the commit, device models, Android versions, timing, outcomes and any discrepancies. Keep passwords, codes, tokens and personal details out of reports.

1. After an idle period, launch on all phones. Measure time to sign-in. Check that one submission creates one session and that an unavailable service allows a retry.
2. Use Personal on A, Merchant on B and Business on C. Record the starting simulated totals. Pay a Merchant request and a Business invoice from A, then switch C to Freelancer and settle a separate invoice. Reconcile each balance, receipt and outstanding amount exactly once.
3. Disconnect B and reconnect after the next simulated payment. Check that the latest total appears without a duplicate. Verify A and C cannot view B's private worksheets.
4. On a disposable account, generate a recovery code with the authenticator enabled. Change the email, confirm that the old recovery code fails, then generate a replacement and reset the password. Confirm other sessions end, replay fails and the new password works.
5. Test a pending worksheet draft on a shared device. Explicitly sign out and verify the draft is absent after re-entry. Check a different account's local data remains isolated.

The isolated Chrome launcher accepts `--cold-start` with `--isolated` to simulate a single 502 before the Personal login. This is a local rehearsal only.

### High-priority connected features after 1.6.0

- **Personal → Account settings → Family budget**. Set the recurring monthly limit, then invite another account using its household ID and an alias. The recipient can accept or decline. Members see this month's shared expenses, including entries from before they joined, and can log expenses under their assigned alias. The author or owner can undo the newest entry. Remove a member or leave to end access. Previously shared entries remain in the owner’s budget. Refresh manually or leave the page open for a 20-second refresh. The service retains up to 12 months with activity, 10 invited or active members and 300 entries per month. Shared entries never debit an account. Months use Indian local time.
- **Personal → Account settings → Bills & reviews**. Inspect cumulative commitments through days 7, 30 and 90. Overdue bills count once until resolved. Use Plan to change schedules. Flag a successful payment from Receipts. Investigate, resolve or reopen the private case here. The receipt keeps its notes. Only fictional payments are supported. No bank dispute, automatic charge, notification to the recipient or refund is initiated.
- **Money Centre → Coach → Coach scenarios**. In each profile, ask a supported question and apply a percentage income drop or extra monthly cost. The hosted API uses the built-in intent classifier. Recorded flows determine the answer. Projections require activity in each of three completed months and show the baseline, changed net and evidence. No remote generative provider is connected.
- **Offline drafts**. A rejected Personal transaction draft stays in the queue with a reason while other valid drafts sync. Discarding the pending copy leaves any server copy intact. Android worksheets hold up to 20 drafts per profile, including a legacy single draft. Review and add them individually once online. Explicit logout clears pending worksheets. Ledger postings and shared changes still require a connection.

To rehearse on loopback, run the isolated three-phone launcher with `--cold-start --household`. The extra checks use a fresh household, test invitation and revocation with three accounts, and request four profile forecasts. Use only disposable test data.

### Direct Android update delivery

The next signed client adds an opt-in device preference under Account settings. While open, the app checks its authenticated release pulse. On Android 10+, a newer published build can be downloaded to Downloads on an unmetered network. Manual download is also available from the update banner. The Android installer always requires a user action. An APK already on 1.6.0 needs a manual upgrade to acquire this feature.

Release operators first verify the signed build against its predecessor with `tool/verify_android_update.sh`. For a public release, the expected GitHub Releases tag is `android-vX.Y.Z` and asset is `FINsight-X.Y.Z.apk` in the existing repository. Only advertise after checking anonymous asset access. Configure the matching 64-character lower-case checksum in `FINSIGHT_APK_<build number>_SHA256` on the backend. Unset it to suppress download offers. The client checks the SHA-256 digest, package, signing certificate, version and increasing build number before exposing the file. No GitHub token belongs on a phone. Without a published checksum, manual distribution remains available.

### Backup supervision

Use the backend virtual environment on a Unix PostgreSQL operator host with pg_dump, pg_restore, permission to create temporary databases, the correct ERASURE_DIR and a dedicated private directory on durable storage. Use a separate directory per source. Protect archives and the journal at rest and keep both outside Git. Archives are database dumps, not application-encrypted files. Only run against databases you administer.

From backend, run `python backup_watch.py run DATABASE /absolute/private/directory` for one due check or use `watch` in place of `run` under a supervisor for hourly checks. After 24 hours the job takes another archive, restores it to a new transient database, checks the schema and revoked credentials, drops that temporary database and writes an atomic report. Existing rotation keeps dumps for 30 days. The `status` mode exits nonzero on a missing, changed or 30-hour-old verified archive. Connect exit status or supervisor logs to an operator alert. The demo container has no configured durable external backup target. The repository’s disposable rehearsal is `bash tool/test_cloud_demo.sh`.

### Medium-priority connected features after 1.6.0

Use a matching backend and connected phone build. In **Account settings**, choose the review for the current profile.

- **Personal → Portfolio & markets** groups Investment worksheet entries by asset, compares cost with manual valuations and shows separate benchmark scenarios. Gold API quotes are indicative INR per gram with timestamps and availability. The 7, 30 and 90 day ranges use at least two observed prices per window in room-enabled deployments. Missing days are left empty. Purchases and manual prices do not drive these ranges.
- **Business → Financial year & GST** shows April–March journal balances and worksheet tax grouped by creation month and rate. Closing a completed year saves the reviewed statement. Later differences are flagged alongside it. Reopening requires a reason. The live ledger remains editable. Worksheet estimates do not establish filing liability or submit returns.
- **Freelancer → Contract signatures** shows your signing ID. Create a Contracts worksheet and use the intended recipient’s signing ID in the same workspace. Check the ID before sharing. The recipient refreshes this screen and accepts or declines. Pending offers can be withdrawn. Signed terms are locked and printable. This records account activity with typed names, without certificate-based identity verification.
- **Merchant → Sales** adds one unit for a unique, exact SKU or barcode scan within stock and basket limits. Check quantities before confirming. On Android, pair a Bluetooth Classic serial ESC/POS printer in system settings. Open an invoice, tap **Bluetooth receipt**, grant access if prompted, tap again and select the printer. Receipts use 32-column ASCII with INR. Check the paper before retrying. Print / PDF remains available for other devices and scripts.
- **All four profiles** can open a Vault image, use the document scanner action, check extracted details and save or remove a warranty date in Calendar. Paste text when server OCR is unavailable. Deleting the image removes its reminder. In Reports, select **Compare all four of my profiles** to model a fixed monthly forecast for 1, 3, 6 or 12 months and vary income. Select profiles carefully to avoid overlapping internal flows. Totals represent projected net flow, not an account balance. The forecast and review tools include Malay labels. Source data and some system messages remain in their original language.

No new service credentials or schema migrations are required. Use fictional documents, agreements and customer data throughout.

### Hybrid AI Coach · Android 1.8.0 (10)

Open Personal → Coach and choose Analyse spending or Budget left. In Business, Freelancer and Merchant open Coach → Ask Coach & explore scenarios and choose Income, Operations or Forecast. The Hybrid AI Coach switch controls assistance for that screen. Read the source on each response. Precise period/category lookups, unsupported requests, the static insight cards and separate scenario calculators can bypass inference. Use fictional data only.

The phone Docker build runs FLAN-T5 on CPU to select a reviewed next step for each profile, topic and cash-flow sign. The resulting 104-entry catalog contains no user data. At request time the server routes the question, calculates current figures and looks up the selection. No laptop, paid API, inference subscription or external chat service is needed. Try “What is my forecast?”, “Break it down” and “What should I do next?”. Short follow-ups use the prior topic only. They do not retain earlier amounts, time ranges or category filters. The ledger supplies all amounts. The output is guided financial education, with no free-form financial advice or ability to change accounts.

The image downloads the [quantized FLAN-T5 Small export](https://huggingface.co/onnx-community/flan-t5-small-ONNX/tree/76988c16f73cadb2c2e13e2d7d85608944223105) of [Google FLAN-T5 Small](https://huggingface.co/google/flan-t5-small) at build time. The installer verifies SHA-256 before the image runs a smoke test. ONNX Runtime uses one CPU thread per session. Missing or invalid catalog entries use built-in tips. Local servers without a catalog still admit one inference at a time, with an eight-second deadline. A busy worker, missing model or runtime error returns the built-in guidance and a fallback label. Cold starts of the free host can still delay login.

For a local server, install onnxruntime==1.32.0 and tokenizers==0.22.2 in the backend environment. Set FINSIGHT_FLAN_DIR to an absolute private model directory and run python app/intelligence/install_flan.py "$FINSIGHT_FLAN_DIR" from backend. Set FINSIGHT_COACH=hybrid. To reproduce the fast phone path, set FINSIGHT_GUIDANCE to a private output file, run python -m app.intelligence.hybrid "$FINSIGHT_GUIDANCE" and restart the server. Rebuild the catalog together with any guidance changes. For a separate server with loopback Ollama installed, choose FINSIGHT_COACH=ollama-hybrid and configure OLLAMA_MODEL. This allows Ollama to classify supported questions using the existing masked prompt and falls back to built-in routing if Ollama fails. Work profiles use direct rules first. Never expose Ollama to the public network.

Run pytest tests/test_hybrid.py with FINSIGHT_FLAN_DIR configured to include four real CPU inference tests. Set FINSIGHT_COACH=hybrid on both the isolated browser runner and the test backend to require a FLAN-T5 source in each profile journey.

### Optional Groq explanations on the phone service

Use a dedicated Groq **Free** organization only. Confirm its plan in the Groq console before enabling this integration. Never enable billing or use a paid organization for this setup. FINsight cannot independently verify the plan behind a key. Leave both settings unset if the plan is uncertain.

1. In the backend secret settings only, set FINSIGHT_GROQ_FREE_KEY to the Free organization key and FINSIGHT_GROQ_FREE_ONLY to 1. Do not put the key in Flutter, Git, logs or chat. Restart the backend with the existing hybrid configuration.
2. On Personal, Business, Merchant or Freelancer, open Coach, enable Hybrid AI Coach and opt into Groq for the current chat. Ask “What is my forecast?” then “Break it down”. A successful explanation is labelled Groq GPT-OSS 120B. The prior Coach source remains visible on fallback. Exact ledger lookups and greetings can bypass Groq.
3. Remove the server settings and restart to disable cloud explanations for everyone. Turn off the Groq switch to stop requests for an individual chat.

The optional short explanation mode sends a fixed instruction plus profile type, recognized topic and request type to Groq. The model sees no original wording, transaction amounts, identities or chat history. It generates educational text only. FINsight still calculates figures. Screening rejects certain unsafe or malformed replies but cannot guarantee accuracy.

The single-process guard admits at most six calls per rolling minute and ninety per rolling day across all profiles. Attempts count even on failure. Provider errors pause calls for a minute. Process restarts reset the guard and separate replicas have separate counters. The provider's Free plan enforces the actual account limits. No automatic upgrade or retry is built in. Check https://console.groq.com/docs/rate-limits before changing configuration.

Run pytest tests/test_groq.py from backend for synthetic HTTP transport tests. For isolated Chrome journeys set FINSIGHT_TEST_GROQ_FALLBACK=1 and FINSIGHT_COACH=hybrid with the FLAN catalog configured and no Groq credentials. This checks consent and fallback without provider traffic.

### Streaming Coach chat

Open Coach → Open Coach chat on Personal, or Coach → Ask Coach & explore scenarios → Open Coach chat on the work profiles. Try “I’m saving for a bicycle” and “How should I plan for that?”. The default Hybrid Coach uses the last topic. Turn on Chat with Groq separately for multi-turn conversation.

With consent, the server sends the profile type, current wording and up to six completed Groq exchanges within a bounded context to GPT-OSS 120B. Numbers are masked. Some sensitive patterns block cloud use. Names and other details can still appear in free text, so omit personal information. FINsight calculates account figures separately and does not include ledger results in the model prompt. Generated explanations are educational and can be wrong.

The app keeps up to twenty turns in memory per profile within the authenticated session. Clear chat resets history and consent. Closing the chat turns sharing off until re-enabled. Stopping a reply drops it from history. Reopening within the same session retains completed turns. No chat database or cross-device history is added.

POST /api/v1/coach/chat returns newline-delimited JSON. A start event carries optional calculated context. Delta events contain screened text from the provider stream. Only done commits a generated reply. A fallback event replaces any partial draft if the model is unavailable, over quota, interrupted or rejected. The same Free-only settings and shared request budget apply to both Groq features. For Chrome testing set FINSIGHT_TEST_CHAT=1 alongside the isolated fallback test flags.
