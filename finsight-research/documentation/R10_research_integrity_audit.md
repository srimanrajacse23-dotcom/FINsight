# Baseline integrity and reproduction matrix

Baseline 38aa285. The audit reads tracked files, inventories definitions and headings in paper/r10/tables/baseline.csv and fingerprints all existing exports with CSV headers in exports/r10/history.csv. This is a programmatic inventory with targeted implementation and output review. It cannot certify every statement in historical prose. No historical study was rerun in place.

|Study and objective|Inputs and implementation|Command after upstream generation (python -m)|Evidence and reproducibility|
|---|---|---|---|
|R4 novelty comparison|R2 seed 20270102, R3 20270103, three rates, config/r4.yaml, seven models|experiments.r4.data_loader then experiments.r4.runner --reuse-verified --run primary|r4_results/primary, reconstructible given original generator and cache|
|R5 context and ablation|20270111–13 × three rates, r5.yaml|experiments.r5.datasets then experiments.r5.runner|r5_results/study, reconstructible|
|R6 specialist routing|20270121–23, 100 bp, r6.yaml|experiments.r6.runner|r6_results/study, integrated ledger dependency|
|R7 cash flow and health|integrated populations, r7.yaml|experiments.r7.runner|r7_results/final, deterministic with same ledger|
|R8 retrieval and advice|integrated, month index 20, r8.yaml|experiments.r8.runner|r8_results/study, local response bytes conditional on runtime|
|R9 replication and transfer|20270131–35, three rates, r9.yaml|follow R9_reproducibility.md in fresh checkout|r9_results and paper/tables, stochastic prose and timings excluded from byte replay|

Cross-reference R10_complete_methodology.md and R10_implementation_parameters.csv for feature definitions, model settings, thresholds and seeds. Original runs use Jan 2025–Apr 2026 fit, May–Aug validation and Sep–Dec test for detection. R7–9 financial origins vary by lead. R4–6 and R9 report precision, recall, F1, PR area and false positives with resampling. R7 uses forecast errors and stress changes, R8 deterministic agreement and advice checks. See each R*_methodology.md and the R9 protocol for run-specific estimands. R9 versions are in paper/tables/environment.json. Exact historical machine states for earlier runs are undocumented where manifests omit them.

Critical for confirmatory inference — reused validation labels in R9 and prior inspection of its tests. Freeze a new four-stage comparison on unseen seeds. High — intervention-template dependence, unmatched feature access, no wellbeing labels, small language cohort. Moderate — profile pooling ambiguity resolved in R10_numerical_audit.md, limited seeds and dependence between arms. Low — machine-sensitive timing and font differences. No claim of clean-room replication of every historical experiment.
