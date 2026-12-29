# FINsight architecture

## Connected Personal architecture

With BACKEND enabled, AuthGate restores the session before mounting a protected router. Authentication state lives above a keyed Riverpod scope. Its router, commands, snapshot and RemoteRepository are disposed together on logout. Registration creates a new Personal profile with no financial records. The remote adapter converts account IDs to unique account names at the existing Flutter domain boundary, posts stable IDs to the server and checks reconstructed balances against PostgreSQL. A mismatch fails the read. Errors never load synthetic data.

The FastAPI modular monolith uses SQLAlchemy 2 Core and request-scoped sessions. Authentication verifies access tokens and revocation before selecting by owner. The service serializes writes with a user row lock and shares that lock for coherent snapshot reads. Compound owner foreign keys prevent cross-user links. Alembic migration 76b3af5f6105 defines the schema. The [backend guide](backend/README.md) covers endpoints, document storage and security boundaries.

## Demo Flutter application

`lib/main.dart` installs ProviderScope. FinSightApp watches the router and applies the Material 3 light theme. GoRouter opens onboarding at `/`, selection at `/profiles` and a stateful indexed shell at `/dashboard/{profile}/{tab}`. A bare profile opens Home. Unknown profiles redirect to selection. FinLayout switches from bottom navigation to compact and extended rails at 600 and 1024 logical pixels.

ProfileType is a pure Dart enum. FinsightProfile adds UI metadata. The selection notifier records an onboarding choice. The route identifies the screen, including on direct entry. Neither proves identity. All five Personal modules mount FinancialView. Do not reuse their demo provider for Business, Freelancer or Merchant.

## Personal dashboard presentation

Home, Pay, Track, Plan and Coach remain the five navigation branches. Home links to Plan through the optional `section` query parameter. Supported values are `budgets`, `goals`, `insurance` and `bills`. The bare Plan route and unknown values open the purchase simulator. Switching sections changes the URL without creating a second ledger.

Shared widgets in `dashboard_design.dart` render the brand header, wave banner and adaptive action tiles. Personal features supply the content and callbacks. The bell opens a snapshot of ledger highlights. Pay shortcuts only preselect a demo recipient and retain the existing review step. Track and Coach share a monthly category chart independent of transaction search filters. The signed legend remains available when refunds make a ring misleading.

## Read path

1. `lib/finance/state/finance.dart` binds a profile-scoped FinanceRepository. The demo implementation, `data/demo_repository.dart`, seeds a synthetic monthly ledger once per provider lifetime. Connected mode overrides this binding with data/remote_repository.dart.
2. The five asynchronous repository contracts in `domain/repositories.dart` expose accounts, transactions, budget, bill occurrences and a consistent snapshot. Their aggregate ensures the reads use the same profile. TransactionRepository also accepts explicit create, edit and reverse commands.
3. `domain/ledger.dart` validates references and builds immutable balance and posted-history collections. The current implementation reads the entire small ledger, sorts newest first with ID as tie-breaker and calculates monthly cash flow.
4. Riverpod caches the same snapshot for all five tabs. FinancialView presents loading, data or a retry action. The simulator keeps only text input locally. Refresh invalidates the snapshot. Recreate the demo repository to change the seeded month.
5. Home shows five rows and See all opens Track with all statuses, including reversals. Plan passes the shared snapshot to PurchaseImpact without writing a transaction. The health card explains its unvalidated score.

## Milestone 01 command path

Home and Track open the same transaction dialog. The widget owns only input, validation feedback and a per-form request key. TransactionDraft enforces allowed income or expense categories, a required description, optional merchant, a positive INR amount and dates from 1900 through today. Bank and Cash share the Personal ledger. A backdated entry outside the seeded month affects the account but does not change current-month spending.

Riverpod's transactionCommandsProvider serialises submissions by rejecting overlapping requests. DemoRepository checks create keys and compares revisions for edits and reversals. It validates a candidate ledger synchronously before replacing the previous list. Failures preserve the last snapshot. Success invalidates snapshotProvider and refreshes every Personal tab. Reversals remain in history with the original amount and an incremented revision. No destructive delete or repeated reversal is available.

TransactionQuery is shared by repository lookups and local history display. It combines case-insensitive text, account, category, type and date predicates. The inclusive date picker maps to local midnight through the next calendar day exclusive. Date and ID determine stable ordering. Keep selection and sorting local until server pagination is introduced.

The demo repository lasts one ProviderScope lifetime. The FastAPI adapter and service apply request keys and expected revisions atomically in the authenticated profile, enforce ownership, and publish consistent summary and history reads. Local guards cannot provide cross-device concurrency control.

## Accounting contract

- MonetaryAmount represents INR only. Store signed integer paise within ±9,007,199,254,740,991 including intermediate results for exact web interchange. Parse up to ten whole digits and two fractional digits for transactions and purchases. Reject excess precision, signs and grouping separators. No implicit rounding or currency conversion. Use explicit INR codes on the wire, Python integers and PostgreSQL BIGINT with matching checks. Reject unsupported currencies.
- Transaction values are positive. Opening balances, net amounts and shortfalls may be signed. Only posted entries move money. Pending and failed rows remain available in repository history. Reversed status removes the original effect retrospectively. Resolve linked refunds before reversing their original.
- Income credits the account. Expense debits it. A single transfer debits its source and credits a distinct owned destination without affecting income or spending. A refund must link to a posted expense on the same account at or before the refund date. Cumulative refunds cannot exceed the original. Reduce spending on the refund date, even if that produces negative period spend.
- Store UTC instants. Construct the demo month from device-local calendar boundaries, inclusive start and exclusive end. Use all posted entries for balances, only period entries for cash flow. Future adapters must supply posted history as of the read time and keep scheduled entries unposted.
- Remaining budget equals limit minus net spending. Reserve unpaid occurrences due before period end, including overdue ones. A recurring expense must match one occurrence and amount exactly. Only one posted settlement is allowed. Safe to spend uses the lower of balance after active savings reserves and budget remainder, then subtracts unpaid commitments. With no active budget only cash and reserves constrain it. Negative results expose shortfalls. A purchase subtracts its cost independently from balance, budget and allowance.
- Progress fractions serve the UI only. Display whole percentages truncated toward zero. A zero limit has no percentage. The warning threshold begins at 80%. Future fractional allocations need explicit rounding and reconciliation tests.

