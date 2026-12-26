# FINsight project status

Branch at verification — `feature/personal-dashboard`, tracking `origin/feature/personal-dashboard`. Baseline `14e263b` preserves the original dashboard and simulator. Latest verified application commit at documentation time — `427d1a6`. Run `git log -1 --oneline` for the current tip including subsequent documentation.

## Working now

- Onboarding, four profile choices, five-tab navigation, direct routes, mobile bottom bar and wider rails.
- Personal Home, read-only Track and Plan consume the same synthetic in-memory snapshot. Home opens full posted history. The simulator previews a purchase without mutating the ledger.
- Shared exact INR arithmetic, period budgets, bill reservations, refund and transfer validation and repository read contracts. Loading and retry are shared. No new package was required.

## Verification

Flutter 3.47.9 stable, Dart 3.13.7, flutter_riverpod 3.5.0 and go_router 16.3.0. Baseline analysis and 52 tests passed. At the application checkpoint, Dart formatting ran across lib and test, flutter analyze --no-pub returned no issues, flutter test --no-pub passed 61 tests and flutter build web --release --no-pub produced build/web. No browser usability or native release testing was performed.

## Gaps and risks

- Track has no write commands, filters or persistence. Categories are labels. A fixed demo month is seeded at repository creation. Recreate the repository to roll to another month. All history is loaded in memory.
- Health score 72 is illustrative. Home quick actions display demo notices. Plan has no budget or schedule editor. Pay, Coach and all Business, Freelancer and Merchant tabs remain placeholders.
- No authentication, protected profiles, backend, database, AI, live financial integrations or document storage. Never enter private data.
- Android release signing still uses debug configuration. Check release Internet permission and macOS network-client entitlement before API integration. Verify Xcode selection and signing before Apple builds. Web metadata still needs branding. No Windows or Linux runner exists.

## Next milestone

Add validated, in-memory Personal transaction commands and forms. Verify that edits, deletes and invalid submissions preserve consistent balances, budgets and purchase previews on all three tabs. Keep persistence and identity work behind the contracts described in ARCHITECTURE.md.
