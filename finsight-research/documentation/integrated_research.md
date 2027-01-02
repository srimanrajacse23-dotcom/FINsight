# FINsight · Integrated research protocol

The common study measures three separate endpoints on the same histories. R6 flags unusual rows, R7 models future ledger totals and recent financial condition, and R8 calculates and checks responses. Better detection need not improve forecasts or decisions. No causal effect on wellbeing is tested.

## Study boundary

Seeds 20270121, 20270122 and 20270123 independently generate 25 users in each of four profiles, 300 histories in total. The study has one 100-basis-point target per population to contain disk use and permit complete replay. The Mac initially had 4.6 GiB free. The R5 settings adapter changes the population and seed, and removes the large-study minimum row check. R2 behaviour and R3 intervention mechanisms are unchanged. The enriched ledgers contain 141,108, 140,998 and 140,402 rows, including 1,419, 1,418 and 1,415 injections. All three stages see the same synthetic ledger including unusual payments. The study cannot identify prevalence effects or measure generalisation beyond this generator.

## Contracts

* Join by population seed and user only for history or reporting. Transaction IDs join outputs within a population. Neither ID is a model feature. Profile order is Personal, Business, Freelancer, Merchant. Dates are Gregorian. R6 stores daily ordinals. Month 0 is January 2025 and month 23 is December 2026.
* R6 uses only completed days, never a within-day ordering. Explanations contain observed attributes, component names, evidence, score, cut, binary alert and version. Raw evidence is not a probability. R7 uses all ledger rows irrespective of alerts. No outcome label or group identifier enters either predictor.
* R7 publishes integer paise per target month and lead, signed cash flow, lower and upper endpoints and a 0–100 health diagnostic. Savings transfers are included in ledger outflows. No opening balance is available.
* R8 freezes the context after September 2026 (month 20). It reads that month's R6 alerts, the September R7 diagnostic and October lead-one profile estimates with intervals. Its projected net is the difference of forecast income and expense. The independently fitted R7 net forecast is a separate benchmark. No actual October values enter the Coach. Only reference evaluation can compare predictions to outcomes.
* Per-seed manifests store configuration, source manifest SHA-256 and output hashes. R8 verifies both upstream sets. The audit checks currency, percentages, monthly links, recommendation triggers and simulation accounting. The verification command regenerates deterministic artifacts from the frozen data in a temporary directory, excluding timing manifests and stochastic service calls. The pre-study inventory covers R2/R3 inputs and R4/R5 result files including R5 datasets. No prior experiment is rewritten.

## Run locally

Use CPython 3.14.5 and the [R4 environment](R4.md) on macOS or Linux with the prior research exports in place. Run from finsight-research. No new package is required. Keep the three configurations fixed across the run.

```sh
python -m pip install -r requirements-r4.txt
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 VECLIB_MAXIMUM_THREADS=1
python -m experiments.shared.data
python -m experiments.r6.runner
python -m experiments.r7.runner
python -m experiments.r8.runner
python -m experiments.shared.audit
python -m experiments.r8.local
python -m experiments.r8.local --schema
python -m experiments.shared.report
python -m experiments.shared.verify
pytest -q
ruff check .
ruff format --check .
```

The two local commands are optional. They query only loopback Ollama, never install models, and log availability. If unavailable the deterministic study still runs and service-specific graphics are skipped. The second check is exploratory on the same prompts. For existing results run the verifier directly. For independent recreation choose fresh leaf directories under the configured export roots for the dataset and all stages. Generation and experiment directories reject overwrite. The report and audit commands refresh derived summaries in the selected run.

The completed study uses exports/integrated/study, exports/r6_results/study, exports/r7_results/final and exports/r8_results/study. A preliminary R7 run under study counted users instead of user-months in its n column. The corrected final run was independently checked and is the only R7 run used downstream. Figures are local PNG and vector PDF files in each result root's figures directory. Markdown tables preserve observed summaries in Git.

See [R6](R6.md), [R7](R7.md) and [R8](R8.md) for the module-specific contracts, controls and limitations.
