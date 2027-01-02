# R6 · Measured results

Mean F1 rose from 0.33503 for R5 to 0.53528 for context routing. Recall rose from 0.35549 to 0.63300. FPR changed from 0.00750 to 0.00730. All four profiles gained mean F1. Only one of three simultaneous R6–R5 intervals excluded zero. Context routing had lower PR-AUC than the unweighted all-specialist mean despite better F1. No method dominates every objective.

Frequency recall increased from 3.86% to 52.47%. Amount recall fell from 29.77% to 16.97%. Removing the amount channel increased F1 to 0.57541 but lowered PR-AUC to 0.39889. Removing duplicates reduced F1 to 0.45244. The primary model was kept unchanged.

The specialist correctly matched all 155 injected pairs with no false pairs. Both members were flagged, giving 155 true and 155 false transaction alerts. The source and copy cannot be ordered by date. The synthetic matching result does not imply perfect duplicate detection in real payments. The complete fusion model has a different cut and recall.

Tables use equal seed means. Fixed recall uses expected tie allocation. Frozen recall uses validation cuts. Profile comparisons are descriptive.

## Equal-seed means

|model|precision|recall|f1|f2|pr_auc|roc_auc|mcc|fpr|group_recall|
|---|---|---|---|---|---|---|---|---|---|
|amount|0.28373|0.25347|0.25915|0.25374|0.19030|0.73689|0.25693|0.00671|0.32094|
|frequency|0.06312|0.24044|0.09992|0.15376|0.14436|0.61541|0.10626|0.03610|0.04594|
|duplicate|0.50000|0.20512|0.29061|0.23246|0.35146|0.60154|0.31593|0.00205|0.26041|
|recurring|0.55970|0.19936|0.29306|0.22853|0.35752|0.60021|0.32968|0.00156|0.25285|
|merchant|0.67772|0.07945|0.14157|0.09635|0.29375|0.55416|0.22844|0.00036|0.00852|
|category|0.09344|0.19927|0.11268|0.14579|0.09507|0.75317|0.11455|0.02461|0.25779|
|forest|0.01399|0.19371|0.02506|0.04970|0.02135|0.55126|0.01676|0.13157|0.22031|
|all_mean|0.41164|0.59723|0.46834|0.53004|0.48569|0.96501|0.47922|0.01061|0.59766|
|weighted|0.42010|0.59121|0.46524|0.52030|0.44721|0.96585|0.47756|0.01137|0.58701|
|escalation|0.47529|0.52147|0.49724|0.51148|0.41088|0.95718|0.49253|0.00580|0.53288|
|all|0.40780|0.59723|0.46624|0.52911|0.47444|0.96483|0.47717|0.01071|0.59766|
|profile|0.48467|0.54977|0.51506|0.53530|0.43659|0.87004|0.51099|0.00585|0.58836|
|context|0.46687|0.63300|0.53528|0.58918|0.46850|0.95596|0.53730|0.00730|0.62201|
|omit_amount|0.55217|0.60541|0.57541|0.59241|0.39889|0.92810|0.57264|0.00507|0.57572|
|omit_frequency|0.49841|0.52024|0.50822|0.51513|0.45161|0.91157|0.50375|0.00525|0.56914|
|omit_duplicate|0.43221|0.48436|0.45244|0.46997|0.33250|0.84413|0.44965|0.00646|0.41175|
|omit_recurring|0.51134|0.64163|0.56805|0.60968|0.40707|0.95760|0.56751|0.00614|0.63345|
|omit_merchant|0.45593|0.57740|0.50741|0.54653|0.45596|0.95604|0.50656|0.00697|0.61696|
|omit_category|0.48088|0.61246|0.53735|0.57958|0.44668|0.89732|0.53688|0.00663|0.57305|
|omit_forest|0.47379|0.64413|0.54411|0.59934|0.46558|0.95489|0.54632|0.00721|0.63697|
|r4|0.09617|0.15697|0.11250|0.13208|0.04408|0.68707|0.10818|0.01515|0.19679|
|r5|0.32283|0.35549|0.33503|0.34621|0.22943|0.86381|0.33019|0.00750|0.37816|

## profile · f1

|profile|r4|r5|context|
|---|---|---|---|
|personal|0.13676|0.30628|0.48229|
|business|0.11545|0.35890|0.54510|
|freelancer|0.24232|0.38409|0.53543|
|merchant|0.03494|0.33375|0.59193|

## kind · recall

|kind|r4|r5|context|
|---|---|---|---|
|amount|0.50970|0.29773|0.16965|
|frequency|0.02006|0.03858|0.52469|
|duplicate|0.01857|0.07939|0.99405|
|unusual_category|0.13732|0.12454|0.24928|
|merchant_activity|0.00926|0.55556|0.83333|
|recurring|0.00000|0.91611|0.99435|

## Paired F1 contrasts

|seed|r4|r5|context|R6 minus R5|lower|upper|
|---|---|---|---|---|---|---|
|20270121|0.11070|0.35714|0.57854|0.22140|-0.02068|0.46347|
|20270122|0.13387|0.29759|0.52319|0.22560|0.02148|0.42972|
|20270123|0.09293|0.35036|0.50412|0.15375|-0.10438|0.41188|

## Validation cuts versus exact retrospective workload

|target|model|mean alerts|frozen recall|mean fixed count|fixed recall|
|---|---|---|---|---|---|
|5|r4|155.00000|0.08441|126.66667|0.07266|
|5|r5|186.00000|0.25420|126.66667|0.20911|
|5|context|144.00000|0.36470|126.66667|0.33224|
|10|r4|279.66667|0.12250|254.00000|0.11354|
|10|r5|346.00000|0.32459|254.00000|0.28741|
|10|context|311.00000|0.54212|254.00000|0.50847|
|20|r4|563.66667|0.18082|508.33333|0.17692|
|20|r5|709.66667|0.40916|508.33333|0.37519|
|20|context|608.00000|0.65241|508.33333|0.61228|
|50|r4|1377.00000|0.25768|1272.33333|0.25129|
|50|r5|1586.33333|0.53345|1272.33333|0.50352|
|50|context|1645.66667|0.79060|1272.33333|0.72975|
