# FINsight engineering instructions

FINsight is a final-year engineering project for understanding money across Personal, Business, Freelancer and Merchant profiles. Home, Pay, Track, Plan and Coach share one ledger. Preserve working user flows, verify the current tree first and explain significant changes.

## Code and design

- Use Flutter, Dart, Riverpod 3 and GoRouter. Keep one feature-first app. Centralise URLs in lib/app, layout decisions in FinLayout and reusable presentation in lib/shared.
- Put financial rules and contracts in lib/finance/domain, adapters and fixtures in data and providers in state. Keep domain code independent of Flutter. Keep API and database objects out of widgets.
- Watch read providers in builds, read controllers for explicit commands, dispose resources and override repositories in tests. Keep transient form text local. Scope private state by authenticated profile and clear it on session changes. Never trigger a financial write from a rebuilding or retrying provider.
- Reuse ivory, forest, sage, rounded cards, wave motifs, typography, motion, spacing and shadows. Preserve readable contrast, semantic labels, text scaling, keyboard access and responsive bottom bar or rail behaviour. Include accessible loading, empty, retry and failure states.
- Add dependencies only for a demonstrated need after checking SDK compatibility, licence and target platforms. Review lockfile changes. Avoid unrelated upgrades or competing frameworks.

## Financial integrity and privacy

Follow ARCHITECTURE.md for accounting rules. Use bounded integer paise and explicit INR. Reject excess precision. Never calculate money with doubles. Keep positive transaction magnitudes, explicit direction, UTC instants and half-open calendar periods. Exclude unposted and reversed activity. Validate transfer ownership, refund limits and single settlement. Test boundaries and reconciliation. Keep demo fixtures labelled and isolated from real records.

The intended service is Python FastAPI, REST, PostgreSQL, SQLAlchemy and Alembic. Enforce ownership server-side, validate input, protect secrets and documents, redact logs and keep credentials out of the client and Git. Use synthetic fixtures. No real payment processing without separate authorisation, provider integration and security review. Deterministic analytics own financial facts. Evaluate scikit-learn before adopting models. Optional Ollama receives minimal approved context and no write access.

## Verification and source control

1. Read PROJECT_STATUS.md and the roadmap. Inspect branch, upstream, staged, unstaged and untracked changes. Preserve user work and back up before risky changes. Respect read-only tasks and any narrower user scope.
2. Work in coherent increments. Update tests, status and affected documentation. Run dart format on changed Dart files, flutter analyze, flutter test and practical builds. Add backend and migration checks when those layers exist. Report actual results and limitations.
3. Inspect diffs and staged paths, run git diff --cached --check and inspect for secrets, private records and unrelated changes. Stage intended files only. Make descriptive feat, fix, refactor, test or docs commits at meaningful milestones and before risky modifications when appropriate.
4. For authorised development, push verified milestones to the existing GitHub feature branch. Compare the remote ref with the local commit. Never force-push, rewrite shared history, delete branches, discard user work or change remotes without explicit approval. Preserve local commits and report conflicts or authentication failures.
5. Done means the scoped workflows and tests pass, docs reflect reality and outstanding risks are disclosed. Report changed files, verification, commit messages and hashes, push status and remaining work. Never claim a simulation, placeholder or untested platform is complete.
