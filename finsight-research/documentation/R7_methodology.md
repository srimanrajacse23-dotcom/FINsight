# R7 · Rolling origins and diagnostics

Aggregate calendar months by user. Targets are income, gross expense including explicit savings, income minus gross expense, recurring expenses excluding savings, savings and individual outflow categories. Eligibility for category and savings forecasts requires four positive months by March 2026. Missing activity for a category means zero in the complete generated ledger. Missing or nonfinite time-series observations are not imputed. The score requires at least two months and positive total income.

## Prediction

Evaluate target months 20–23 (September–December 2026) at leads 1, 3 and 6. A target t at lead h can use only months 0 through t−h. Refit at each origin, including earlier observed test months when available. These are point targets, not cumulative horizons. Hyperparameters stay fixed. Each dense series supplies 400 user-month forecasts per seed and lead per model, 1,200 across seeds. Explicit savings supplies 300 across seeds per lead.

Naive repeats the last value. Mean uses all available history. Moving averages use three months. Exponential smoothing updates L = 0.35 x + 0.65 Lprevious starting with the first value. Seasonal repeats the value twelve months before the target.

Direct ridge regression minimizes squared residuals plus the squared slope norm (penalty 1). Each training example uses a prefix of at least four months with target already available at the origin. Inputs are last value, mean, trailing three-month mean and population SD. Divide inputs and target by the prefix mean absolute level floored at INR 100. Restore the current user's scale, clip nonnegative targets at zero and round to paise. Compare pooling all eligible users against fitting each profile separately. No IDs enter the regression.

Prediction radii use the upper empirical 90th percentile of absolute one-step errors for months 12–14 pooled within each eligible profile, field and model. Multiply by √h, round upward and center on the point forecast. These historical calibration errors end before even the earliest six-month test origin. Square-root scaling is a heuristic. Bands are symmetric and may include infeasible negative values. Evaluate actual coverage and mean full width.

## Metrics

With error e = prediction − actual, MAE averages |e|, RMSE is the root mean square, and signed bias averages e. MAPE excludes absolute actuals below INR 100 and reports the denominator count. sMAPE averages 2|e|/(|actual|+|prediction|), with double zero contributing zero. WAPE divides total absolute error by total absolute actuals. Skill is 1 − MAE/model-naive MAE where the denominator is nonzero. For profile ridge minus naive, average error differences over each user's four targets and resample users 2,000 times within each seed. Percentile intervals are descriptive and unadjusted. Seed-level errors and profile strata remain separate.

## Health index

Use six trailing months. Let I be income, E total outflows, S recorded saving, C = E−S, L loan repayments and R recurring outflows excluding savings. Components are bounded to [0,1].

|Indicator|Definition|
|---|---|
|Margin|clip(1 − ΣC/ΣI)|
|Positive months|fraction with I ≥ E|
|Savings|mean clip(S / max(1 paise, 0.10 I)) when saving is observed|
|Control|1 / (1 + SD(C)/max(1 paise, mean C))|
|Debt|clip(1 − ΣL/ΣI)|
|Recurring|clip(1 − ΣR/ΣI)|
|Stability|1 / (1 + SD(I)/mean I)|

Multiply the available-component mean by 100. Equal weights give each dimension the same maximum influence without fitting to an absent outcome. Drop and renormalize a component when unavailable. A missing savings series is ambiguous. Recorded loans can also count as recurring burdens. No debt record means zero observed repayment, not proof of debt freedom. Scores across profiles use different available dimensions and should be compared cautiously.

Scenario tests add 20% of mean income to income or debt, increase nonsavings expenditure by 20%, halve designated savings while holding total outflow fixed, add a one-time shock or three repeated excesses, flatten income, reduce nonloan recurring expenses by 20%, or shift income from a low month to a high month. Recompute scores with each component removed. Overruns proxy extra expenditure because the study has no contractual budgets.