## Personal planning, payments and guidance

The same snapshot exposes accounts, period, bill schedule, reserves, goal and policy data, payment history and allocations. Riverpod commands validate the full proposed snapshot before publishing replacement collections. Demo reads are local. Connected writes validate on the server and invalidate the shared view on success.

- **Budget** supports one active limit for the seeded local month. Categories use the original expense category for linked refunds. Allocations must fit within the total. Archives retain the prior limit and allocations. At 80% progress the UI warns and beyond the limit it marks overspending.
- **Bills** can occur once, weekly, monthly, quarterly or yearly. Preserve the original day across short months. Reserve unpaid cycles through month end and project further cycles in that period without double counting materialised successors. Paying advances the schedule. Reversing reopens the occurrence without duplicating its successor.
- **Payments** enter history as pending. Only confirmation with adequate source balance produces a linked posted expense. Cancellation and insufficient funds are terminal without ledger effects. Demo payments reuse transaction IDs. Connected payments store an explicit entry ID. Bill payments use the occurrence ID and exact amount. Reversal updates the corresponding payment record. Changes to posted payment details require reversal and a new record.
- **Goals** track earmarked money, not a second bank balance. Contributions cannot exceed the remaining target or unreserved cash. Archiving releases the reserve. The simulator changes no state. Negative projected headroom is discouraged. Zero headroom or a missing budget prompts caution.
- **Insurance** keeps metadata and optional PNG or JPEG images in demo memory or in owner-scoped PostgreSQL records in connected mode. The picker checks size, image header and dimensions. The policy number is masked on display. Premiums do not automatically debit an account. Session memory is not encrypted document storage.
- **Insights** derives net spend by category, month-to-date versus the previous full month, a hypothetical 5% category reduction and an outlier flag above three times the lower median with at least four expense rows. Health awards 25 each for positive income covering expenses, saving at least 10% of positive income, meeting an active budget and nonnegative safe-to-spend. The score has no external validation. Forecasts average three consecutive prior months with spending data, truncating fractional paise. Missing data suppresses estimates.
- **Coach** uses the GuidanceService boundary and a deterministic English question matcher. Suggested questions and typed messages use the same snapshot. History is local to the mounted conversation. Asking again evaluates fresh data.

## Next engineering work

Add on-demand document retrieval, paginated history in Flutter and rollover invalidation. Test backups, credential rotation and native secure storage. Extend idempotency to all mutations, including savings contributions. Use the existing domain tests to compare analytical outputs before adding any model or new profile.

## Personal intelligence engine

The FastAPI package `app/intelligence` splits the protected API and schemas (api.py), owner-scoped context (context.py), calendar aggregations (analytics.py), forecasting and scoring (forecast.py), signals (detection.py), and Coach and simulations (coach.py). The same context supplies the current monthly report, Coach and simulator. Only explicit save and dismiss commands write insight state. The financial ledger stays read-only for this entire layer.

### Reporting conventions

- Asia/Kolkata calendar boundaries, Monday weeks and calendar quarters. Compare the elapsed current period with the full previous calendar period. A custom range compares with the immediately preceding interval of equal length. The UI labels the periods. Monthly history includes up to six earlier months plus this month. In other views, monthly rows are clipped to the selection.
- Posted income minus net expenses gives cash flow. Original and reversed rows follow the posted-status rule. Transfers and pending or failed payments are excluded. Refunds reduce spending on the refund date under the original category and merchant. Merchants match exact recorded names. Counts and average purchase sizes use gross purchases. Net totals include refunds. Negative distributions suppress the ring. Daily bars show active spending dates.
- Money uses integer paise. Rates are integer basis points, truncated toward zero. Nonpositive comparison bases and zero income produce unavailable rates. Daily averages divide by elapsed calendar days, weekly pace scales by seven, and monthly averages divide by calendar months touched. Monetary averages use integer floor division. Housing, Utilities and Health are labelled essential. Shopping and Entertainment are discretionary. Other categories remain unclassified.

### Signals and projections

Pattern checks include three purchases at an identical merchant, three matching charges 25–35 days apart, five purchases of at most ₹200, a discretionary purchase exceeding a third of gross purchases with at least five records, and weekend active-day spending above 1.5 times the weekday average with at least three weekend and five weekday observations. Merchant frequency alerts require at least four current purchases and at least twice each of three observed previous months. Repeated allocation pressure compares actual history against today's limit.

Unusual amounts compare current purchases to at least six earlier purchases in that category or merchant across three months. The cutoff is the lower median plus the larger of four lower median absolute deviations and the median itself. The same test compares a peak net day with prior gross spending days. Category spikes exceed twice the maximum of three positive earlier totals. These are review prompts. They do not establish fraud, intent or lifestyle.

The forecast requires expenses in all three preceding months. For each month it sums ordinary activity after today's day number, excluding previously scheduled charges. Negative future spending samples are floored at zero. Remaining known bills, including projected recurrences and overdue amounts, are added once. Income tails require income in all three months. At month end future ordinary activity is zero. Point estimates average tails. Ranges combine historical minima and maxima conservatively. They are illustrative scenarios without calibrated statistical coverage. Per-category estimates use independent nonnegative tails and rounding, so their sum can differ from the overall estimate. The model assumes continued recording and cannot infer unrecorded bills or income.

