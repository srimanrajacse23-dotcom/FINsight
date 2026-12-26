# FINsight project status

Development branch — `feature/personal-dashboard`, tracking `origin/feature/personal-dashboard`. The integrated Personal application checkpoint `5511f6c` builds on `f3b87c5`. Use `git log -1 --oneline` for the current tip.

## Working in memory

- Onboarding, four profile choices, responsive navigation and five working Personal tabs. The other profiles have placeholder destinations.
- Home shows shared account balances and histories, monthly totals, budget, commitments, cash-flow and trend bars, an illustrative health breakdown, highlights and transaction actions.
- Pay offers simulated recipient and bill payments with pending review, cancellation, insufficient-funds failure, successful posting and linked reversal. No money moves.
- Track supports income and expense entry, editing, reversal, details, merchant search and filters. Posted transactions drive totals. Reversed records stay in history.
- Plan supports the current month and category limits, budget archive, scheduled bills and payment history, savings reserves, fictional insurance policies and an independent purchase preview.
- Coach answers supported questions from the current snapshot and keeps session answers. Estimates require recorded spending in each previous three months. No model is installed.

Home and Coach share profile and review controls. Quick access links to Plan sections, Pay preselects demo recipients, and Track and Coach show the same monthly category breakdown. The responsive design was checked on Home and Coach in Chrome at 390 × 844.

## Verification

Flutter 3.47.9 stable and Dart 3.13.7 with Riverpod 3 and GoRouter. Dart formatting completed, Flutter analysis returned no issues, all 84 tests passed and the release web build succeeded. Both macOS entitlement files passed plutil validation. Milestone 01 passed 67 tests. The Personal suite adds payment lifecycle and reconciliation, scheduled commitments, goal and budget changes, policy validation, analytics, cross-tab workflows and narrow-screen tests.

Separate macOS Chrome window, desktop 1200 × 820 and mobile viewport 390 × 844. A ₹1,000 simulated payment lowered the bank balance to ₹1,83,250. Track found the linked expense by merchant. Plan and Coach both showed a ₹1,200 shortfall for a ₹10,000 purchase. Paying the ₹1,750 utility bill lowered balance to ₹1,81,500 and raised expenses to ₹41,200. Safe to spend remained ₹8,800 because the bill was already reserved. The next occurrence appeared in January. Chrome initially rejected valid image dimensions on web. After replacing the unsupported descriptor check with header validation and codec decoding, the final build attached, saved and displayed a synthetic PNG under a masked policy number.

## Limits and next milestone

Reloading resets all records and images. The seeded month stays fixed for the session. Whole-history calculations target demo-sized datasets. New manual rows are limited to income and expenses. Refunds and internal transfers have accounting rules but no dedicated entry forms. Accounts are fixed demo accounts. Categories are manual. Insurance supports a single still PNG or JPEG per policy, without PDF support, encryption or durable storage. Use fictional samples only.

No backend, database, authentication, private user profiles, live payment provider or trained AI. No native release verification in this milestone. Review Android signing and networking, macOS network entitlement and Apple toolchain configuration before distribution. Windows and Linux runners are absent.

Next, define authenticated profile ownership and versioned REST contracts. Use the shared ledger tests as acceptance fixtures for the FastAPI and PostgreSQL implementation, including retry safety and cross-user isolation.
