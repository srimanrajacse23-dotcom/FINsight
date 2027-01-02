# R3 data dictionary

Each scenario is self-contained under exports/r3_anomaly/RUN/bp_RATE.
RATE is in basis points. UTF-8 CSV files use a single header and LF endings.
Amounts are positive integer paise. The three CSVs have identical row order
and cardinality. The grouping order is user, cash date, stable ties.
Use keys rather than position to join data.

## transactions.csv

| Field | Meaning |
|---|---|
| transaction_id | Unique within this scenario. R2 identifiers survive. New ordinals continue the user-month sequence. |
| user_id, profile | Original synthetic person and workspace. Use for grouping and stratification. |
| transaction_date | ISO calendar date of the financial movement. There is no time of day. |
| amount_paise | Positive magnitude in INR hundredths. |
| transaction_type | income or expense. Refunds remain explicit R2 expenses. |
| category, merchant_id | Valid profile category and synthetic counterparty. |
| payment_method | cash or digital. |
| is_recurring | R2 recurring-payment indicator, true or false. |
| fictional | Always true. |
| partition | training, validation or testing from R2 date boundaries. |

This is a projection. The R2 reserved anomaly flag, event ID and detailed
subcategory are removed, avoiding inconsistent event joins or exposure of
simulation regimes and contract details. Use the unchanged R2 record by ID
for provenance. Never treat the original R2 summaries as enriched totals.

## anomaly_labels.csv

| Field | Meaning |
|---|---|
| transaction_id | One-to-one transaction join. |
| is_anomaly | 0 for every R2 row and 1 for every addition. |
| anomaly_type | none, amount, frequency, duplicate, unusual_category, merchant_activity or recurring. |
| anomaly_severity | none, moderate or high. |
| injection_method | none, lower_tail, upper_fence, category_burst, exact_copy, rare_reallocation or sales_surge. |
| related_transaction_id | Original R2 source ID for each derivative, including each burst member. |
| user_id, profile | Same synthetic person and profile as the transaction. |
| injection_seed | Master R3 seed for positives. |
| group_id | User-month-type intervention ID. Multiple positives can form one group. |
| feature_key | Opaque join key for the matching feature record. |

Non-applicable metadata uses the literal string none, not an empty field.
Never merge truth fields into predictors. Prefix IDs with the run and rate
when keeping multiple scenarios in one catalogue.

## features.csv

**Drop feature_key before fitting.** This join-only field is the first 32
hex characters of SHA-256 over the transaction ID. ID structure, row order,
truth, group, seed, source, user, counterparty and partition are excluded from
the 20 candidate predictors. All historical windows use the same user only.
For cash date d, include records dated strictly before d. Never use the
ordering of rows within the same day to simulate nonexistent event times.

| Field or family | Calculation |
|---|---|
| amount_paise, category, transaction_type, payment_method, is_recurring | Values observable on the current payment. |
| weekday, month_day, weekend | Monday = 0 through Sunday = 6, day 1–31, weekend 0/1. |
| prior_count | Number n of all earlier movements, including previous additions. |
| prior_mean_paise | Floor of S/n, S the sum of prior magnitudes. |
| prior_median_paise | Central prior magnitude or floored mean of the middle two. |
| prior_sd_paise | Floor of population SD using integer square root of n × sum of squares − S², divided by n. |
| category_prior_count, category_prior_total_paise | Prior count and total magnitude in the current category. |
| previous_gap_days | Days since last earlier active calendar day. Cold start uses −1. |
| previous_day_count, previous_7d_count, previous_30d_count | Counts in [d−k,d) for k = 1, 7 and 30 calendar days. |
| previous_30d_expense_paise | Gross earlier 30-day outflows including the R2 savings and refund conventions. |
| amount_minus_mean_paise | Current amount less the floored prior mean. Signed. |

Empty histories give zero counts, sums, mean, median, SD and deviation.
Use prior_count to distinguish absent history from actual zero dispersion.
Do not interpret previous_day_count as a rolling 24-hour timestamp metric.
Day-level surges and duplicate pairs may require an end-of-day detection
task. Current-row features deliberately omit full same-day activity.

## Audit artefacts

- profiles.json gives each profile's total, positives, observed proportion
  and six-way positive counts. A profile with zero rows has null prevalence.
- types.json reports positive **rows** by intervention. Divide burst rows by
  the corresponding block size for incident counts.
- partitions.json reports negative and positive counts by chronological set.
- integrity.json consolidates these figures with baseline coverage, groups,
  achieved prevalence, target basis points and status after replay.
- config.yaml freezes the single-rate design. manifest.json adds the seed,
  R2 digests and version, actual counts, chronological intervals, block
  sizes, UTC generation timestamp and output SHA-256 hashes.