Critical means already over limit or a cash-coverage shortfall. Warning denotes a forecast overrun. Attention flags at least 80% use or usage more than 20 percentage points ahead of elapsed days. Unused allocations after midmonth are informational. Savings suggestions take at most half the minimum of current surplus, safe-to-spend cash and lower projected balance after goals, capped further by the upper spending scenario against any budget. They never exceed the earliest eligible goal's outstanding target. No positive headroom or insufficient forecast history suppresses suggestions.

### Illustrative health score

Average available components with equal weights, clamp components to 0–100 and round down. Omit missing factors. Return an unavailable score if none qualify. This is an illustrative product heuristic without external validation.

| Component | Calculation |
|---|---|
| Budget | Start at 100 and subtract one point per whole percent of the monthly limit exceeded overall or summed across allocations, whichever excess is larger. |
| Savings | Monthly cash surplus divided by income, scaled to full points at 20%. |
| Cash flow | Percentage of three earlier months with nonnegative cash flow, requiring income in each. |
| Commitments | Unreserved balance as a percentage of unpaid obligations through month end. |
| Reserve | Free balance after goals and bills as a percentage of three-month average net spending, requiring three positive expense months. |

Income, new purchases, reversals, contributions, bill settlement and a change of history window can all change the score. The selected denominator also changes when evidence becomes available. Monthly cash-flow and savings history are available. The system does not reconstruct historical score snapshots from today's balances.

### Client and AI boundary

The signed-in Riverpod scope shares a report per filter and watches the snapshot dependency. Ledger command invalidation causes a fresh read. Explicit insight actions refresh the monthly provider. A report request excludes the full history and policy documents. Large connected ledgers use a server-reconciled summary and query older transactions on demand. Home and Track open reports within their existing navigation branches. Chart components use Flutter SDK bars, text and the existing ring painter. No chart dependency was added.

Coach matches supported English intents and uses deterministic amounts. Session questions stay in the mounted UI. The one-time and recurring cost scenarios apply one charge now. Other scenarios model a savings reserve or a signed income adjustment. The simulation shows current and projected balances, headroom, budget, goals and limits. It cannot execute a payment. The forecast does not model multiple future months.

### Forecast evaluation

GET /api/v1/analytics/backtest reads up to 36 closed ledger months for the signed-in owner. A test month and its three predecessors each need ordinary expenses. At the close of day 15, add either the last month’s remaining spend or the three-month mean to current net expenses. The rolling range uses historical extremes. Scheduled charges and their refunds are excluded because historical schedules are unavailable. This is a reconstruction from today's posted ledger. Later edits, reversals, missing months and backdated entries can affect results.

After six eligible earlier examples, scikit-learn selects three nearest months by Manhattan distance over scaled spending to date, three earlier spending tails and prefix transaction count. The predicted tail averages their nonnegative remaining costs in integer paise. Each test target enters training only after prediction. No model is pooled across users or saved.

Scores use the shared test months when ML is available. MAE and RMSE measure error magnitude. Bias averages prediction minus actual. WAPE uses total absolute error divided by total absolute actual spend, undefined at zero. Coverage counts actuals within the rolling range. Percentages use basis points. A minimum of six paired months gates the descriptive ranking. No model promotion occurs.

### Local Coach

The optional local adapter sends the digit-masked question, prior topic and qualitative signals to the loopback Ollama chat API only with per-request consent. Masking cannot remove names or amounts written in words. A validated plan selects topic, explanation perspective and follow-up. Deterministic rules handle explicit intents and compute all financial statements. The API discards unrecognised model fields by rejecting the entire plan. Timeouts and malformed replies fall back to calculated answers. The adapter has no database tools. Read locks are released before inference. Conversation history remains in the mounted Coach screen.

### Daily evidence and drill-downs

An explicit authenticated write takes the existing owner lock and computes a monthly report at one server instant. Revision 1205 keys observations by owner and ISO date in Asia/Kolkata. Retrying returns the first observation. Reading never captures a snapshot. Only score, spending, unpaid commitments and the monthly forecast range and estimate are stored. Account identifiers, merchants, prompts and documents are excluded from the payload. The table has no automatic expiry. Owners can remove saved observations explicitly. Backup retention and account erasure need review before real use.

After month close a grouped query sums posted expenses less refunds, including paid bills. Transfers and reversals are excluded. A closed month with no spending has zero actual spend. Late edits change actuals and forecast error while the original observation stays fixed. Positive error means the forecast exceeded actual spending. Unavailable predictions have no error or range verdict.

The historical backtest remains separate. Each scored month uses its prior three monthly income totals. A zero maximum means no recorded income. A maximum over 125% of the minimum means variable income. Other histories count as steady. Each group reports sample size, inclusive coverage, counts below and above, and average width. Missing expense months prevent folds across gaps. These observed frequencies do not establish a confidence level.

Report details use inclusive calendar dates and a server-side half-open interval. Refunds inherit the original owner-scoped expense category. Data is ordered by descending transaction date and then ID. Offset pages can shift under concurrent edits. Refresh after changes. API replies use no-store and route-only access logging. Neither history nor drill-down data is sent to Ollama.


### Saved accuracy and trend comparison

The first page of history includes up to 12 closed calendar months of evidence, independent of pagination. In each month the earliest retained snapshot with an estimate is compared with current net posted spending. Score-only days and months without a forecast are excluded. Dates can differ across months, so forecast horizons vary. Bias uses forecast minus actual. Coverage includes both endpoints. The server computes errors in integer paise and ratios in basis points.

The separate day-15 comparison uses the same scored folds as the existing backtest. For three strictly increasing or decreasing prior spending tails it extrapolates one step using half the difference between newest and oldest, retaining the historical spread subject to a zero floor on remaining spend. Other patterns use the original range. Mean miss averages distance outside the interval across all folds, counting hits as zero.

Deletion requires an explicit confirmed authenticated command scoped to the current owner. Bulk cleanup is restricted to dates strictly before the 12-month window or an earlier cutoff. No read or retrying provider initiates removal. Deleting a selected observation promotes the next eligible observation for that month. Removing today's snapshot permits a fresh capture. The command removes active database rows only. Backups may retain copies.

