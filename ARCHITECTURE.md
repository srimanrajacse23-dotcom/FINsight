# FINsight architecture

## Implemented Flutter application

`lib/main.dart` installs ProviderScope. FinSightApp watches the router and applies the Material 3 light theme. GoRouter opens onboarding at `/`, selection at `/profiles` and a stateful indexed shell at `/dashboard/{profile}/{tab}`. A bare profile opens Home. Unknown profiles redirect to selection. FinLayout switches from bottom navigation to compact and extended rails at 600 and 1024 logical pixels.

ProfileType is a pure Dart enum. FinsightProfile adds UI metadata. The selection notifier records an onboarding choice. The route identifies the screen, including on direct entry. Neither proves identity. All five Personal modules mount FinancialView. Do not reuse their demo provider for Business, Freelancer or Merchant.

## Personal dashboard presentation

Home, Pay, Track, Plan and Coach remain the five navigation branches. Home links to Plan through the optional `section` query parameter. Supported values are `budgets`, `goals`, `insurance` and `bills`. The bare Plan route and unknown values open the purchase simulator. Switching sections changes the URL without creating a second ledger.

Shared widgets in `dashboard_design.dart` render the brand header, wave banner and adaptive action tiles. Personal features supply the content and callbacks. The bell opens a snapshot of ledger highlights. Pay shortcuts only preselect a demo recipient and retain the existing review step. Track and Coach share a monthly category chart independent of transaction search filters. The signed legend remains available when refunds make a ring misleading.

## Read path

1. `lib/finance/state/finance.dart` binds a profile-scoped FinanceRepository. The only implementation, `data/demo_repository.dart`, seeds a synthetic monthly ledger once per provider lifetime. Replacing this binding is the integration point for an API adapter.
2. The five asynchronous repository contracts in `domain/repositories.dart` expose accounts, transactions, budget, bill occurrences and a consistent snapshot. Their aggregate ensures the reads use the same profile. TransactionRepository also accepts explicit create, edit and reverse commands.
3. `domain/ledger.dart` validates references and builds immutable balance and posted-history collections. The current implementation reads the entire small ledger, sorts newest first with ID as tie-breaker and calculates monthly cash flow.
4. Riverpod caches the same snapshot for all three tabs. FinancialView presents loading, data or a retry action. The simulator keeps only text input locally. Refresh invalidates the snapshot. Recreate the demo repository to change the seeded month.
5. Home shows five rows and See all opens Track with all statuses, including reversals. Plan passes the shared snapshot to PurchaseImpact without writing a transaction. The health card explains its unvalidated score.

## Milestone 01 command path

Home and Track open the same transaction dialog. The widget owns only input, validation feedback and a per-form request key. TransactionDraft enforces allowed income or expense categories, a required description, optional merchant, a positive INR amount and dates from 1900 through today. Bank and Cash share the Personal ledger. A backdated entry outside the seeded month affects the account but does not change current-month spending.

Riverpod's transactionCommandsProvider serialises submissions by rejecting overlapping requests. DemoRepository checks create keys and compares revisions for edits and reversals. It validates a candidate ledger synchronously before replacing the previous list. Failures preserve the last snapshot. Success invalidates snapshotProvider and refreshes every Personal tab. Reversals remain in history with the original amount and an incremented revision. No destructive delete or repeated reversal is available.

TransactionQuery is shared by repository lookups and local history display. It combines case-insensitive text, account, category, type and date predicates. The inclusive date picker maps to local midnight through the next calendar day exclusive. Date and ID determine stable ordering. Keep selection and sorting local until server pagination is introduced.

The demo repository lasts one ProviderScope lifetime. A future FastAPI adapter must apply request keys and expected revisions atomically in the authenticated profile, enforce ownership, and publish consistent summary and history reads. Local guards cannot provide cross-device concurrency control.

## Accounting contract

