# FINsight project status

Development branch — `feature/personal-dashboard`, tracking `origin/feature/personal-dashboard`. The integrated Personal application checkpoint `5511f6c` builds on `f3b87c5`. Use `git log -1 --oneline` for the current tip.

## Connected milestone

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