## Connected work profiles

The connected shell uses profile-specific routes and a session-scoped Riverpod repository. Work reads are keyed by profile. Sign-out disposes the authenticated subtree. GET requests do not create records. Profile settings are created on the first target or viewer command. The three work profiles share work_entries and use the same owner lock, integer paise and Asia/Kolkata calendar as Personal. They cannot post to Personal accounts or alter its analytics. Commands use a per-form ID. Replaying the same payload returns the stored ID and conflicting reuse fails.

| Profile | Contract | Boundary |
|---|---|---|
| Business | Receipts less payments give monthly net. Only the owner posts or changes the target. | The optional viewer receives only account name and current monthly net. Removing the grant excludes it from subsequent reads. |
| Freelancer | Receipts count toward the target. Expenses reduce net. | Five prior calendar months include zero for missing receipts. Recorded variation is descriptive. |
| Merchant | A refund debits its posting date and references an owned sale. | A refund cannot predate the sale or exceed its unrefunded amount. A negative daily net is possible. |

No work data is sent to the Personal Coach or Ollama. Work Coach reads the same profile figures as Home and Plan. These are lightweight record-keeping views for synthetic use.

### Proposed retention lifecycle

These are design targets for release review, not active deletion jobs. Keep active ledger records and snapshots while the account exists unless an available deletion control is used. For verified erasure requests, revoke sessions and sharing immediately, purge the account and dependent records including documents within 30 days, expire backup copies within 30 further days and replay outstanding erasures before reopening a restored system. Limit operational logs to 14 days and exclude payloads and credentials. Test purge and restore with synthetic accounts before any real-data rollout. The current development database retains records until explicitly removed.


## Release qualification boundaries

Work queries page activity by posted date, creation timestamp and ID. Summaries aggregate in PostgreSQL. Refundable balances include refunds outside the visible page. Legacy Personal snapshot pages retain creation order and compare row count and maximum modification timestamp between reads. This detects ordinary ledger changes but is not a repeatable-read database transaction across requests. Flutter checks the supplied account balances against the calculated snapshot before display. Document bytes are fetched only when opened.

An authenticated account deletion uses the existing owner lock and a password check. It clears grants naming the deleted viewer, deletes owned rows in reverse dependency order and removes the user in one commit. The active client clears credentials on success. Previously displayed values in other clients disappear on their next authenticated read. The recovery drill demonstrates archive expiry and erasure replay with disposable data. Milestone 09 adds the external journal and a daily Linux timer template. Operators must configure and monitor both.

## Deployment and recovery

```mermaid
flowchart LR
    Browser -->|HTTPS| Caddy --> FastAPI
    FastAPI -->|static build| Flutter
    FastAPI --> PostgreSQL
    FastAPI -->|optional interpretation| Ollama
    FastAPI -->|confirmed owner ID| Journal
    PostgreSQL -->|daily dump| Archives
    Archives --> Restore
    Journal --> Restore
    Restore -->|replay and clear sessions| IsolatedDB
```

Hosted mode requires a private journal. Local mode uses it only when ERASURE_DIR is set. An empty marker named with the owner identifier is synced before commit. If the commit fails, the confirmed request survives and the live deletion needs reconciliation. Retain markers through the lifetime of all recoverable copies. A restore requires a matching journal and creates a fresh database. See the [operator guide](deploy/README.md).

## Connected history memory

The dashboard requests compact mode. Up to 200 entries without paid schedules follow the existing local calculation. Above 200 or when paid schedules are omitted, the server holds the owner read lock, checks refund originals and cumulative limits, verifies posted bill amounts and groups posted movements in PostgreSQL by account, destination and type. A separate query groups four months of activity by calendar month, type and category. PostgreSQL sums integer paise as exact numeric values and the service converts the totals to integers. It rebuilds each balance from opening paise, credits both income and refunds, debits expenses and applies each transfer to both accounts. A mismatch fails the request. The latest ten posted entries are a preview only.

The server supplies four calendar months in Asia/Kolkata, the current month's income, category totals net of refunds, the lower-median outlier result and, for legacy clients, paid bill IDs. Flutter uses the summary for planning and cash flow without applying preview amounts again. The original full-history repository method and legacy API remain available for callers needing all records. They can still consume memory proportional to ledger length.

Track and account dialogs request 20 matches at a time. Search text stays in the POST body and is treated literally. Dates use a half-open UTC interval from the local picker. A date and ID tie-breaker defines both sort directions. Replacing a filter resets the page and discards superseded results. If the ledger revision changes, refresh before continuing. Payment details fetch one owner-scoped record by ID. The transaction preview is bounded, while metadata such as unique categories, payments, bills and goals can still grow. Reconciliation scans the posted ledger. The history endpoint counts filtered rows under the owner lock. For records near the end, it reverses both date and ID ordering, skips only the trailing matches and reverses the resulting page for display. This preserves tied dates and partial pages. Exact counting still examines all matches, and middle pages can skip half the result set. Older API responses without totals retain previous and next navigation.

## Payment and schedule history

The connected client requests compact and paged mode together. The server verifies settlements against all non-archived schedules before returning active schedules only. Each active occurrence carries a successor flag. If an earlier payment is reversed after the next cycle was paid, this flag prevents the client from projecting the already materialised cycle again. Active commitments stay available to Pay and Plan. The lean snapshot includes the newest linked pending review ID on each bill. The full owner-scoped payment is fetched when the user requests review. The client verifies the bill link, pending status and amount before opening confirmation. All pending payments remain accessible through paged payment history. The summary omits historical settlement IDs.

Payment pages are scoped to the authenticated owner and checked against a count and maximum update timestamp. The owner lock covers each read. Changed versions require a refresh. Pending records sort before terminal records, with creation time and ID breaking ties. The Plan query joins the owner's schedule to show due date and frequency. Payment confirmation uses the selected ID to read its final status after refreshing the ledger. No history fetch initiates a write. A new snapshot resets the page. The offline repository and older servers without a payment version use the original list.

