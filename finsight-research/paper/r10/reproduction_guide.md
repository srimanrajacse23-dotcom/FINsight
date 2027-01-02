# Reproduce the R10 review package

Use a fresh full-history checkout of feature/payment-ecosystem. Work from finsight-research. Allow several GiB of free storage plus any model weights. Use Python 3.14.5. See tables/environment.json for exact measured versions. Existing R9 exports are optional for the arithmetic audit, which can instead use tables/r9_counts.csv. The baseline tree at 38aa285 must be available. The inventory is a pre-run snapshot. Do not regenerate it to clear a failed comparison.

```sh
python3.14 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements-r4.txt scipy==1.18.1 threadpoolctl==3.8.0
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 VECLIB_MAXIMUM_THREADS=1
export MPLCONFIGDIR="$PWD/exports/r10/mpl"
python -m experiments.r10.audit
python -m experiments.r10.data
python -m experiments.r10.detect
python -m experiments.r10.stats
python -m experiments.r10.finance
python -m experiments.r10.verify
python -m experiments.r10.leakage
```

Complete generation before detection. Detection waits for generation.json and skips completed timing files. Use a separate fresh checkout for a full rerun. Frozen cuts and per-user counts remain in exports/r10. Verify checks all prior exports, the baseline tree, 240 manifests' file entries and the first seed's regenerated CSVs and fitted decisions in scratch storage. It excludes timings. External archives must be downloaded under the source terms in [the appendix](methodology_appendix.md).

```sh
curl -fLsS https://archive.ics.uci.edu/static/public/321/electricityloaddiagrams20112014.zip -o exports/r10/power.zip
curl -fLsS https://www.kaggle.com/api/v1/datasets/download/mlg-ulb/creditcardfraud -o exports/r10/creditcardfraud.zip
curl -fLsS https://www.kaggle.com/api/v1/datasets/download/ealaxi/paysim1 -o exports/r10/paysim1.zip
shasum -a 256 exports/r10/*.zip
```

Compare to the three corresponding hashes in tables before processing. If versions differ, preserve the changed release separately. With both model digests available locally and Ollama running on its default loopback port, run the following commands. No automatic weight downloads are performed.

```sh
python -m experiments.r10.external power creditcardfraud paysim1
ollama list
python -m experiments.r10.coach
python -m experiments.r10.evaluate
python -m experiments.r10.report
python -m experiments.r10.claims
python -m pytest -q
ruff check .
ruff format --check .
cd paper/r10
tectonic --keep-logs finsight_ieee_manuscript.tex
pdfinfo finsight_ieee_manuscript.pdf
pdftoppm -scale-to 1200 -png finsight_ieee_manuscript.pdf ../../exports/r10/page
```

The report command reads CPU and RAM via sysctl on macOS. Run where those two hardware reads are available. Timings, hardware records and generated prose can vary. Regrading archived replies is independent of Ollama through tests/test_r10.py. Rebuild the paper alone with Tectonic from paper/r10, using the committed figures and bibliography. Check all page images and bibliography messages. The R9 TeX, PDF, tables and figures are untouched in the parent directory. No venue was assumed.

For historical studies start with the main README, documentation/R4.md, documentation/R5.md, documentation/integrated_research.md and documentation/R9_reproducibility.md. In particular run experiments.shared.data before R6, then the R6, R7 and R8 runners in order. Original generator commands belong in another checkout, since fresh exports would change the audit inventory.
