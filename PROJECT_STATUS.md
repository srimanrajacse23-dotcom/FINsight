# FINsight project status

Branch at verification — `feature/personal-dashboard`, tracking `origin/feature/personal-dashboard`. Baseline `14e263b` preserves the original dashboard and simulator. Milestone 01 builds on foundation checkpoint `1b1e83b`. Run `git log -1 --oneline` for the current tip including subsequent documentation.

## Working now

- Onboarding, four profile choices, five-tab navigation, direct routes, mobile bottom bar and wider rails.
- Personal Home, Track and Plan share one in-memory ledger. Home and Track create income and expenses for Bank or Cash. Open a row to inspect, edit or confirm reversal. Track retains reversed rows and supports merchant and description search, category, account, type and date filters, reset and chronological sorting. The simulator previews a purchase without mutating the ledger.
- Shared exact INR arithmetic, period budgets, bill reservations, refund and transfer validation and repository read and mutation contracts. Loading and retry are shared. No new package was required.

## Verification

Flutter 3.47.9 stable, Dart 3.13.7, flutter_riverpod 3.5.0 and go_router 16.3.0. Dart formatting covered lib and test. Flutter analysis reported no issues and all 67 tests passed including six new transaction tests. Chrome was exercised in a separate macOS window at 1200 × 820 and 390 × 844. A ₹500 expense reduced balance, budget remainder and available allowance by ₹500. Track reflected the edit, and reversal restored the initial totals. An additional ₹250.75 Cash income raised balance and income by exactly ₹250.75. The release web build passed. In the final build a ₹1,000 Plan preview remained active and recalculated through both expense creation and reversal. No native release builds were tested.

## Gaps and risks

- Reloading resets all changes. There is no persistence or backend integration. Transfer and refund integrity are covered in the domain. Their entry workflows remain deferred. Categories are labels. A fixed demo month is seeded at repository creation. Recreate the repository to roll to another month. All history is loaded in memory.
- Health score 72 is illustrative. Plan has no budget or schedule editor. Pay, Coach and all Business, Freelancer and Merchant tabs remain placeholders.
- No authentication, protected profiles, backend, database, AI, live financial integrations or document storage. Never enter private data.
- Android release signing still uses debug configuration. Check release Internet permission and macOS network-client entitlement before API integration. Verify Xcode selection and signing before Apple builds. Web metadata still needs branding. No Windows or Linux runner exists.

## Next milestone

Build editable monthly budgets and scheduled commitments on the shared ledger. Test budget changes, zero limits and settlement against both Home and Plan. Keep durable storage and authenticated profile access behind the repository contracts.