## Active commitments

The connected app requests compact, paged and lean snapshot options together. It still receives every active bill so reserves, materialised successors and the nearest due date do not depend on pagination. Home, Pay and Plan render ten bills at a time. A changed snapshot resets the page. Older servers and demo data can supply pending payment objects inline. Full payment history remains a separate 20-row query. Neither paging nor loading a review settles a payment.

The lean response omits owner identifiers, database timestamps, category and state on bill rows. It preserves ID, amount, display name, due instant, recurrence, anchor, successor state and pending review ID. Reconciliation still checks settlement amounts and refund references. Database work still grows with ledger size, and the client retains all active schedules.

## Connected schedule reconciliation

With both paged and schedules enabled, the snapshot returns an owner-scoped count, reserve in paise and version alongside ten active bills ordered by due instant and ID. The server and analytics use the same calendar projection. An existing paid successor stops projection of the reopened predecessor. The full snapshot and offline fixtures retain client-side calculation.

GET /api/v1/history/schedules takes version and offset. The version covers the local accounting month and bill and payment counts and latest update times. A mismatch returns 409 and Flutter refreshes the snapshot. Page reads never settle bills. Under the owner's write lock a second pending review or competing bill edit is rejected. Repeating confirmation returns the recorded outcome.

## Planning records and statement integrity

The authenticated provider scope owns repositories. The planning provider reads one profile at a time and disposes unused results. The UI calls a command only after a user action. The backend derives ownership from the session and holds a user row lock across a write. All four profiles keep their established navigation.

```mermaid
flowchart LR
  Screen[Flutter screen] --> State[Riverpod scope]
  State --> Repo[Repository]
  Repo --> API[FastAPI session and owner checks]
  API --> Personal[Personal ledger]
  API --> Plan[Planning register]
  Plan -->|Work cash event in same transaction| Work[Work ledger]
  Personal --> Facts[Aggregates and forecast evaluation]
  Facts --> Coach[Calculated Coach answer]
  Facts -->|Optional summary labels| Model[Local Ollama]
  Model -->|Validated topic and perspective| Coach
```

Revision 1217 stores an ordered series of actions keyed by owner and command ID with a unique per-profile sequence. Reusing an ID with a different action, profile or payload fails. Reads fold up to 5,000 actions per profile, return the latest 30 activity entries and retain up to 24 valuations in the view. This bounded register needs pagination or a materialised projection before increasing that limit. Owner erasure includes the plans table.

- Personal cash comes from the ledger. Net worth adds the most recently entered other assets and subtracts entered debts. A changed cash total invalidates a pending valuation. Goal reserves already belong to cash. Simulated gold, claim decisions, scenario comparisons and loan projections leave cash unchanged.
- Gold uses integer milligrams, paise per gram and half-up rounding. A sale removes proportional carrying cost and records the realised difference. The most recent trade or entered price supplies the valuation. No price feed or broker is connected.
- A work invoice, payable or project starts as a planning record. A settlement or expense writes its work entry in the same commit. Product sales reduce units and record one Merchant sale. Cost uses the product's initial unit cost. Gross margin precedes returns. Cash refunds do not automatically return units to stock.
- Personal CSV references are scoped to an account. A two-way split produces two separately correctable expenses. Both use the atomic batch endpoint. Any conflicting ID, invalid entry or failed ownership check aborts the batch. A lost acknowledgement for a single manual entry triggers a read by the original ID and comparison with the submitted facts.
- Reconciliation starts with the opening balance. Posted transactions through the end of the selected Asia/Kolkata day count with direction, including both sides of transfers on their respective accounts. Report ranges instead omit transfers and treat refunds on the refund date as expense offsets. The CSV writer escapes quotes and guards formula-leading values. Browser printing builds text nodes.

### Evidence and forecast evaluation

Simple income, spending and category questions return inclusive India dates and an optional category. The client opens those records in the report viewer. Records are live and can change after a correction. Local interpretation remains optional. The display cover removes the screen from focus and accessibility until reveal. It provides visual privacy only. Anyone can reveal it.

The day-15 backtest adds damped trend and a fixed-seed random forest classifier when six prior training examples exist. It splits training tails around their median and uses the median of the predicted band in integer paise. Each fold takes its features and labels from information available by the cutoff. Compare errors on common folds. Live estimates still use the established rolling method.

## Simulated payment routing

Revision 1218 adds owner-scoped wallet rows. An address points to one active personal account or the owner's merchant ledger. Only the receiving user creates these addresses. An exact, opaque FINsight ID resolves to a display name and profile type. No account number, balance, email directory, phone directory or transaction history is shared. Saved contacts belong to the payer. Removing a contact preserves payment records.

A FIN1 request contains the currency, address and an opaque single-use reference. The server owns the note, optional amount and expiration. The web camera uses the same-origin ZXing bundle. Camera frames stay on the device. The app accepts only FINsight requests and IDs, and never opens a scanned URL. A lookup cannot post a transaction.

```mermaid
sequenceDiagram
  participant Receiver
  participant API
  participant Payer
  Receiver->>API: Choose destination and optional INR amount
  API-->>Receiver: Single-use QR and reusable ID
  Payer->>API: Resolve code
  API-->>Payer: Verified recipient and terms
  Payer->>API: Review source and amount with stable command ID
  API-->>Payer: Pending payment
  Payer->>API: Explicit confirm or cancel
  API->>API: Lock owners, check funds and revalidate terms
  API->>API: Commit both entries, request use and events together
  API-->>Payer: Receipt and status
```

The authenticated owner is locked for writes. A receiver lock uses NOWAIT so reciprocal payments can retry without holding each other indefinitely. A failed transaction rolls back both sides. Distinct reviews of an already consumed request cannot settle. An expired or changed request must be cancelled. A terminal payment can be checked again safely. Audit events are appended on review and state transitions, subject to the account erasure lifecycle. Older entries have a reconstructed start and final status where available.

