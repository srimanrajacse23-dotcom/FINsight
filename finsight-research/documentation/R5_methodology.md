# R5 · Design and mathematics

## Sampling and separation

Each seed (20270111, 20270112, 20270113) controls a fresh baseline and intervention plan via the existing named random streams. The three baseline sizes were 278,449, 278,387 and 278,216 transactions. To fit local disk constraints we used 50 users per profile per seed and disabled the 500,000-row minimum check for these smaller populations only. All behavioural distributions, intervention definitions, warm-up and chronological rules remain unchanged. Every generated test row is evaluated. Each population supplies three correlated prevalence arms. User labels restart across populations, so an ID alone cannot join populations.

January 2025 through April 2026 is the fit period, including three months of warm-up. May through August 2026 supplies validation. September through December 2026 is the test period. The R4 benchmark reuses its exact preprocessing, training MAD, Isolation Forest, 20,000-row calibration draw and [four tail signals](R4_methodology.md) with fixed weights (1,1,3,1) divided by six. Only the operating cut is relearned on each independent validation set.

For transfer, reuse the first seed's fitted forest, robust references, tail distributions, weights and global or profile cuts on the final seed at the same target rate. No last-seed labels, pooled statistics or user cuts are used in that fit. Local histories start from the target user's own previous events. This measures transfer with historical context, not zero-history or unseen-profile generalisation. The middle seed contributes a separate chronological replication.

## Day-close information boundary

The generator records dates only. Both transactions in an exact pair are visible at the close of the day. Neither row order nor any identifier resolves which came first. User keys isolate histories. Counterparty strings are compared only for equality. No group IDs, label fields, seed, related IDs, transaction or feature keys, partition indicators or user codes enter scoring. Fitting and history calculation receive only predictor values, observable events and grouping keys. CSV checks read truth independently. Calibration consumes validation outcomes after computing raw signals. The duplicate-specific threshold alone uses the validation duplicate indicator. The primary detector is binary.

Raw features are computed in a forward scan before calibration. Prior windows exclude the current day, with zeroes for inactive days. Same-day aggregates use the whole completed batch. The pipeline saves frozen settings before applying test decisions. Future dates cannot change a prior day's raw signals. Test events may inform subsequent dates for the same user. Pooled training and validation references never update from test data.

## Signals

Use log(1 + amount in paise) for robust deviations. For a historical set H define D(x,H) = |x − median(H)| / max(0.08, 1.4826 MAD(H)). The floor prevents constant bills giving infinite scores. Amount history uses the last 48 observations by user, category and direction with a minimum of five. Fall back to a training profile-category reference, then global category and finally pooled training data. A second signal uses the profile reference directly. Global amount is a standalone control. The category signal is the absolute log difference from the user's previous category mean, zero without history. The forest signal uses negative score_samples.

For daily counts, use the larger of the trailing 84-day and 30-day means as expected activity E. Positive excess is max(0,N−E)/√(1+E). For daily spend use positive log excess. Compare the current seven-day total with 7/30 of the preceding 30-day total. Divide positive excess by √(1+expected) for counts and 1+expected for expenditure. Frequency takes the maximum of daily excess, weekly excess and same-category day count minus one. Spending bursts use the larger daily or weekly excess on expense rows. The first five prior calendar days are required for these signals.

Merchant activity takes the maximum of daily sales count, sales value and refund excesses and |cash count − pN|/√(1+Np(1−p)), where p is historical cash share with one pseudocount per method. This captures channel concentration. The larger recent mean moderates rising seasonal volume. There is no explicit holiday model.

Recurring expenses require four prior matching records. Estimate period by the median date gap and dispersion by scaled gap MAD floored at one day. Skip nonpositive periods and dispersion above six days. Take the maximum of robust amount deviation and interval deviation beyond four days divided by dispersion. Record early and late indicators. Separately issue one overdue notice after a missed tolerance window until another payment appears. This calendar audit collapses same-date repeats and uses no future payment to estimate the due date. R3 supplies no missing-payment labels.

Duplicate candidates require same day, user, expense direction and amount. For each candidate add matching weights for amount, category, counterparty, method and recurrence (4,2,2,1,1), divide by ten, and retain the maximum. Multiply by 0.85 for recurring rows. A match supplies evidence rather than automatic proof of an error. Equal observations produce equal evidence. A legitimate source flagged beside a copy counts as a false match.

## Adaptive evidence and selection

For each signal j, map raw score s to eⱼ = −log((1 + count of validation scores ≥ s)/(1 + validation size)). These validation distributions are frozen for test. Zero-valued unavailable nonnegative signals map to zero. Nonfinite contributions are suppressed. This is supervised calibration on top of unsupervised reference fitting.

Compute pooled and profile-specific reliabilities rⱼ = max(0, average precision of signal j − validation positive fraction) in each relevant population. For profile p interpolate pooled and local reliabilities with α in {0, 0.5, 1}. Restrict to each ablation's allowed signals and normalize to sum one. If every reliability vanishes, distribute equally over available components. The score S = Σ wⱼ eⱼ is additive. Each saved contribution is wⱼ eⱼ. Choose α maximizing pooled validation F1 over distinct score cuts, retaining the first candidate on ties. No test evidence enters this procedure. Using one validation period for weighting and operating points can overfit sparse positives.

For each policy, maximize validation F1 including all ties, favoring stricter cuts. Require three local positives and at least one negative. Profile and user cuts default to global with insufficient support. The hierarchical cut interpolates profile and user cuts with user weight n/(n+250) for n validation transactions and otherwise uses the profile cut for sparse users. The primary adaptive policy uses profile thresholds. R4 uses one global threshold. Scores are compared with ≥. Ranking metrics use continuous unshifted scores, while confusion metrics use each row's assigned threshold.

For capacity b per thousand, let k = floor(nb/1000). Set a global threshold just above the (k+1)th largest validation score, excluding ties at that boundary. Apply this frozen cut to test. Drift can exceed capacity. The budget study compares the underlying scores with a common global policy.

## Evaluation

Use [R4 metric definitions](R4_methodology.md), including trapezoidal PR-AUC and step average precision. Anomaly-type comparisons report recall. No predicted type exists for a general false alert. Group recall counts interventions with at least one hit. For a precision proxy collapse true hits per intervention and count each false alarm as a singleton predicted group. This proxy depends on the counting convention. Real predicted incident boundaries are unavailable.

Resample users within profile 2,000 times with seed 20270114, paired across methods. Report marginal and paired percentile F1 intervals. Simultaneous intervals use the maximum absolute centered pairwise error within an arm at the 1−0.05/12 quantile to account for nine chronological and three transfer comparisons. This conservative tail estimate has limited resolution. Intervals condition on frozen fits. Across-seed variation uses sample SD of three estimates, averaging rates within each seed for profile and type summaries.
