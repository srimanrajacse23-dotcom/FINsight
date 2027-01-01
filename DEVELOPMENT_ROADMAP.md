# FINsight development roadmap

Extended the illustrated dashboard design to authentication and workspace selection. Added Coach reading controls, privacy details and keyboard-aware composition.

Implemented month navigation, day filtering, accessible activity markers and animated metric transitions in the connected app.

Dashboard visual pass — profile-specific landscapes, motion-aware shortcuts, updated mobile navigation and compact-screen coverage for work balances.

Implemented interactive monthly comparisons for connected dashboards with drag and tap selection, reduced-motion support and card-level privacy controls.

Cross-profile usability pass — direct mobile search, safer sign-out, responsive task shortcuts, dark appearance fixes and shared loading and retry states.

Implemented for connected simulations — scenario controls, four-profile activity counts and month selection in the walkthrough. Generated records stay fictional and use the existing isolated ledger.

Milestone 01 delivers in-memory Personal income and expense creation, editing, confirmed reversal, details, search, filters, sorting and shared Home and Plan updates. The connected milestone preserves this mode.

The Personal milestone adds simulated Pay, editable monthly allocations, recurring commitments, goals, session policy images, account histories and deterministic Coach answers. These are in-memory workflows. No private records should be used.

Connected Personal now implements the identity and persistence foundations of phases 2–4. FastAPI serves an authenticated Flutter release. PostgreSQL stores owner-scoped records. See [verification and remaining release gaps](PROJECT_STATUS.md).