A cross-user payment records an expense and either Personal income or a Merchant sale. Unilateral reversal of either side is blocked. A merchant refund in the work ledger is a separate record and does not send money back. Own-account moves remain single neutral transfers. Eligible standalone simulation reversals use Track. Demo bill review creates a one-time scheduled obligation that remains due after cancellation or failure. A successful settlement releases the obligation. Demo recharge prices and plan metadata are server controlled.

The wallet service is the simulation boundary. No external payment provider, banking network, carrier, contact sync or UPI service is connected. Browser camera use requires localhost or HTTPS and permission. Device capabilities determine camera switching and torch support.

## Business books

The connected Business workspace reads an owner-only projection at `GET /api/v1/business/books`. The shared Business viewer still receives monthly cash totals only. The session-scoped work repository supplies the authenticated API client. The projection reads the owner's Business planner events and cash entries. The existing tables, account deletion path and owner locks are reused. No schema change is required.

Contact creation, edits, draft revisions, issuing, contact linking, credits and cancellation append planner events through `POST /api/v1/business/events`. The document number uses the original sequence and stays stable across revisions. Sequence gaps are expected because contacts and settlements share the sequence. Existing invoices and payables can be linked to a contact. Contact changes update the current display and print view. Drafts have no financial effect until issue. Credits reduce the outstanding balance without moving cash. Cancellation reverses an unpaid, uncredited accrual and preserves history.

| Event | Debit | Credit |
| --- | --- | --- |
| Invoice issued | Receivables | Revenue |
| Credit note | Revenue | Receivables |
| Vendor bill | Direct costs or overheads | Payables |
| Customer payment | Cash or bank | Receivables |
| Vendor payment | Payables | Cash or bank |
| Standalone receipt | Bank | Revenue |
| Standalone payment | Overheads | Bank |

Each allocation matches a work entry by its planner-derived ID, amount and direction. Matched rows are excluded from standalone activity. The projection compares open document balances with control accounts and checks assets against liabilities plus earnings. A negative cash or bank balance is flagged. The simulation assumes zero opening balances, treats legacy settlements as bank activity and recognises no outside assets, capital or tax adjustments.

Business QR requests bind the private address to one invoice. Verification checks ownership and remaining amount. Confirmation repeats the checks under the recipient lock, then writes the allocation, receipt, consumed request and payer entry in one database transaction. A raw address cannot pay an invoice. No provider moves real funds.

Reports use integer INR paise and India calendar dates. The trend includes the current month. The next-month estimate averages the prior three complete months including zero months. Runway assumes prompt settlement at projected monthly loss. Break-even uses the all-time gross margin and overheads, rounding up to the next paise. Concentration compares the largest linked customer's net invoices with all revenue. The workspace reads the full Business book in memory, subject to the existing 5,000 planner event limit. Large-book performance still needs qualification.

## Freelancer and Merchant workspaces

Connected mode exposes owner-only GET and POST routes at `/api/v1/studio/{profile}` for Freelancer and Merchant. The session-scoped Flutter repository uses the existing work API client. Each write runs under the authenticated owner's database lock. Project and product creation retain the existing planner contracts. The new commands append profile-specific events in the same sequence. Identical submissions with the same ID replay, while conflicting IDs fail. The existing planner limit of 5,000 events per owner and profile applies across both interfaces. Neither a new database table nor a migration is required.

### Project billing

A project belongs to at most one client. Its available budget equals the agreed amount less all receipts and unpaid invoice balances. A direct receipt cannot consume an invoiced balance. A fixed invoice reserves its agreed amount, a milestone must be completed and can only be invoiced once, and an hourly invoice consumes all currently unbilled billable entries. The server checks the reviewed total again at issue. Hourly prices round to the nearest paise with ties rounded up.

There is one running timer per Freelancer profile. The server measures elapsed time, rounds up to whole minutes and assigns the entry to its start date in India. Weekly sheets start on Monday and monthly sheets use calendar months. Effective rates use project receipts over all recorded time. Income estimates average three closed months including zero months. Client mix covers linked receipts. The pricing, tax reserve and emergency reserve calculator uses user-entered assumptions and does not post transactions or determine a statutory tax liability.

### Retail accounting

Products represent individual variants. The catalog stores a SKU, optional barcode and supplier reference, list price, minimum quantity and optional product-level expiry. The server converts one uploaded PNG or JPEG into a JPEG thumbnail up to 128 pixels on its longest side. History and the legacy register omit image data. Shelf and storage transfers conserve total units. Receiving a purchase order increases shelf stock once at the product's recorded unit cost. Age is a FIFO estimate based on recorded inflows, treating restocked returns as new inflows. Reorder suggestions use net units sold over the past 30 days, minimum stock, shelf stock, storage and open purchase orders.

At issue the server combines repeated sale lines and checks shelf quantities, expiry, reviewed prices and totals. Stock leaves the shelf immediately. The bill total equals the subtotal less the discount plus tax on the discounted amount. Tax uses basis points and rounds half up to integer paise. Item profitability allocates discounts by cumulative proportional shares so shares sum exactly. Product revenue is net of discounts and returns and excludes tax. Costs include damage and non-restocked returns. Standalone cash activity is separate from item profitability. Closing snapshots compare counted net receipts across methods with that day's posted sales less refunds. A snapshot does not freeze further posting.

### Settlement and returns

Cash, card, bank and simulated invoice QR receipts add exactly one linked work entry per allocation in the same transaction. The receiving owner and balance are checked again before QR settlement. Request-specific addresses cannot be used as reusable beneficiaries. General Merchant QR receipts remain available. Linked sales use the return workflow to prevent duplicate generic refunds. A full return on a settled bill records a refund for every linked receipt and either restores units or records the cost of written-off goods. These are local merchant records. They never debit or credit another person's account for a return. Customer reimbursement is separate.

