# FINsight architecture

## Implemented Flutter application

`lib/main.dart` installs ProviderScope. FinSightApp watches the router and applies the Material 3 light theme. GoRouter opens onboarding at `/`, selection at `/profiles` and a stateful indexed shell at `/dashboard/{profile}/{tab}`. A bare profile opens Home. Unknown profiles redirect to selection. FinLayout switches from bottom navigation to compact and extended rails at 600 and 1024 logical pixels.

ProfileType is a pure Dart enum. FinsightProfile adds UI metadata. The selection notifier records an onboarding choice. The route identifies the screen, including on direct entry. Neither proves identity. Only Personal Home, Track and Plan mount FinancialView. Do not reuse their demo provider for Business, Freelancer or Merchant.

## Read path

1. `lib/finance/state/finance.dart` binds a profile-scoped FinanceRepository. The only implementation, `data/demo_repository.dart`, seeds a synthetic monthly ledger once per provider lifetime. Replacing this binding is the integration point for an API adapter.
2. The five asynchronous read contracts in `domain/repositories.dart` expose accounts, transactions, budget, bill occurrences and a consistent snapshot. Their aggregate ensures the reads use the same profile. There are no write methods yet.
3. `domain/ledger.dart` validates references and builds immutable balance and posted-history collections. The current implementation reads the entire small ledger, sorts newest first with ID as tie-breaker and calculates monthly cash flow.
4. Riverpod caches the same snapshot for all three tabs. FinancialView presents loading, data or a retry action. The simulator keeps only text input locally. Refresh invalidates the snapshot. Recreate the demo repository to change the seeded month.
5. Home shows five rows and See all opens Track with the full posted list. Plan passes the shared snapshot to PurchaseImpact without writing a transaction. The illustrative health card is gated on demo mode.

## Accounting contract

- MonetaryAmount represents INR only. Store signed integer paise within ±9,007,199,254,740,991 including intermediate results for exact web interchange. Parse up to ten whole digits and two fractional digits for purchases. Reject excess precision, signs and grouping separators. No implicit rounding or currency conversion. Use explicit INR codes on the wire, Python integers and PostgreSQL BIGINT with matching checks. Reject unsupported currencies.
- Transaction values are positive. Opening balances, net amounts and shortfalls may be signed. Only posted entries move money. Pending and failed rows remain available in repository history. Reversed status removes the original effect retrospectively. Resolve linked refunds before reversing their original.
- Income credits the account. Expense debits it. A single transfer debits its source and credits a distinct owned destination without affecting income or spending. A refund must link to a posted expense on the same account at or before the refund date. Cumulative refunds cannot exceed the original. Reduce spending on the refund date, even if that produces negative period spend.
- Store UTC instants. Construct the demo month from device-local calendar boundaries, inclusive start and exclusive end. Use all posted entries for balances, only period entries for cash flow. Future adapters must supply posted history as of the read time and keep scheduled entries unposted.
- Remaining budget equals limit minus net spending. Reserve unpaid occurrences due before period end, including overdue ones. A recurring expense must match one occurrence and amount exactly. Only one posted settlement is allowed. Safe to spend equals the lower of balance and budget remainder less reserves. Negative results expose shortfalls. A purchase subtracts its cost independently from balance, budget and allowance.
- Progress fractions serve the UI only. Display whole percentages truncated toward zero. A zero limit has no percentage. The warning threshold begins at 80%. Future fractional allocations need explicit rounding and reconciliation tests.

## Proposed evolution

Keep commands separate from read providers. Validate ownership in the service, submit each command with a stable idempotency key and invalidate affected queries after success. Bind providers by authorised profile ID, dispose private caches on sign-out and re-evaluate periods at rollover. Add paginated history and a consistent server summary before scaling.

Use one Python FastAPI service with versioned REST contracts, SQLAlchemy and Alembic. PostgreSQL owns durable data. Model users owning profiles, profiles owning accounts, transactions referencing accounts, categories and merchants. Enforce profile isolation, unique occurrence settlements and atomic transfer updates. Index account and posting time together. Test migrations and restores against synthetic records. Use protected storage for insurance files and retain access-controlled metadata separately.

Introduce entities only with their workflows. Identity owns User records. Track owns Category and Merchant references. Transfer currently lives in a single Transaction. Plan owns future allocations, savings goals, targets, recurrence templates and insurance. Pay attaches payment metadata to ledger entries. Analytics owns versioned scores, alerts, insights, forecasts and predictions.

Compute facts deterministically and reconcile Dart and Python against common test vectors. Evaluate scikit-learn against rules and chronological baselines. Optional Ollama explanations may consume only authorised minimal aggregates, never credentials, unrestricted SQL or write capabilities. No backend, authentication, durable storage or AI service exists today.