Milestone 03 implements deterministic Personal intelligence, reporting, transparent heuristics and an optional provider interface. See [the architecture](ARCHITECTURE.md#personal-intelligence-engine).

Milestone 04 adds chronological evaluation of three spending methods and optional local Ollama interpretation. The nearest-neighbours model stays in the evaluation screen.

Milestone 05 adds opt-in daily forecast and score history, closed-month actuals, paginated report drill-downs and interval diagnostics by income pattern. It compares spending rules and a classifier on synthetic examples. See [results and limitations](PROJECT_STATUS.md).

Milestone 06 measures saved forecast errors over 12 closed months, compares experimental trend ranges with rolling ranges and adds confirmed single-date and older-history deletion. See [verification](PROJECT_STATUS.md).

Milestone 07 introduces connected Business, Freelancer and Merchant profiles across all five tabs. The [profile contracts and proposed retention lifecycle](ARCHITECTURE.md#connected-work-profiles) define access and remaining limits.

Milestone 08 adds bounded work and Personal ledger responses, on-demand documents, account erasure, process-local limits, a synthetic restore drill and a local verification script with a hosted CI template. See [release evidence and remaining gates](PROJECT_STATUS.md).

Milestone 09 adds a reproducible [showcase and hosting guide](deploy/README.md), branded web and Android builds, external signing configuration, hosted startup checks, archive rotation and erasure replay. See [local measurements and remaining gates](PROJECT_STATUS.md).

Milestone 10 decodes Personal history incrementally, shares immutable posted history, measures browser heap at two ledger sizes and exercises connected Android and local HTTPS staging. See [qualification results](PROJECT_STATUS.md).

Milestone 11 introduces server reconciliation and on-demand Personal search for large ledgers. The [qualification report](PROJECT_STATUS.md) records Chrome results, release checks and external gaps.

Milestone 12 adds exact history totals, first and last page navigation and repeatable [deep-search and metadata measurements](PROJECT_STATUS.md).

Milestone 13 pages payment and bill history, retains active reviews and protects recurring reserves after reversal. See [verification and measured payloads](PROJECT_STATUS.md).

Milestone 14 profiles server reconciliation and pending-review growth, groups ledger movements in PostgreSQL and fetches payment details on demand. See [measurements and release limits](PROJECT_STATUS.md).

Milestone 15 adds server-side schedule pages, a whole-ledger reserve and concurrent review checks.

Milestone 16 adds hosted readiness and response controls, a service template, HTTPS checks and a connected Android preview build. Local qualification passed. Hosted and device qualification remain open.

The [pre-qualification product update](IMPROVEMENTS.md) adds the Personal planning tools and work registers, statement handling, account controls and evidence links. The guide separates tested functionality from partial workflows and remaining proposals.

Milestone 17 targets final regression and demonstration. Before tagging, verify distribution signing and connected releases on target hardware, run hosted CI including Apple and Android jobs, and rehearse deployment and retention on a managed staging host.

Each phase includes tests and a reviewed Git checkpoint. Start integration as soon as each contract is available.

| Phase | Dependencies and work | Exit evidence |
|---|---|---|
| 1. Personal workflows | Maintain all five in-memory modules. Extend coverage for native document selection and accessibility. | One edit updates Track, Home and Plan. Empty, loading, failure, retry, keyboard and narrow-screen flows pass. |
| 2. Service and identity | Agree on money, error and ownership contracts. Implement FastAPI sessions, profile authorisation, validation and documented REST commands. | Endpoint tests reject foreign resources and duplicate writes. No private data in logs. |
| 3. Persistence | Map contracts to PostgreSQL using SQLAlchemy and versioned Alembic migrations. Add constraints, transactions, indexes and synthetic fixtures. | Restart, migration, rollback or recovery, cross-profile and restore tests pass. |
| 4. Financial management | Connect API repositories. Add account reconciliation, refund corrections, transfers, budget allocations, targets, schedules, alerts, simulated payments and private policy documents. | Reconcile ledger, budgets, settled bills and simulator through restart and retry. Simulations never move real funds. |
| 5. Intelligence | Use sufficient authorised history for category rules, trends, explainable scores, forecasting, monthly reports and evidence-backed Coach responses. | Compare classifiers with rules, backtest forecasts chronologically and verify limited-data fallbacks, grounding and privacy. |
| 6. Integration and profiles | Stabilise Personal first. Reuse scoped contracts for Business cash flow and roles, Freelancer receipts and irregular income, Merchant sales and refunds. Validate each profile's requirements before building its screens. | All five tabs have tested profile-specific journeys. Switching profiles or signing out cannot expose prior data. AI outages leave the ledger usable. |
| 7. Release qualification | Run CI, financial regression, API, database, security, accessibility, large-history performance and platform tests. | No unresolved critical failures. Document measured performance, supported platforms and known limitations. |
| 8. Deployment and demonstration | Configure signing, network permissions, web branding and hosting. Verify Android and web releases, then macOS and iOS where supported. Prepare sample data, architecture diagrams, evaluation and viva materials. | Reproduce a clean launch and demonstration from a tagged release, including recovery when inference is unavailable. |

Design components and synthetic evaluation datasets can progress independently. Defer offline synchronisation until conflict policies are defined. Live payments require a separately approved provider, security and compliance milestone.

## Product expansion sequence

1. Payments. The connected release includes reviewed transfers between owned accounts, server-issued personal and merchant codes, camera scanning, ID verification, saved beneficiaries, payment search, simulated billers and recharge plans. Physical camera qualification remains open. All settlement remains simulated. Scanning must only open a review.
2. Business. The connected Business workspace includes customer and vendor records, draft and issued invoices, payables, partial and QR settlement, credit notes, journal entries, financial statements and reconciliation. See [Business books](ARCHITECTURE.md#business-books).
3. Freelancer. Freelance studio now links clients, projects, tasks, milestones, timers and timesheets to invoices and payments. See [project billing](ARCHITECTURE.md#project-billing).
4. Merchant. Retail desk now supports suppliers, stock, multi-item sales, returns, daily closing and QR-linked settlement. See [retail accounting](ARCHITECTURE.md#retail-accounting).
5. Personal. Connected Personal now includes receipt OCR, reviewed category suggestions, duplicate checks, recurring charge detection, debt strategies, subscription schedules and emergency planning.
6. Shared services. The Money centre includes a profile calendar, in-app notifications, search and audit views, encrypted image storage, forecasts, Coach evidence and opt-in comparative reports. Local web qualification is complete. Hosted and physical device qualification remain open.

No live banking, UPI or telecom provider is connected. A future provider must use separate authorised integration and settlement controls.

## Profile expansion

7. Dedicated navigation and dashboards. Connected Business opens Payments, Books and Planning. Freelancer opens Clients, Projects and Finance. Merchant opens POS, Inventory and Finance. Home contextualises each workspace with operational totals, shortcuts, a six-month chart and alerts. Coach opens the profile evidence view.
8. Shared work finance. Each work profile has account allocations, internal transfers, income and expense entry, reviewed receipt capture, CSV matching, reconciliation snapshots and monthly category budgets. See [work accounts](ARCHITECTURE.md#work-accounts).
9. Business payroll, approvals and advanced accounting delivered in the connected app. Includes owner review, department budgets, quotes, recurring invoice issuance, ageing and period reports.
10. Freelancer retainers, selective time billing and client workflows delivered. See [payroll and client work](README.md#payroll-and-client-work).
11. [Retail delivery, checkout and stock improvements](README.md#merchant-deliveries-and-checkout) delivered with partial receipts, cancellation, counts and cash change.
12. [Profile health, scenarios and forecast evaluation](ARCHITECTURE.md#retail-order-state-and-work-diagnostics) delivered across the three work profiles.
13. [Conversational work Coach and local evaluation](README.md#work-coach) delivered with opt-in routing and a synthetic benchmark.
   - **Phase 13.5** · [Financial review, Coach, simulation and usability](README.md#financial-review) across the four profiles in one delivery.
14. [Integrated release and security qualification](PROJECT_STATUS.md#phase-14-local-release-qualification) completed locally. Hosted and physical-device sign-off remain open.

## Phase 15 release gates

See the [deployment rehearsal](deploy/README.md#phase-15-production-rehearsal) and [qualification record](PROJECT_STATUS.md). All external sign-offs remain open.

| Gate | Repository preparation | Required external evidence |
| --- | --- | --- |
| 15A | HTTPS staging probes and service configuration | Managed environment, DNS, TLS, secrets and database |
| 15B | Shared hosted request limits and closed registration | Independent review, retention approval and proxy validation |
| 15C | Sign-in autofill, screen reader errors and beta guidance | Accessibility and connectivity acceptance |
| 15D | Connected preview and simulator checks | Physical devices, Apple builds and release identities |
| 15E | Request timing, timer, bounded concurrency and recovery drills | Alert delivery, concurrency targets and managed restore |
| 15F | Versioned beta build and compatible release switch | Hosted CI success and actual staging rollback |
| 15G | Closed pilot and four acceptance journeys | Tester feedback and sign-off |
| 15H | Deployment, verification and rollback procedures | Approved launch, monitoring and release tag |

## Phase 15I · Shared mobile demonstrations

The [three-phone launcher](README.md#phase-15i--three-phone-demo) links three synthetic accounts in a disposable local PostgreSQL database. Connected browsers follow incoming payments, report connectivity loss and offer a reload when a new Flutter web build is published. QR dialogs stop displaying paid or expired requests. Personal includes timestamped indicative INR gold pricing and purity estimates. Physical LAN, certificate trust and camera verification remain open.

## Phase 16 — connected release candidate

Four-workspace presentation, tours and session reminders, Personal draft sync, correction search, budget renewal and indicative gold alerts are available for simulated use. Existing receipt extraction, recurring expense review, local Coach and biometric privacy cover remain part of the app.

Before a public release, verify on real devices and networks, complete accessibility, security, privacy and user reviews, qualify production infrastructure and sign distribution builds. Background push delivery, durable offline storage, complete translation and biometric account authentication remain separate work.

## Deployment qualification

The closed pilot now has a clean build export, Linux startup validation, authenticated cross-profile load checks and a disposable two-worker outage rehearsal. Qualify the actual installation, signed clients, physical-device workflows and accessibility separately. Keep public registration closed until independent reviews and operational approvals are recorded.

## Phases 17–25 · Android 1.5.0 delivery and open work

This release is an incremental demo build. Production approval, external integrations and device acceptance remain open.

| Phase | Included in this build | Work remaining |
| --- | --- | --- |
| 17 | Private hosted simulations, native print/CSV/JSON, system review reminders, supported Android dictation, hosted question matching, group invitations and Android sharing | Physical-device acceptance |
| 18 | Optional Android device unlock, credential-save prompt for personal signups, signup length feedback and domain checks, device photo and default profile, single-use recovery codes, individual session revocation, foreground sign-in alerts, optional authenticator codes and login address changes, named trusted sessions with selective sign-out | Verified email ownership, email delivery for recovery |
| 19 | Signed 1.5.0, build notices, local upgrade verifier and isolated database restore rehearsal, on-demand release monitoring | Durable hosted backups and restore, continuous monitoring, automatic deployment and rollback, in-app download and installation |
| 20 | Account revision polling for Store commits, received-payment counts, encrypted draft queue and saved preferences, cached worksheets, read-only offline monthly summaries, alerts, calendar, scenario preview and saved coach insights, stale edit checks | Event delivery, full offline dashboards and posting, full conflict resolution and background payment push |
| 21 | Daily spending allowance, gold cost basis and purity comparison, investment gains, subscriptions, cover and goals worksheets, monthly bill creation, observed daily gold history, Android background 24K price watch | Additional quote provider, physical alert acceptance, portfolio and insurance provider integrations |
| 22 | Two-week invoice/payable outlook and Android printing, attendance, leave, purchase approvals and tax worksheets, linked payables for gross pay, approved purchases and tax, delegated purchase and leave reviews, monthly base payroll batches, purchase order, receipt and closure tracking | Partial deliveries, supplier returns and statutory reporting |
| 23 | Project receipts less expenses per logged hour, hours overruns and printable invoices, contracts, retainers, currency, pricing and pipeline worksheets, linked projects and converted receipt posting, project-specific delegated time entry, reviewed recurring invoice batches | Contract execution, unattended billing, live FX and extended sales workflow |
| 24 | Replenishment shortfall after stored and incoming stock, printable receipts, loyalty, promotion, closing and reorder worksheets, stock-linked promotional sales, restricted single-product cashier sales and alias points accrual and non-cash redemption, location totals and scoped stock receipts | Bluetooth printers, separate inventory per location |
| 25 | Embedded read-only financial topic matching, previous-topic follow-ups and new ledger-derived answers, private saved replies and ratings, opt-in device history, selected multilingual questions and monthly replies, interactive cash flow scenarios with rolling error comparisons, trend fitting and shortfall stress tests in all four reports | Hosted generative inference, full multilingual coverage and broader predictive modelling |

Use synthetic data throughout. Signing an APK does not authorize handling real payments.

## Sections 14–30 follow-up after 1.5.0

The pasted feature specification ends at 13. This maps the subsequent gap review to the connected app. It describes source coverage, not hosted availability. All amounts are simulated. A worksheet records inputs and computes results without moving money.

| Section | Available scope | Remaining boundary |
| --- | --- | --- |
| 14 Payments | Group shares reconcile to the last paise, individual settlement markers, optional daily and single caps, receipt issue history | No group collection, automated dispute processing or bank scheduler. Review beneficiary and failed recurring payment flows separately. |
| 15 Personal | Net worth, emergency reserve, household budget, credit use, savings challenges, retirement, debt payoff comparison, milestones and subscription states | Household inputs are private. No collaborative family ledger, bureau feed or automatic portfolio import. Pausing a worksheet does not cancel a linked bill. |
| 16 Investments | Benchmark comparison, recurring investment projections and gold accumulation at user-entered prices | No market execution, diversified securities feed or verified background delivery on a phone. |
| 17 Business | Partial purchase receipts and returns, working capital, cash runway and break-even | Quantities track approvals. No automatic supplier credits, statutory filings or full accounting close. |
| 18 Freelancer | Contract and opportunity states, client exposure, capacity and remaining work estimates | No signature service, automatic FX feed or validated payment reliability model. |
| 19 Merchant | Location allocations and transfers, sales history by customer alias, loyalty tiers, stock indicators, price and supplier comparisons | Unallocated locations use shared stock. Printer and barcode workflows need hardware qualification. |
| 20 Teams | Location stock checks on delegated operations | No paid entitlement service or full multi-organisation administration. |
| 21 Documents | Duplicate image checks within a vault, dated warranty records | Warranty entries are manual. No external sharing or automated warranty extraction. |
| 22 Offline | One pending Android worksheet per account, workspace and profile with review and retry | No general offline ledger merge or disconnected payments. |
| 23 Identity | Existing trust and session controls, private payment controls | Email delivery, recovery by email and independent privacy review remain open. |
| 24 Demo | Seeded worksheets and a masked four-profile walkthrough in simulation | Linked screens can show demo amounts. Use fictional data. |
| 25 Operations | Local release, database and restore rehearsals | Managed monitoring, automatic rollback and physical upgrade rehearsal remain open. |
| 26 Intelligence | Cash extremes, spending comparisons, income stability and profile-specific indicators | Rule-based estimates. No hosted generative model. |
| 27 Evidence | Deterministic calculations with explicit inputs and regression cases | No independent model validation or drift review. |
| 28 Scenarios | Income loss, new costs, investment, debt, capacity and pricing projections | Independent inputs. No combined multi-profile stress model. |
| 29 Experience | Guided presentation, reduced-motion transition and masked totals | Full accessibility, translation and physical device review remain open. |
| 30 Integrity | Integer paise, revision checks, draft replay protection and share reconciliation | Requires broader concurrency, reconciliation and independent release review before real use. |

Android 1.6.0 build 8 packages this follow-up. The remaining boundaries above still apply.

## Critical work before high and medium priorities

- Mitigate free-host startup failures with bounded readiness checks. The free instance still sleeps. Record cold-start timings during device acceptance.
- Verify three physical Android phones using the [acceptance checklist](README.md#physical-android-acceptance-checklist). Separate Chrome sessions cover the software rehearsal only.
- Obtain independent security and privacy review of authentication, account boundaries, retention, backups and deployment settings. Internal regression tests are supporting evidence.
- Harden the existing one-time recovery flow. Mailbox verification and email resets still require an approved sender. Treat all email addresses as unverified. Do not enable email resets on an address without first establishing ownership.

Keep high and medium work separate. The deployed 1.6.0 client cannot supply an authenticator code when issuing a recovery code. Coordinate the new client and backend release and test that update before rollout.

## High-priority batch after the critical fixes

| Workstream | Source implementation | Remaining release work |
| --- | --- | --- |
| Hosted Coach | Built-in question classifier, profile-specific evidence and interactive income and cost stress tests | Generative conversation requires a configured provider. Validate forecast accuracy on representative histories. |
| Offline synchronization | Independent draft retries, conflict reasons and ordered Android worksheet queues | General offline ledger edits and automatic transaction posting remain outside the draft workflow. |
| Collaborative family finance | Monthly shared envelope, member approval and departure, manual expenses, access revocation and undo | Rehearse on physical devices. No joint accounts or automatic import of private transactions. |
| Recurring payments and disputes | 7, 30 and 90-day schedule projections plus private investigation, resolution and reopening | No unattended debits, external disputes or refund execution. |
| Backups and recovery | Daily backup checks with isolated restore verification, checksums and stale archive detection | Requires a supervised process with durable storage, PostgreSQL access and an operator alert destination. |
| APK delivery | Device opt-in, release checksum gating, package and signature checks, Android Downloads | Requires a new signed client and accessible versioned release asset. Check delivery and installation on a physical device. |

See the README for operating instructions. The medium-priority work remains separate.

### Medium-priority connected review tools

Implemented portfolio concentration and observed gold ranges, April–March statement snapshots and worksheet GST summaries, account-based contract acceptance, exact product scans and Android paired receipt output, Vault extraction and warranty dates, selectable cross-profile cash scenarios and English/Malay review controls. See README for entry points and assumptions.

Remaining acceptance work covers camera and physical printer tests on supported phones, assistive technology and translation review, deployment of matching client and server builds, and historical price coverage on the target host. Certified signing, statutory filings, hard ledger locks and live securities pricing are outside this simulation.

### Android 1.8.0 · hybrid guidance

The four conversational Coach views combine ledger facts, topic routing, bounded CPU language-model guidance and built-in fallback. A self-hosted variant can also use local Ollama. This scope excludes general-purpose chat, execution of financial instructions and autonomous money movement. Monitor host memory and latency under concurrent demonstration sessions.

### Startup and Coach response time

The sign-in animation now runs for 350 ms instead of 1100 ms. Anonymous readiness and secure credential reads overlap. The phone build preselects reviewed suggestions using FLAN-T5. Conversational follow-ups use the current profile’s last topic and fresh totals. Remaining validation includes physical device startup and hosted response times after rollout.

### Optional Groq GPT-OSS 120B

The four phone Coach views can request a short explanation from Groq. Activation requires a verified Free organization and an opt-in on the current Coach screen. Hosted activation, live provider testing and Android distribution are separate release tasks. Keep the hybrid catalog available for offline provider or quota failures.

### Streaming financial conversations

Added opt-in streaming, recent conversation context, cancellation and session-scoped profile history. Release validation still requires a matching backend rollout and live provider checks for streaming, then Android distribution. No new provider or paid tier is required.
