# R6 · Model and evaluation

January 2025–April 2026 supplies unlabeled fits. May–August 2026 supplies calibration and decision cuts. September–December 2026 supplies 76,356 final transactions. Earlier user activity is observable. Pooled estimates remain frozen. The [R4 formula](R4_methodology.md) uses fixed weights (1,1,3,1) and the [R5 comparator](R5_methodology.md) retains its validation reliability mixing and profile thresholds. No historical test rows are reused.

## Signals in column order

1. Amount takes the maximum user and profile robust log-amount deviations. R5 uses 48 category-direction observations, at least five, and a 0.08 scale floor.
2. Frequency takes the greater of the R5 day/week/category burst statistic and log(1 + outflow burst). The 30-day and 84-day histories include inactive days.
3. Duplicate uses same-user, same-day, equal-amount expense candidates. Compare amount, category, counterparty, payment method and recurring flag with weights 4,2,2,1,1. Discount recurring similarity by 15%. A separate duplicate-specific validation F1 cut applies to raw candidate similarity. Unordered pairs are compared with related IDs only after decisions. Transaction evaluation scores both members.
4. Recurrence combines amount deviations and robust gap errors after four cycles. Timing tolerance is four days. There is no omitted-payment label.
5. Merchant uses R5 sales volume, value, refunds and cash-share residuals. The larger of recent and longer activity means moderates trends, without a dedicated seasonal fit.
6. Category adds log((1 + previous count)/(1 + category count)) to absolute historical log-amount deviation.
7. Forest uses the original negative Isolation Forest score_samples on the R3 predictors.

## Calibration, routing and aggregation

Divide log(1 + raw signal) into 20 levels up to the validation maximum. In each occupied level shrink positive fraction toward validation prevalence π with (positives + 12π)/(count + 12). Fit increasing isotonic regression weighted by count and clip outside its domain. This maps scores to empirical validation evidence. In-sample calibration and correlated signals make a probability-of-fraud interpretation unjustified.

Compare mean, double-weighted amount mean, maximum escalation and the bounded union score 1 − ∏(1 − eⱼ) over active evidence. All routes evaluate every specialist for comparison. Masks control contributions. Profile routing limits frequency and merchant activity to merchants. Context routing permits frequency for all, restricts merchant activity to merchants, duplicate to expenses, recurrence to recurring expenses, and category evidence to histories containing another category. The primary context model uses profile cuts. The profile arm also uses profile cuts. The all arm uses one cut, so route and calibration differences are partially confounded. Each omission recalibrates profile cuts with that signal removed.

Maximize validation F1 at distinct scores, falling back to global cuts for sparse profiles. Ranking metrics use unshifted scores. Actual workloads use global cuts fixed on validation. The equal-capacity comparison ranks the completed test batch at floor(n × budget / 1000) slots, taking expected hits under uniform ties. It is retrospective and never feeds the operational decisions.

Confidence intervals resample users within profiles with replacement 2,000 times per seed, preserving paired predictions. For simultaneous F1 contrasts use maximum absolute centered contrast error within seed and allocate 0.05 across three seeds. Uncertainty excludes refitting and new generator draws. See [R4 definitions](R4_methodology.md) for metrics, group detection and tie conventions.
