# FINsight R9 replication protocol

Use a clean checkout on feature/payment-ecosystem. Run the following from finsight-research. Keep previous exports in their original checkout. The generator and fit stages refuse to reuse populated output directories. No application database or cloud credentials are involved.

## Environment and resources

Reference host was an 8 GB Apple M1 running macOS 26.6.2 arm64 with Python 3.14.5. The starting free disk space was about 4.9 GiB. We selected 25 users per profile per seed to leave room for replay and the local model server. Run serially. Allow several GiB for CSVs, temporary regeneration, the UCI archive and dependencies. The original R2 and R3 generators are imported unchanged through the R5 settings adapter. It changes seed and cohort size and relaxes the historical minimum row volume. The simulator distributions and event taxonomy remain fixed.

```sh
python3.14 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements-r4.txt scipy==1.18.1 threadpoolctl==3.8.0
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 VECLIB_MAXIMUM_THREADS=1
python -m experiments.r9.data
python -m experiments.r9.detection
python -m experiments.r9.finance
python -m experiments.r9.amount
curl -fLsS https://archive.ics.uci.edu/static/public/502/online+retail+ii.zip -o exports/r9_datasets/uci.zip
shasum -a 256 exports/r9_datasets/uci.zip
```

Compare the archive digest with 572e36277c2390fbfde10664750731e0a86f55e33470d91919085f0408e67bfb before parsing. If the archive differs investigate the release. Chen, D. (2012), [Online Retail II](https://doi.org/10.24432/C5CG6D), UCI Machine Learning Repository, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). We derive monthly positive line sales in pence from quantity times unit price. Keep the second sheet for the overlapping December 2010 and drop partial December 2011. Missing customer IDs need no imputation for aggregate sales. Refunds and nonpositive lines are excluded. The external output measures gross positive activity only.

```sh
python -m experiments.r9.external
python -m experiments.r9.statistics
python -m experiments.r9.replay
python -m pytest -q
ruff check .
ruff format --check .
```

For the independent language run start local Ollama with the two Gemma 3 tags and compare digests to paper/tables/models.json. No automatic model pulls. Run these after deterministic jobs. Without these weights retain the archived responses and skip these two commands. Redraw charts alone using python -c 'from experiments.r9.figures import art; art()'.

```sh
python -m experiments.r9.language
python -m experiments.r9.figures
```

## Output contract

* config/r9.yaml defines the five population seeds, rates in basis points, bootstrap seed 20270136, replicate count 2000 and local inference settings. R4 through R8 settings and implementations remain authoritative for reused methods. The paper/tables/environment.json file records versions.
* exports/r9_datasets contains prior.json for historical exports, digests.json for fresh files, environment.json, generation times and one directory per seed. Under each seed bp_50, bp_100 and bp_200 hold the generated ledgers, feature matrix, labels, partition counts and generator settings. Compare SHA-256 fields in paper/tables/datasets.csv by seed and rate. Observed prevalence is injected divided by total. Training, validation and testing counts sum to total. Compare generated data rather than run times or machine metadata.
* exports/r9_results/detection/{seed}/{rate} holds per-model metrics, confusion counts, type and event recalls, profile breakdowns, thresholds, weights, intervals and timings. F1 is twice true positives divided by twice true positives plus both error counts. Profile and type summaries average seed-level ratios rather than pooling all transactions. See R4_methodology.md through R6_methodology.md and experiments/r9/detection.py for inherited features and cut policies.
* finance/{seed} records one row per user, target, field, method and lead for forecasts, per user and intervention for each health method, and per user, case and policy for actions. Values are paise except health points, indicators and ratios. The one-percent ledger includes injections. See R7_methodology.md and R8_methodology.md for predecessor baselines. external.csv uses pence. ollama holds local responses and model metadata.
* paper/tables is the compact publication snapshot. See the [claim register](../paper/supplementary_material.md). The statistics command prints the paired recommendation difference. Benchmark timings are seconds and peak process RSS is MiB. Stage timings may overlap. The recorded core sum includes generation, detection, finance and language calls only. It excludes separate exploratory controls, UCI processing, aggregation, downloads, testing, replay and typesetting. No total end-to-end wall clock was recorded.
* Replay hashes all historical and fresh files, regenerates one population and its three CSV arms in temporary storage, and repeats all main detection and finance fits against the five frozen inputs. It checks byte equality except timing files. External aggregation, extra amount controls and generative responses are separate from this replay. Exact floating-point bytes may change on different BLAS builds. Temperature zero cannot guarantee identical prose.
