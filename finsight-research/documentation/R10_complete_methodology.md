# From ledger to decision

Read alongside [the parameter inventory](R10_implementation_parameters.csv), the R4–R8 methodology files and the [R10 protocol](../paper/r10/reproduction_guide.md). The inventory flattens YAML and includes selected source constants. Source line references refer to the unchanged R9 tree. This document distinguishes historical searches from frozen comparisons.

## Ledger and timing

The R2 generator creates 24 calendar months starting January 2025. R3 introduces grouped events after three warm-up months. It rounds N times rate/(10000−rate) given N ordinary rows and a basis-point rate, allocates profile then type quotas, and rounds to whole blocks. Labels, group IDs and anomalous flags are evaluation fields. User IDs select history. Dates define temporal windows. Profile selects reference distributions. Amount is integer paise. Income and expense are distinct directions. There is no within-day arrival model.

R10 keeps the training cutoff at 1 May 2026. Fit transformations, reference medians, forest and training tails only on earlier observations. Use May–June labels for adaptive weights and monotone calibration. Use July–August for cut selection only. Freeze thresholds before September–December evaluation. Histories update with observed transactions after each completed day, including unusual rows. Day-close evidence can use other same-day rows. This is unsuitable for immediate authorization. R9 used May–August for both supervised stages. R10 halves the sample available to each stage. Sample size and populations also differ, so changes from R9 cannot be attributed to splitting alone.

## R4 frozen reference

In experiments/r4/models.py Statistical.fit, use the training median m by category and MAD = median |a−m| with pooled fallback. Score |a−m|/max(1,1.4826 MAD). Novelty fits 64 isolation trees, 256 samples, all features, automatic contamination, seed 20270104 and one worker. Use the 20 inputs in r4.yaml with one-hot category, direction, method and recurrence, unknown categories ignored. Larger negative score_samples means stronger novelty. Fitted training statistics never use truth labels.

Given historical category count c and total T, relative evidence is |log(1+a)−log(1+T/c)| or zero if c=0. For earlier seven- and thirty-day counts w and m, frequency is |w−7m/30|/sqrt(1+(7m/30)(23/30)). Fit.raw orders MAD, forest, relative, frequency. Uniform training sample without replacement up to 20,000 rows with seed 20270104. Transform each component at x to −log((1+count(reference ≥ x))/(n+1)). Frozen weights (1,1,3,1)/6. Original R4 explored five combinations plus z, IQR, LOF and one-class SVM in r4.yaml. The replay uses the frozen hybrid. Global cut by default and profile cuts as an explicit control.

## R5 context

For each user, category and direction store up to 48 prior log1p amounts. With at least five observations use median and 1.4826 MAD floored at .08. Fall back through training profile/category, global category, then global amount. Compute absolute standardized distances. Global and profile references require five observations per category. Days without activity enter rolling histories as zeros between active dates.

Daily features comprise count, expense sum, sale count, sale sum, refunds and cash sale count. Use up to 84 previous days, minimum five. Expected value is max(history mean, trailing 30-day mean). Positive excess is (observed−expected)+/sqrt(1+expected) for counts and positive log1p difference for amounts. With 30 days available, also compare current plus six previous days to 7/30 of previous 30 days. Divide excess by sqrt(1+expected) for count or 1+expected for spending. Take maxima, including same-category count minus one for frequency. Burst applies to expenses.

Duplicate comparison requires another same-day expense of identical amount. Maximize matched weight divided by ten across amount/category/party/method/recurrence weights 4/2/2/1/1. Multiply by .85 for recurring items. Recurring expenses require four prior recurring records of the same key. Compute median gap and scaled gap MAD floored at one day. Return zero for nonpositive period or spread above six days. Otherwise take max of standardized log amount and positive excess absolute timing error beyond four days divided by gap spread. Merchant signal takes max of sale-count, sale-value and refund excess and |cash−q sales|/sqrt(1+sales q(1−q)), q=(past cash+1)/(past sales+2). Missing evidence returns zero where gated.

Adaptive training transforms the calibration vectors by empirical tails. Reliability is max(average precision−positive fraction,0) per feature globally and per profile. Mix local fractions 0,.5,1, retain indices 0–6,8,9 and normalize weights. Select the mixture with best calibration F1. The internal search scores candidate cuts on calibration. Those cuts are discarded. Refit operating cuts on the separate threshold fold. Sort distinct scores descending, include ties, maximize 2TP/(2TP+FP+FN), favor the first maximum. Use the global cut when a profile has fewer than three positives or no negatives. Historical hierarchical thresholds shrink local cuts toward profile by n/(n+250). R10 never uses personalized cuts.

