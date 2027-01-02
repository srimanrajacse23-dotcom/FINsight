# FINsight evidence register

Read with [the replication protocol](../documentation/R9_reproducibility.md). Paths below refer to tables/ and to the named experiment under experiments/r9. A cell is one seed and injection rate. CIs are 95% unless identified as descriptive. A dash indicates no defensible interval was estimated for that claim. All results apply to these experiments.

|Claim|Experiment and dataset|Metric and interval|Evidence and limitations|
|---|---|---|---|
|Five fresh cohorts, 15 arms|data, R2/R3 settings|2,116,889 rows, 383,761 test, exact counts|datasets.csv and environment.json. Shared bases prevent treating arms as independent.|
|Context exceeds adaptive|detection, all arms|F1 higher in 15/15, 11 adjusted intervals above zero. At 1% R6 .502 [.461,.542] descriptive|contrasts.csv and seed_intervals.csv, R6_methodology.md. Tuning resources differ.|
|Prevalence matters|detection, matched seeds|R6 F1 .460 [.420,.501] to .573 [.545,.598], descriptive|detection.csv and seed_intervals.csv. Rate changes both frequency and realized interventions.|
|Amounts remain difficult|detection, all arms|R6 .172 to R9 .426 amount recall, overall F1 lower in 15/15, five adjusted intervals below zero|types.csv and contrasts.csv. No CI on type recall. Additional validation labels help target the rule.|
|Different operating burdens|detection, 1% arm|R6 profile F1 .461–.539, duplicate recall .951, FPR .00695 overall, descriptive|profiles.csv and types.csv. Synthetic mix and conditional thresholds.|
|Dropping amounts raises aggregate F1|detection, all arms|.545 versus .512, amount recall falls to .075, descriptive|detection.csv and types.csv. Exploratory ablation with reselected thresholds.|
|Intervals narrow at long lead|finance, 500 histories|Six-month expense coverage .8935 [.8795,.9065], MAE INR 29,970 [28,359,31,596]|forecast.csv and forecast_profile.csv, R7_methodology.md. Rolling six-month coverage .876 freelancer, .888 merchant, .906 business, .904 personal. Fixed fits and overlapping targets.|
|Forecast ordering can change|external, Online Retail II|Seasonal MAE GBP 61,462 versus ridge 284,029, CI —|external.csv and prior documentation/R7_results.md. Four distinct targets. Seasonal values repeat across leads. Single refitted merchant series.|
|Scenario reversals reduced|finance, one six-month window per user|Emergency mean change −.979 [−1.006,−.954], steady income +2.046 [1.977,2.113]|health.csv and health_profile.csv. Zero opposite changes observed under equal weighting. Scores can saturate and lack outcome labels.|
|Integrated relevance rises|finance, 4,500 scenarios|.762 [.743,.780], paired gain .089 [.086,.093], priority .125 [.119,.132]|recommend.csv, recommend_profile.csv and statistics.aggregate. Rule-based proxies reflect designed shocks.|
|Language output can lose supplied information|language, four September records|40 outputs, 4B grounded 4/4 net and 3/4 complete, CI —|language.csv, prompts.csv and models.json. Repeated prompts, literal checks, no independent human grading.|
|Recorded costs|figures.local, serial runs|390.54 s summed, peak detection RSS 419.83 MiB, CI —|timings.json and language.csv. Single host, server memory excluded.|

## Interpreting the evidence

The amount channel remains active in contextual fusion. Shrinkage toward profile history and isotonic pooling can compress individual extremes. Raw versus calibrated standalone recall changes only from .131 to .141. Global rather than profile cuts reduce contextual amount recall to .060. These comparisons implicate the operating threshold and competition with high-precision repeated events. They cannot isolate the causal effect of shrinkage. Standalone MAD and IQR recover .289 and .309. Three-tail evidence with a general cut recovers .590 versus .393 with an amount-specific F1 cut. Optimizing F1 trades recall for precision. The escalation preserves existing hits but adds ordinary high-value transactions to the review queue.

The post-analysis amount.csv controls use a per-user training 99th percentile multiplier or a 64-tree isolation forest on log magnitude, absolute deviation from prior mean and log contrast to prior median. Both use validation F1 against all anomaly types. Mean amount recall is .119 and .223 respectively, with overall F1 .074 and .057. These controls were added after inspecting the main results. No primary decision was retuned.

Pressure cases use September activity and a six-month reference including that month. They test responses to explicit changes, not prospective predictions. A future shock directly changes a projected value. Relevance groups related labels, specificity requires the exact label, actionable requires a positive quantified change and a non-stable cue, and priority requires correct family and exact impact. Profile compatibility only excludes conflicting special actions. The policy emits one cue. It does not evaluate ranking among simultaneous recommendations, duplicate suppression across days or human usefulness.

In prompts.csv decode the response field as JSON after reading CSV to restore original whitespace. Extra-number flags can mark repeated inputs, and reason keywords cannot judge explanation quality. Both tool and grounded modes receive computed net. Neither establishes arithmetic reasoning. Retain deterministic arithmetic and verify any generated claims before display.

Mean arm times in seconds were 1.96 load, .52 fit, 1.49 features, .59 calibration and .11 inference. Within feature work the R4 scoring timer was .20 and contextual work 1.28. These are shared pipeline stages. Independent end-to-end per-model speedups cannot be inferred. Per-seed health and recommendation times were 1.22 and .041 seconds.

No similarity percentage was measured. Before submission, confirm authorship, venue rules, applicable disclosure requirements and independent review of the synthetic design.
