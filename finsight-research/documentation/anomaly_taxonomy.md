# R3 anomaly taxonomy

A positive identifies an extra posting produced by the generator. The
source remains negative. The group ID is an evaluation key and must never
be a predictor. The charge and sale examples describe experiments, not
claims about actual fraud.

## Statistical reference

For an intervention in month m, use the same person's original R2 rows
strictly before m. This point-in-time reference cannot contain synthetic
R3 events, the current month's later transactions or another person's
data. Sampling is conditioned on the selected profile and the predeclared
calendar window. Use nearest-rank quantiles, selecting sorted observation
ceil(p × n), with ranks beginning at one. No normality assumption is needed.

The history requirement of three months provides three renewals for R2
monthly bills. Other category amounts use at least five observations by
default. These are minimum support conditions, not evidence of reliable
population estimates. For small samples, empirical quantiles are coarse.
The size and rarity settings are intervention design parameters. They are
not learned anomaly detector thresholds.

### Amount · individual transaction

Select a supported user category, then an original posting within it.
Personal draws from purchase categories. Business adds service and
customer receipts to its purchase candidates. Freelancer prioritizes project
receipts. Merchant targets cash or digital sales. If none of the preferred
categories has enough samples, use an eligible purchase category.

Let Q1 and Q3 be the lower and upper quartiles of the user's category
amounts in paise. Define S = max(Q3 − Q1, floor(Q3/5), 1). The IQR makes
the rule less sensitive to isolated large purchases. The 20% floor prevents
near-constant amounts from producing negligible changes. Draw j uniformly
from the integers 15 through 40, corresponding to 1.5–4.0 robust scales.
The high candidate is Q3 + ceil(j × S / 10). The low candidate is
max(1, floor(10 × Q1 / (10 + j))). Division produces positive shrinkage
even on a skewed distribution where an additive lower fence could be
negative. Choose either side with equal probability when Q1 exceeds one
paise. Otherwise use the upper rule. Add one paise on exact source equality.

### Frequency · category × user × calendar day

Draw six distinct reference purchases from one supported category, without
replacement, and replay their magnitudes on a single sampled date.
The six injected purchases alone must exceed the 95th percentile of that
user's earlier active-day counts for the category. The number of eligible
historical purchases must cover the block and the minimum category support.
Existing same-day activity is retained. Score the block as one incident
or its six additions as six rows, explicitly naming the denominator.

### Duplicate · source and copy pair

Choose a current-month R2 expense other than savings or refund. Insert a
second row on the same date with a distinct ID, preserving all observable
payment attributes. The exact original ID appears in related_transaction_id.
Only this copy is positive. No similarity rule labels pre-existing repeats.
The source is chosen offline among that month's observed payments. It
contributes no forward-looking feature. With daily precision alone two
copies can be indistinguishable. Pair-level retrieval is a useful companion
to row-level evaluation.

### Unusual category · individual expenditure

Compute the historical share of each supported purchase category among all
expenses except refunds and savings. Candidates have share at most 7.5%,
including categories never used by the person. Select a different purchase
category's expense at or above the pooled 75th percentile of the eligible
alternative amounts. Copy its value and method, replacing category and
synthetic counterparty consistently. This couples infrequent use with a
relatively substantial outlay without fabricating an out-of-domain class.
The share is a count ratio, not a rupee fraction.

### Merchant activity · seller × calendar day

Resample twelve distinct historical sale rows from that merchant, preserving
the corresponding tender types and prices, on one sampled date. Pool digital
and cash sales for the active-day p95 comparison. Twelve sales must exceed
this reference count. This represents a sales-volume stress event, not a
refund attack. Original refunds remain unchanged. Reserving this mechanism
for Merchant avoids presenting retail-specific activity in the other profiles.

### Recurring expense · individual additional charge

Choose a configured recurring bill category with at least three past
charges. Copy its payment attributes and apply the upper quartile fence
from the amount rule. Post it on a sampled calendar day with recurrence
preserved. The original regular bill remains due and unchanged. The new
payment can deviate in both date and size.

## Severity and feasibility

The moderate/high design tags have no clinical, credit or loss interpretation.

- Amount and recurring interventions are high when j is at least 30,
  analogous to a three-scale extreme fence. The remaining draws are moderate.
- Frequency and merchant groups are high at three or more times the prior
  active-day p95, otherwise moderate.
- A first-use rare category is high. Other rare reallocations are moderate.
- Duplicates are uniformly moderate because the mechanism adds one copy.

Exploratory eligibility checks on the fixed synthetic baseline exposed
insufficient support for four-row bursts and a stricter 5% rarity cutoff
in some scheduled windows. The published design uses six rows, a minimum
pool of six for those bursts and a 7.5% rarity ceiling. These choices were
checked for feasibility across the synthetic period. No model scores or
detection accuracy were used. This is a designed benchmark, not evidence
of prospective calibration on an independent population. Keep the final
test period sealed during subsequent model fitting and selection.

Observed counts depend on complete blocks. If a scheduled group cannot
satisfy its reference rules, generation fails. Altering the plan is a
separate experiment and should be reported. Ordinary R2 rows may be more
extreme than a constructed positive. They are kept as hard negatives.