## Personal review and commitments

Receipt extraction is read-only. The service sanitises images and passes bytes over standard input to local OCR. Text and image extraction use the same parser. Only a reviewed transaction enters the ledger. Duplicate checks use the Indian reporting day, amount and normalised merchant with a description fallback. Suggestions are advisory.

Debt schedules consist of finite one-time bills linked to principal shares. The ordinary bill ledger handles payment and reversal. Strategy comparisons do not mutate that schedule. Confirmed renewals use recurring bills. Reviewed patterns bind to transaction IDs and revisions, including contiguous weekly history through the forecast window. Changed evidence requires review again. Matching prior charges leave the recurring portion of the forecast to the schedule without altering historical spending. Emergency reserves use goals. Only money actually saved is earmarked.

## Money centre

Authenticated owner and profile together scope search, agenda, read state and financial projections. The Flutter repository is scoped by the signed-in workspace. Each profile gets its own calculated Coach evidence. These answers need no model calls. Existing optional local AI remains in Personal Coach. A separate intentional request compares the owner's four cash reports without summing transfers across profiles. Next-month baselines average the last three complete months when each contains activity. They are separate from Personal’s commitment-aware forecast.

Notifications are in-app and generated from current records. Changed obligations may surface again. Search uses a field whitelist, bounded pages and a separate audit ordering. Audit shows recorded events and latest revisions of mutable records. It does not reconstruct every previous edit.

Revision 1219 adds an owner-scoped vault table. Labels and re-encoded image bytes are encrypted separately with AES-GCM, fresh nonces and owner, profile, document ID and field as associated data. HKDF derives a vault key from the server policy secret. Keep the secret separate from backups and plan a re-encryption migration before rotating it. The server decrypts labels to search at most 25 documents per profile. Listing never fetches image bytes. Owner erasure includes vault rows. Existing insurance attachments use their original separate storage.

## Work accounts

The authenticated treasury router accepts Business, Freelancer and Merchant only. The owner lock serialises changes. Each profile has a separate append-only allocation history in the existing plans table, under a funds-prefixed namespace. The 10,000-event ceiling and 50-account ceiling bound this history. The projection reads the complete work register plus Merchant operating costs. New standalone activity writes a normal work entry or a Merchant operating cost and the allocation together. Existing settlements and refunds enter Main. Reclassification changes the management view without editing source documents. Opening balances and internal transfers affect account tracking only. They do not create income, expenses or statutory journal entries. A Business account allocation is independent of the Cash and Bank control accounts in Business books.

Statement references are unique per account in the projection. Matching requires the same account, Indian date, direction and paise amount. The reviewer selects an existing entry or acknowledges a possible duplicate before creating another. A matched entry is locked to its reference. Reconciliation saves the expected and counted amounts without automatically adjusting funds. Category limits cover all profile accounts for the current India month. Merchant outflows include refunds and operating costs. Cost of goods sold is excluded from cash budgets. Receipt extraction uses the shared sanitiser and OCR parser, then keyword suggestions without Personal transaction history.

The management view is an in-memory projection of owner-scoped records. Large register pagination, live bank feeds, multi-currency, automatic reconciliation, undoing statement matches and automated period rollover are outside this release.

## Operating workflows

GET /operations/{profile} projects Business or Freelancer sections and permitted forms from owner-scoped registers. POST rechecks the submitted version (day and register counts), action, parent and field set before saving. The client generates a request ID per dialog. Exact retries reuse the saved result. Review events live in the ops-business and ops-freelancer plan streams on schema 1219. Each stream is capped at 5,000 records.

Business approval posts net pay, a claim or a request as an overhead payable. Department comparisons use the approval posting month. Adjustments are recorded for review without separate withholding or advance accounts. Invoice totals apply a fixed discount before tax in basis points, rounded to paise. The gross invoice enters revenue. Statutory accounting and payroll filing remain outside this simulation.

Accepted proposals create ordinary projects. Accepted scope increases update hours, deadline and budget through the studio projection. Hourly billing checks selected session IDs against available project time. Older clients omitting the list select all eligible time. A retainer creates a fixed invoice with consumed session IDs, checks the remaining project budget and prevents repeat billing of a project month across agreements. Reserve targets are informational.

## Retail order state and work diagnostics

A Merchant order keeps original units, remaining units and any cancelled quantity. The legacy received flag means the order has closed. A receive event without a quantity consumes the remainder for compatibility. New forms supply the reviewed outstanding quantity. Cancellation never increases stock. Reorder views use the open remainder. Shelf counts compare the previous shelf quantity before posting an absolute count with a signed variance. Shrinkage adds cost to the product. Positive adjustments enter the FIFO age estimate. Cash tender must cover the applied payment. Change stays on the receipt and has no separate cash posting.

POST /work-coach/{profile} reads the signed-in owner's Business, Freelancer or Merchant register and the existing six-period report. Health flags negative month-to-date cash flow and operational exceptions. Business checks overdue invoices and payables, Freelancer checks overdue invoices and shows unbilled time, and Merchant checks shelf minima and expired stock. Sparse records receive a limited-data status when no exception is detected.

The next-month net estimate subtracts mean outgoing paise from mean incoming paise, flooring each separately over the previous three closed active months. Backtests walk forward across up to five closed months. A trial requires activity in all four consecutive months. Both estimates are scored on the same one or two held-out months using mean absolute error. This is a small diagnostic sample. Scenarios use the recorded current net as their baseline and never write to the service.

Rules handle known topics first. A separately consented local classifier can return only a validated topic. Its 2048-token context excludes ledger records. The service supplies all amounts and explanations from deterministic calculations. A timeout or unsupported intent returns guidance. No new database tables or model credentials are needed.

## Isolated six-month simulations