## R6 channel contract

Every row has a ten-component R5 vector z in the order user, profile, frequency, burst, cycle, duplicate, merchant, global, relative and forest. Channels are deterministic except the fitted forest. Use calibrated features without label inputs at prediction. Missing historical amounts use R5 fallback. Invalid nonfinite thresholds are rejected.

|Channel|Raw value|Context eligibility|
|---|---|---|
|Amount|max(user,profile)|All|
|Frequency|max(frequency,log1p(burst))|All|
|Duplicate|Weighted match|Expense|
|Recurring|Cycle deviation|Recurring expense|
|Merchant|Activity maximum|Merchant only|
|Category|log((1+prior count)/(1+category prior count))+relative|Category count below total|
|Forest|R4 forest score|All|

For each raw channel separately put 20 equally spaced levels from zero to maximum calibration log1p score. Take the index of the rightmost level no higher than the observation. In occupied bin j use (positive count + 12 times calibration prevalence)/(bin count + 12). Fit increasing isotonic regression by bin index with count weights, clipping extrapolations. This estimates evidence for any injection. Mask ineligible evidence to zero. S(x)=1−product(1−e_j(x)). Dependence and routing preclude a probability interpretation. A single profile cut applies to the fused result. Controls use identical input evidence with masked sum divided by seven, masked maximum or no mask and reselected profile cuts.

## R7 forecasts and R9 refinements

At each origin build direct training examples from every prefix length i≥4 with target i+h−1 observed (zero-based). Features are last observation, whole-prefix mean, trailing three mean and population SD. Divide features and outcome by max(10,000,mean absolute prefix), fit sklearn Ridge(alpha=1, intercept) pooled or per profile, multiply predictions by current scale, round to integer and floor nonnegative flows at zero. Net may be signed. Leads 1,3,6 use four final targets. Baselines include last, historical mean, three-month mean, annual seasonal and exponential smoothing initialized at first value with alpha .35. Original radius uses profile higher 90th percentile of one-step absolute residuals from indices 12–14 times sqrt(h). R9 rolling uses same-lead residuals from index 11+h strictly before min(origin,20), fallback to one-step if empty, rank min(n,ceil(.9(n+1))). See finance.widths for pooled and relative controls. Coverage is empirical.

R9 amount escalation averages validation-tail transforms of user, category-relative and category MAD evidence. Let b maximize amount-specific F1 on threshold data and c be the R6 cut. Alert when max(S−c,(T−b)/max(1,|b|)) ≥ 0. Extra validation types give this control additional supervision. R10 learns its reference tails on calibration. The R9 retailer transfer, preprocessing and checksums are documented in R9_reproducibility.md.

For six-month income I>0, monthly outflow less savings d and income i, use one minus each of sum(d), sum(max(d−I/6,0)), max(d), debt sum, recurring sum and range(i), all divided by I before subtraction. Clip components to [0,1]. Add min(1,savings/(.1I)) if savings were observed before intervention. Exclude missing component and renormalize. Multiply the weighted average by 100. Equal weights are primary. Pooled and profile variants weight by inverse (.1 + historical component SD) in months 11–16. Sensitivity uses inverse (.1 + distance to own mean). Missing income history with nonpositive total raises an error. No survey outcomes enter the score.

## R8 through R10 decision support

R8 uses a dated ledger snapshot, category totals, recent budget, health, ranked alerts and forecasts. Outflow includes savings. Net = income−outflow. Remaining = budget−outflow. Utilisation and savings rates use basis points. First alert supplies the primary explanation. Offers sort descending by urgency + min(1,abs(impact)/max(income,1)) + .5 when health below 60 and topic is pressure or budget. Read experiments/r8/coach.py for tie order and simulation arithmetic. The exact R8 local.prompt serializes month, income, categories, saving and budget into a four-integer JSON task with strict key checks. R9 prompt text and returned values are in paper/tables/prompts.csv. R9 reference is September net in paise with period and direction checks. The R9 scenario experiment perturbs current income, cost, saving or projection by controlled shocks, including a 25% income scale. Priority requires the expected family and exact impact.

R10 changes the target explicitly to dominant pressure family and reports exact cause separately. See paper/r10/methodology_appendix.md for the stress specification, independent language tasks, external series and statistical definitions. Do not compare the two priority percentages as a performance trend.