- MonetaryAmount represents INR only. Store signed integer paise within ±9,007,199,254,740,991 including intermediate results for exact web interchange. Parse up to ten whole digits and two fractional digits for transactions and purchases. Reject excess precision, signs and grouping separators. No implicit rounding or currency conversion. Use explicit INR codes on the wire, Python integers and PostgreSQL BIGINT with matching checks. Reject unsupported currencies.
- Transaction values are positive. Opening balances, net amounts and shortfalls may be signed. Only posted entries move money. Pending and failed rows remain available in repository history. Reversed status removes the original effect retrospectively. Resolve linked refunds before reversing their original.
- Income credits the account. Expense debits it. A single transfer debits its source and credits a distinct owned destination without affecting income or spending. A refund must link to a posted expense on the same account at or before the refund date. Cumulative refunds cannot exceed the original. Reduce spending on the refund date, even if that produces negative period spend.
- Store UTC instants. Construct the demo month from device-local calendar boundaries, inclusive start and exclusive end. Use all posted entries for balances, only period entries for cash flow. Future adapters must supply posted history as of the read time and keep scheduled entries unposted.
- Remaining budget equals limit minus net spending. Reserve unpaid occurrences due before period end, including overdue ones. A recurring expense must match one occurrence and amount exactly. Only one posted settlement is allowed. Safe to spend uses the lower of balance after active savings reserves and budget remainder, then subtracts unpaid commitments. With no active budget only cash and reserves constrain it. Negative results expose shortfalls. A purchase subtracts its cost independently from balance, budget and allowance.
- Progress fractions serve the UI only. Display whole percentages truncated toward zero. A zero limit has no percentage. The warning threshold begins at 80%. Future fractional allocations need explicit rounding and reconciliation tests.

## Personal planning, payments and guidance

The same snapshot exposes accounts, period, bill schedule, reserves, goal and policy data, payment history and allocations. Riverpod commands validate the full proposed snapshot before publishing replacement collections. Reads and commands operate on synthetic data for one session. No API calls or background jobs run.

- **Budget** supports one active limit for the seeded local month. Categories use the original expense category for linked refunds. Allocations must fit within the total. Archives retain the prior limit and allocations. At 80% progress the UI warns and beyond the limit it marks overspending.
- **Bills** can occur once, weekly, monthly, quarterly or yearly. Preserve the original day across short months. Reserve unpaid cycles through month end and project further cycles in that period without double counting materialised successors. Paying advances the schedule. Reversing reopens the occurrence without duplicating its successor.
- **Payments** enter history as pending. Only confirmation with adequate source balance produces a linked posted expense. Cancellation and insufficient funds are terminal without ledger effects. Payment ID equals transaction ID on success. Bill payments use the occurrence ID and exact amount. Reversal updates the corresponding payment record. Changes to posted payment details require reversal and a new record.
- **Goals** track earmarked money, not a second bank balance. Contributions cannot exceed the remaining target or unreserved cash. Archiving releases the reserve. The simulator changes no state. Negative projected headroom is discouraged. Zero headroom or a missing budget prompts caution.
- **Insurance** stores only in-memory metadata and optional user-selected PNG or JPEG bytes. The picker checks size, image header and dimensions. The policy number is masked on display. Premiums do not automatically debit an account. Session memory is not encrypted document storage.
- **Insights** derives net spend by category, month-to-date versus the previous full month, a hypothetical 5% category reduction and an outlier flag above three times the lower median with at least four expense rows. Health awards 25 each for positive income covering expenses, saving at least 10% of positive income, meeting an active budget and nonnegative safe-to-spend. The score has no external validation. Forecasts average three consecutive prior months with spending data, truncating fractional paise. Missing data suppresses estimates.
- **Coach** uses the GuidanceService boundary and a deterministic English question matcher. Suggested questions and typed messages use the same snapshot. History is local to the mounted conversation. Asking again evaluates fresh data.

## Proposed evolution

Keep commands separate from read providers. Validate ownership in the service, submit each command with a stable idempotency key and invalidate affected queries after success. Bind providers by authorised profile ID, dispose private caches on sign-out and re-evaluate periods at rollover. Add paginated history and a consistent server summary before scaling.

Use one Python FastAPI service with versioned REST contracts, SQLAlchemy and Alembic. PostgreSQL owns durable data. Model users owning profiles, profiles owning accounts, transactions referencing accounts, categories and merchants. Enforce profile isolation, unique occurrence settlements and atomic transfer updates. Index account and posting time together. Test migrations and restores against synthetic records. Use protected storage for insurance files and retain access-controlled metadata separately.

Introduce entities only with their workflows. Identity owns User records. Track owns Category and Merchant references. Transfer currently lives in a single Transaction. Extend Plan and Pay with durable records and audit trails. Analytics will need versioned scores, forecasts and model evaluations.

Compute facts deterministically and reconcile Dart and Python against common test vectors. Evaluate scikit-learn against rules and chronological baselines. Optional Ollama explanations may consume only authorised minimal aggregates, never credentials, unrestricted SQL or write capabilities. No backend, authentication, durable storage or AI service exists today.
