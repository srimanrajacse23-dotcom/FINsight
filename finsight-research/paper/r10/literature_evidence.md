# Literature and dataset evidence matrix

Citation keys map to [the full bibliographic records](references.bib). The final column states where transfer stops. Dataset names link to their provider records in the appendix. Bibliographic records and published abstracts support this targeted review. It is not a systematic review. We leave identifiers absent when publication records do not supply one.

|Topic and key|Source|Method or observation|Use in FINsight|Limit|
|---|---|---|---|---|
|Anomaly definitions, survey|Chandola et al. 2009|Taxonomy distinguishes contextual and collective anomalies|Group recovery and user baselines|Survey gives no operating threshold|
|Synthetic transfer, pay|[PaySim simulator, EMSS 2016](https://www.msc-les.org/proceedings/emss/emss2016/emss2016_249.html) and Lopez-Rojas dataset|Simulates mobile transfers from observed aggregate behavior|External simulation with fraud labels|Different simulator, synthetic outcomes|
|Robust statistics, robust|Leys et al. 2013|Median absolute deviation limits dependence on extreme values|Amount scale|No guarantee of useful alert precision|
|Novelty, forest|Liu, Ting and Zhou 2008|Tree partitioning isolates unusual observations|Multivariate and amount-only controls|Can isolate valid extremes|
|Imbalance, pr|Saito and Rehmsmeier 2015|PR representation exposes performance at low positive prevalence|Measure precision and AP with review burden|PR changes with prevalence|
|Regularization, ridge|Hoerl and Kennard 1970|Shrinkage trades bias against variance|Lag regression with correlated columns|Penalty remains fixed|
|Forecast assessment, forecast|Hyndman and Koehler 2006|Scaled errors aid cross-series comparison|Annual MASE alongside MAE|Denominator requires history|
|Uncertainty, score|Gneiting and Raftery 2007|Scoring rules penalize uninformative forecasts|Width plus miss cost|A good mean score need not imply conditional coverage|
|Sequential uncertainty, xu|[Xu and Xie 2023](https://proceedings.mlr.press/v202/xu23r.html)|Sequential methods estimate changing residual quantiles|Motivates origin-safe calibration|We use simpler empirical residuals|
|Wellbeing, health|Netemeyer et al. 2018|Studies perceived wellbeing and antecedents|Separates subjective outcomes and ledger indicators|No transaction linkage|
|Survey, cfpb|[CFPB National Financial Well-Being Survey](https://www.consumerfinance.gov/data-research/financial-well-being-survey-data/)|Ten-item measure and related survey variables|Potential independent instrument|No matched accounts|
|Recommendations, recs|FinRec 2022 workshop|Frames financial personalization problems|Evaluate priorities separately|Workshop scope provides no empirical benchmark|
|Financial QA, finqa|[Chen et al. 2021](https://aclanthology.org/2021.emnlp-main.300/)|Numerical reasoning on financial reports|Separate calculated from verbalized results|Ledger templates are much simpler|
|Grounding, pal|[Gao et al. 2023](https://proceedings.mlr.press/v202/gao23f.html)|Delegate calculation to program execution|Supply verified values in B|The model does not execute code here|
|Human review, human|[van der Lee et al. 2019](https://aclanthology.org/W19-8643/)|Reviews variation in generation assessment|Motivates blinded criteria|Automated proxies remain incomplete|
|Financial transfer, card|ULB card dataset|Elapsed time and labelled card fraud|Chronological amount controls|No personal ledger|
|Retail, uci|Chen 2012|Single merchant sales history|Historical transfer motivation|No multi-merchant evidence|
|Consumption, power|Trindade 2015|Metered client panel|Test multiple time series|Shared shocks and different units|
