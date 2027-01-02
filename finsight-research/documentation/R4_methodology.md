# R4 · Experimental design

## Unit and chronology

The unit for scoring is one transaction at its recorded time. The R3 taxonomy defines a positive as an injected event. Ordinary generated events, including naturally unusual ones, remain negatives. Each arm reuses 1,394,062 baseline events from 1,000 users and injects a different set of interventions. Arms share users and histories. Never pool them as independent replications.

January 2025 through April 2026 supplies the unlabeled fit, including the first three months of historical warm-up. May through August 2026 supplies validation. September through December 2026 supplies the final test. There is no test balancing. R3 historical fields evolve as past payments become observable, including earlier events during evaluation. Detector parameters stay fixed. This tests future activity of known users. It does not measure generalization to new customers.

The loader validates labels for integrity in isolation. The model array has only the 20 R3 predictor columns. Feature keys, all identifiers, profiles, partition names, ordering indices, labels, injection fields, group references and severity never enter a detector. Only validation outcomes enter selection, after scoring each candidate. Training class counts are audited after scoring. Test outcomes enter reporting after selections are frozen and scores saved. Missing fields fail validation. R3's defined first-event gap sentinel is retained.

## Scores

All scores increase with unusualness. The statistical baselines pool training amounts in paise by category, with a global fallback for unseen categories. Each denominator has a one-paise floor to handle constant categories. Let x denote the current amount.

* **Z-score** uses |x − μ| / σ with population standard deviation. Tail probabilities from a normal distribution would be unreliable under skew and contamination. The score serves only as a ranking.
* **IQR** uses max(Q1 − x, x − Q3) / IQR − k with linear percentiles and k = 1.5. Zero corresponds to the conventional fences Q1 − k·IQR and Q3 + k·IQR when the floor is inactive. A learned cut t effectively replaces k with k + t. Changing k alone shifts all scores equally.
* **MAD** uses |x − median| / (1.4826 × median absolute deviation). The constant gives a Gaussian scale reference. The operating cut maximizes validation F1 like every other primary detector. Exact cuts are in the results tables.

The three ML estimators use one-hot encoding fitted on training categories, transaction types, payment methods and recurrence flags. Unknown levels map to zeros. Sixteen other features remain numeric. LOF and SVM use sign(x) log(1 + |x|) and training mean/SD normalization to reduce domination by monetary magnitudes. Forest splits use unscaled values. Preprocessing sees the full training partition even for sampled estimators. The ML score is negative scikit-learn score_samples.

* **Isolation Forest** uses 64 random trees, 256 observations per tree, all features available, automatic contamination and seed 20270104. Short isolation paths signal sparse regions. Contamination affects the library decision offset, which this ranking bypasses.
* **LOF** compares local reachability density to that of neighbors. Novelty mode scores only unseen validation and test records. Brute-force search considers 15 and 35 neighbors.
* **One-class SVM** learns a kernel support boundary with RBF similarity exp(−γ‖x−y‖²), ν = 0.025, and γ from scale or 0.01. The boundary is sensitive to the chosen representation and contamination.

LOF distance costs grow with reference size and kernel fitting can be quadratic or worse. Uniform training draws without replacement use seed 20270104, 4,096 for LOF and 8,192 for SVM. Each candidate of a method uses the same draw. Rare patterns can be missed. Class counts appear in the computational tables. The forest and statistical fits use the full training pool. Prediction batches for ML contain at most 4,096 rows. Working-memory and kernel cache settings of 128 MiB do not cap total process memory.

## Hybrid evidence

Combine MAD, forest, category deviation and frequency deviation in that order. With historical category count c and sum S, category deviation is |log(1+x) − log(1+S/c)| for c > 0, otherwise zero. For prior week count W and prior 30-day count M, set E = 7M/30. Frequency deviation is |W−E| / √(1+E·23/30). This approximates a stabilized binomial residual under uniform event timing. Weekly cycles can violate this assumption.

For each signal s, transform to −log((1 + number of training reference scores ≥ s)/(n+1)). This assigns comparable tail evidence, handles ties conservatively and limits extreme scores. The reference is a seeded uniform sample of 20,000 training records without replacement. The three draws contained 75, 197 and 395 positives respectively, counted retrospectively. The hybrid inherits full training fits. Its final score is the weighted sum divided by total weight. Compare equal weights with tripling one component at a time. This small grid tests whether emphasizing one signal helps without fitting an unrestricted combination. Correlated components make this a ranking, not a calibrated probability.

## Decisions and measures

Sort validation scores descending. At each distinct score t, include all ties with score ≥ t. Maximize Fβ = (1+β²)TP / (β²P + A), with P actual positives and A alerts. β = 1 is primary and β = 2 emphasizes recall. Ties favor the highest threshold then first candidate in grid order. Save both validation optima and the primary configuration before any test inference. The secondary test cut uses that same configuration.

Precision = TP/A, recall = TP/P, specificity = TN/(TN+FP). FPR and FNR complement specificity and recall. Accuracy is the fraction correct, balanced accuracy the mean of sensitivity and specificity. MCC divides TP·TN − FP·FN by √((TP+FP)(TP+FN)(TN+FP)(TN+FN)). Undefined count ratios default to zero. PR-AUC integrates precision against recall by trapezoids. Average precision weights step precision by recall increments and can differ with ties. ROC-AUC measures ranking across classes. Many negatives can make FPR appear small despite thousands of false alerts.

Profile tables apply the same global cut and macro F1 averages the four profile F1 values equally. Type recall uses actual positives of that type only. Binary outputs have no predicted type for assigning false alarms, so type precision and F1 are undefined. A group is caught if any member is flagged. The group fraction is detected members divided by size. Group recall weights interventions equally, unlike transaction recall.

## Uncertainty

For each arm, resample users with replacement within profile, preserving profile user counts and all events from each selected user. Reuse multiplicities across detectors. Recompute pooled F1 from weighted counts for 2,000 draws with seed 20270105. Marginal and paired 95% percentile intervals use the 2.5 and 97.5 percentiles. For each draw take the largest absolute centered F1 difference error among 21 pairs. Use its 1 − 0.05/3 quantile as a symmetric simultaneous half-width within each arm, with Bonferroni allocation across arms. Relative change divides by the right-hand method's F1 when positive. Comparisons are conditional on fitted models and these synthetic users. They omit model refitting, generator-seed uncertainty and shared calendar shocks. Profile and type comparisons are descriptive.
