# FINsight research generator · R1

This standalone experiment produces a reproducible synthetic cohort for the
FINsight paper. Every record is fictional. The dataset is synthetic and does
not represent real customer financial records. No Flutter installation,
database, service credentials or production modules are required.

## Run locally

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
- The nonnegative minimum_transactions value of 500000 is a future target.
  R1 produces no transactions, financial amounts, anomalies, scores,
  forecasts or AI evaluations. Future monetary values must use integer paise.
- CSV is the only export format. include_metadata controls optional runtime
  versions. The provenance manifest is always written.

## Architecture and reproducibility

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

Each run replaces exports/users.csv and exports/manifest.json. Archive them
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
real population prevalence. The experiments and documentation folders are
reserved for subsequent milestones.