The administrator signs in against the normal identity tables. In local or showcase mode, the server checks a user-ID allowlist. The existing exclusive owner lock serializes POST /demo/start and POST /demo/clear with ledger writes. A separate PostgreSQL schema per administrator holds a simulation marker and tables built from application metadata. A random generation ID doubles as the synthetic owner's ID. A second fictional owner is the wallet counterparty. No login credentials or sessions are issued to these identities.

The signed-in client receives workspace metadata on login or refresh. The generation must match X-Finsight-Demo on Store requests. Missing, stale or foreign generations fail closed. The server selects the schema with a transaction-local search path that excludes the live tables. This also isolates directory lookups and linked wallet receipts. The Flutter authenticated scope is keyed by owner ID and remounts when the generation changes. Account changes are unavailable during the simulation.

Creation commits once after generation, journal reconciliation and inventory validation. An exception rolls back the DDL and the sample records together. Repeated activation returns the existing generation. Clearing checks the marker and drops only explicitly qualified demo tables and the now-empty schema without CASCADE. Normal records are never imported into the simulation. Full-database backups may include the separate schema. Use disposable data only.

| Data | Demo tables |
| --- | --- |
| Fictional owners and profile targets | users, profiles |
| Personal balances, activity, transfers, refunds and bill settlements | accounts, transactions, bills, payments |
| Budget periods, allocations and goal reserves | budgets, budget_categories, goals |
| Policy, attachment and private files | policies, documents, vault |
| Contacts, requests, received transfers and payment timeline | wallet |
| Gold, net worth, claims, subscriptions, debt, work events, approvals and treasury | plans |
| Business receipts and expenses, project collections, sales and refunds | work_entries |
| Saved insight and dated forecast evidence | insight_history, forecast_history |
| Namespace ownership and generation | simulation |

The sessions table in the isolated schema stays empty. Dashboards, notifications, search, calendars, ageing, reports, health and Coach use the same projections as ordinary workspaces. OCR uploads, external contacts, device permissions and model conversations are not fabricated.

## Financial review and simulation controls

GET /api/v1/insights/{profile}/review reads the selected Store. Dates cover up to 366 India-calendar days inclusive. Queries use an exclusive next-day boundary. Whole months compare to the previous equal number of complete months. Partial periods use the previous equal number of days. Personal reuses the posted intelligence event projection, including refund attribution. Merchant adds operating costs separately from refunds. The response groups daily movement, outflow labels and timed sales. Day-only midnight postings are omitted from hourly analysis. Spotlight uses current and cumulative projections independently of the selected range.

The rolling check uses three earlier completed months and omits windows with inactive months. Income consistency is 100 less relative mean absolute deviation in percent, floored at zero. Business cash cycle combines a user estimate of inventory days with the mean settlement gap. Department scenarios deduct recorded approved costs from user-supplied revenue. These estimates create no journal entries. Register opening uses the existing append-only merchant plan stream. The cash float is excluded from closing net.

The demo start request accepts months, pace, trend and reset. Reset requires the current generation and replaces the namespace in a single transaction. Demo summary checks the active namespace before counting owner rows. No schema migration is required. The web ledger export uses an explicit table list under Store ownership. Review preferences, cover PIN, calculator inputs and chat memory are in process only.

## Phase 14 response and release controls

The API sets same-origin resource policy, a restrictive content policy for API bodies and no-store on responses. The web app retains its separate document policy. Body-size validation rejects missing or malformed lengths for POST and PUT before integer conversion. Sliding windows include six ledger exports and twelve local model listings per minute per client IP. Each work Coach profile accepts thirty questions per minute. Revision 1220 moves hosted limits to request_windows, a separate operations table outside demo and erasure metadata. Workers sharing PostgreSQL and the same JWT secret serialize each pseudonymous source and endpoint using row locks and the database clock. A database failure closes limited routes with HTTP 503. Old timestamps stop counting after 60 seconds. Expired rows are pruned in probabilistic batches during traffic and can remain during quiet periods. Include these in the staging retention review. Local counters reset at restart. Trust forwarded client addresses only from the configured proxy.

Hosted mode closes registration unless explicitly opened. Existing accounts retain access. The private beta build hides registration and explains how to sign in. The API remains authoritative. Response logs use request IDs, route templates, status codes and elapsed milliseconds through header creation. They exclude query strings and request bodies.

The release browser test uses the hosted configuration on loopback with direct TLS and a synthetic PostgreSQL database. It checks response headers and authentication, then compares daily and monthly cash across all profiles, exercises mobile navigation, pages through the archive and verifies refresh rotation and logout. This does not exercise a public proxy, managed database, or live financial provider. Direct TLS in showcase is for local qualification only.

## Shared mobile simulation and gold quotes

The phone launcher requires a local PostgreSQL Unix socket. Each run creates a random fsphones database, migrates it, and generates three independent fictional histories using the existing guarded simulation schemas. Seed records are copied into that disposable database's public tables within one transaction. The accounts receive individual passwords and saved Personal addresses. Hosted controls keep signup closed and the existing per-administrator simulation switch unavailable. The temporary login file and TLS private key must stay outside the web directory.

LIVE_DEMO enables a signed-in browser poll against /api/v1/pulse. The server requires FINSIGHT_PHONES=1. It returns the caller's received payment count, latest destination profile and the release marker. Detection of a new receipt or recovery after disconnection invalidates active ledger and reporting queries. Payment requests use their own owner-scoped status route. Polling performs no writes. Background tabs and locked devices may delay updates. Current build publication swaps a symlink after compilation. The reload action leaves server data intact.

The authenticated /api/v1/market/gold endpoint requests only XAU/INR from Gold API. It sends no ledger inputs. The service validates symbol, currency, time and bounds, converts troy ounces to grams using 31.1034768 grams per ounce, then rounds half up to integer paise. Negative, future-skewed and regressing observations are rejected. Refresh failure or an observation older than five minutes marks the last value stale. Live reference values stay separate from the saved portfolio until reviewed and explicitly recorded. No brokerage or payment provider is involved.
