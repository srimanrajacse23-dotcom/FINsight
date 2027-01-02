# FINsight research generator · R1–R8

This standalone experiment produces reproducible users and transaction histories for the FINsight paper. Every record is fictional. The dataset is synthetic and does
not represent real customer financial records. No Flutter installation,
database, service credentials or production modules are required.

**For R3 on an existing baseline, go directly to [the R3 instructions](#r3-controlled-anomaly-study).**

## Run R2 locally

Use CPython 3.11–3.14. The reference run used Python 3.14.5. From this directory
on macOS or Linux, create an isolated environment and install the pinned packages.

```sh
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
python -m generator.engine --config config/default_config.yaml
pytest -q
ruff check .
ruff format --check .
```

NumPy supplies SeedSequence and PCG64. PyYAML parses the configuration with
a SafeLoader subclass. Pytest and Ruff are used only for development checks.

## R2 cash-flow histories

This dataset is synthetically generated. It does not represent actual customer financial records or establish the statistical distribution of real-world Indian financial behaviour.

The command above generates users.csv, transactions.csv, financial_events.csv,
monthly_summary.csv, validation_report.json and manifest.json under exports/.
For a second run add `--output exports/replay`. Use separate folders to avoid
overwriting earlier results. Budget about 500 MB of disk per full run.
To repeat just R1, add `--users-only` (defaults to exports/r1) or use the
original generator.engine.generate Python function. A legacy configuration
without behaviour also runs R1.

See [the R2 protocol](documentation/R2.md) for parameters, reconciliation,
chronological splits, file schemas and experimental limitations. R2 requires
the behaviour section in the supplied configuration. Dates must start on
the first of a month. Currency amounts are always integer paise.

## Configuration and scope

The default dataset is finsight_research_v1, version 1.0.0, in INR. Edit a
copy of config/default_config.yaml and pass its path to --config. All keys
are required. Duplicate, unknown and mistyped fields are rejected.

- Dataset name and version are nonempty strings. Use a nonnegative integer
  seed and positive integer user and month counts.
- The four profile quotas are nonnegative integers summing to the cohort
  size. The default is 250 users for each of the four profiles.
- Training, validation and testing lengths are positive whole months summing
  to the duration. The default 24-month plan reserves months 1–16, 17–20
  and 21–24 respectively. R1 validates this plan without creating time series.
- R2 requires at least minimum_transactions rows (default 500000).
  R1 produces no transactions, financial amounts, anomalies, scores,
  forecasts or AI evaluations. R2 uses integer paise.
- CSV is the only export format. include_metadata controls optional runtime
  versions. The provenance manifest is always written.

## R1 cohort architecture and reproducibility

1. generator/config.py validates YAML and reconstructs the effective configuration.
2. generator/random_manager.py derives a fresh PCG64 generator from the master
   seed and a SeedSequence spawn key of user ID bytes, separator 256 and
   component bytes. UTF-8 bytes cannot contain 256. Keep a stream for
   successive draws. Asking for the same key again restarts that sequence.
   Drawing from another user or component does not advance this stream.
3. generator/engine.py assigns sequential fictional IDs. Each ID gets one
   64-bit rank from its own profile stream. Sort by rank, breaking ties by
   ID, then fill Personal, Business, Freelancer and Merchant quotas in that
   order. Export in ID order. A different seed can change assignments while
   keeping IDs stable. Changing cohort size or quotas can shift rank boundaries.
   Profile quotas deliberately constrain assignments across users.

Each R1 run replaces users.csv and manifest.json in its output folder. Archive them
together before trying a new configuration. Avoid concurrent runs targeting
the same folder. The CSV is UTF-8 with LF endings and columns user_id,
profile and fictional. The manifest records configuration, assignment
counts, seed, version, UTC generation time and the CSV SHA-256 checksum.
Compare CSV bytes across runs. The timestamp is deliberately outside the CSV.
Generated files are ignored by Git.

For seed 20270102 the default 1,000-row CSV has SHA-256
`55bbaeeb046bc311930b3dad4862c466271e0b9c9cc1e16ad800866b0b85aa1e`.
The reference test guards against accidental changes to this protocol.
The balanced cohort is an experimental design choice and does not estimate
real population prevalence. Research experiments remain out of scope.

## R3 controlled anomaly study

**With the verified R2 exports already present, start here.** Do not invoke
the R2 generator when reproducing R3 on an existing baseline. From this
directory with the same Python environment, run

```sh
python -m generator.anomaly.pipeline --config config/r3.yaml
```

Read the [R3 protocol](documentation/R3.md), [intervention taxonomy](documentation/anomaly_taxonomy.md)
and [data dictionary](documentation/anomaly_data_dictionary.md). Results go to
exports/r3_anomaly/study in three independent prevalence directories. Use
`--run another_name` to repeat without overwriting a completed result.
The separate truth table identifies constructed interventions only. For model
inputs, use features.csv excluding feature_key. Never train on IDs, labels,
group references, dataset membership, row position or partition names.

## R4 comparative anomaly detection

Run seven detectors on the pinned R3 study using [the replication guide](documentation/R4.md).
Read the [methodology](documentation/R4_methodology.md) and [measured results](documentation/R4_results.md).
Install requirements-r4.txt for the complete test suite. The earlier generators still use requirements.txt alone.

## R5 context-aware anomaly detection

The [R5 replication guide](documentation/R5.md) covers independent populations,
day-close modelling and frozen transfer. See the [methods](documentation/R5_methodology.md),
[results](documentation/R5_results.md), [ablations](documentation/R5_ablation.md)
and [limitations](documentation/R5_limitations.md). R5 reuses requirements-r4.txt.

## R6–R8 integrated experiments

Follow the [integrated replication guide](documentation/integrated_research.md).
The new [specialist benchmark](documentation/R6.md), [rolling forecasts and health assessment](documentation/R7.md)
and [Coach audit](documentation/R8.md) run entirely within the research tree.
