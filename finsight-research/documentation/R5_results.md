# R5 · Held-out synthetic results

The full adaptive detector averaged 0.35564 F1 across nine chronological arms versus 0.12483 for the original hybrid fitted on the same fresh populations. The difference was positive in every arm. Five of nine simultaneous intervals excluded zero. This is a comparison of two complete procedures, including different decision times and calibration strategies.

The three seeds produced 2,534,851 rows across nine correlated scenarios. All 458,452 test rows were scored. R5 found 2,031 of 5,782 injected rows with 3,297 false alarms. R4 found 802 with 4,813 false alarms. R5 missed 3,751 rows and 2,693 of 4,401 intervention groups. R4 missed 3,599 groups. Transfer reuses the last population's test events and is excluded from these counts.

## Research questions

1. **Individual history.** Within-category user amounts achieved 0.27082 F1 versus 0.13111 for pooled amounts, with the same global threshold policy. Both are robust log-amount controls.
2. **Calibration.** Profile cuts raised mean F1 from 0.33480 to 0.35564 relative to one global cut. Mean within-arm profile range changed only from 0.17660 to 0.17499. User cuts reduced the range but more than doubled FPR. R5 improved all four mean profile F1 values relative to R4, while Personal and Freelancer FPR rose.
3. **Behaviour.** Recurring recall increased to 92.53% and merchant activity to 70.09%. Amount recall fell from 42.97% to 26.87%. The temporal specialist recovered 65.69% of frequency rows versus just 4.46% in the complete detector. The separate duplicate specialist found 1,097 copies with 1,103 false matches. The integrated detector found only 4.62% on average. Specialists and the final score answer different questions. No overdue notices occurred, and R3 does not simulate omitted bills.
4. **Overall comparison.** The complete model increased mean F1, PR-AUC and MCC and reduced mean FPR at every prevalence. Its mean precision remained below 44% at every target. Most injected events went undetected.
5. **Stability.** Transfer from 20270111 to 20270113 preserved the direction of the F1 advantage. This is one transfer direction. The shared calibration fraction α was 0.5 in seven arms and 1 in two. Profile cut ranges across seeds and profiles were 1.981–4.332, 2.188–2.980 and 1.943–2.449 at increasing prevalence. Ranges pool variation between profiles and populations.
6. **Workload.** R5 recovered more positives at every validation target but also generated more test alerts. At 50 per thousand its mean false count exceeded R4. Results do not establish performance at identical realized workloads.
7. **Components.** [Ablations](R5_ablation.md) suggest that user amounts and recurring history contributed the most to mean F1. Some components reduced it.

## Interpretation of the tables

Targets are in basis points. Unless otherwise indicated, metrics are arithmetic means across seed-rate cells, excluding transfer. Counts in budget and specialist tables are per-arm means. Profile and type SDs use the three seed means. Paired intervals use the [simultaneous correction](R5_methodology.md). The group precision column is a singleton-false-alert proxy. Full-precision thresholds, conditional intervals and per-arm results are in the [local experiment layout](R5.md).

The primary process reached 516.5 MiB peak RSS. Duplicate matching averaged 0.096 seconds per chronological arm and temporal aggregates 0.654 seconds. Shared validation and test feature work is included. Some runs overlapped independent replay. These measurements do not estimate live request latency.

The separate exploratory sensitivity check multiplied frozen profile cuts by 0.9, 1 and 1.1. Mean F1 was 0.3234, 0.3556 and 0.3585. Mean recall fell from 0.3931 to 0.3312 to 0.2763. No primary selection changed.

## Chronological means by target

|bp|model|precision|recall|f1|f2|pr_auc|average_precision|mcc|fpr|roc_auc|group_recall|group_precision|
|---|---|---|---|---|---|---|---|---|---|---|---|---|
|50|r4|0.08163|0.08742|0.08295|0.08514|0.02685|0.02790|0.07903|0.00504|0.68653|0.10889|0.08163|
|50|complete|0.43617|0.29187|0.33962|0.30774|0.22186|0.22287|0.34873|0.00222|0.85232|0.33488|0.41925|
|100|r4|0.12214|0.14327|0.13140|0.13813|0.05054|0.05126|0.12153|0.01151|0.66617|0.19324|0.12214|
|100|complete|0.37320|0.32530|0.34728|0.33369|0.27901|0.27947|0.34143|0.00618|0.85611|0.35792|0.32719|
|200|r4|0.18002|0.14707|0.16013|0.15168|0.08339|0.08399|0.14497|0.01531|0.66367|0.19332|0.18002|
|200|complete|0.38398|0.37654|0.38003|0.37789|0.30306|0.30364|0.36652|0.01345|0.85475|0.41505|0.34329|

## F1 across independent fits

|bp|model|mean|sample SD|20270111|20270112|20270113|transfer|
|---|---|---|---|---|---|---|---|
|50|r4|0.08295|0.02260|0.10435|0.05932|0.08517|0.09110|
|50|complete|0.33962|0.03450|0.34515|0.37101|0.30268|0.35449|
|100|r4|0.13140|0.01725|0.12037|0.12255|0.15127|0.15821|
|100|complete|0.34728|0.03494|0.30986|0.35294|0.37905|0.35085|
|200|r4|0.16013|0.00335|0.15627|0.16201|0.16212|0.16416|
|200|complete|0.38003|0.00221|0.38204|0.38039|0.37766|0.38247|

## Paired F1 differences

|seed|bp|R5 minus R4|lower|upper|
|---|---|---|---|---|
|20270111|50|0.24081|-0.01492|0.49653|
|20270111|100|0.18949|-0.01344|0.39242|
|20270111|200|0.22578|0.07274|0.37881|
|20270112|50|0.31169|0.12286|0.50052|
|20270112|100|0.23039|-0.01920|0.47998|
|20270112|200|0.21837|0.06651|0.37024|
|20270113|50|0.21751|-0.03251|0.46752|
|20270113|100|0.22777|0.04448|0.41107|
|20270113|200|0.21555|0.09020|0.34089|
|transfer|50|0.26339|0.15601|0.37077|
|transfer|100|0.19263|0.11229|0.27298|
|transfer|200|0.21831|0.16425|0.27238|

## Profiles

|profile|model|precision|recall|f1|fpr|seed SD of f1|
|---|---|---|---|---|---|---|
|personal|r4|0.22989|0.08345|0.12055|0.00561|0.01607|
|personal|complete|0.55490|0.31583|0.39310|0.00662|0.02297|
|business|r4|0.10658|0.15586|0.12473|0.02476|0.00819|
|business|complete|0.54996|0.29955|0.37113|0.00673|0.03489|
|freelancer|r4|0.39649|0.18009|0.24442|0.00737|0.03496|
|freelancer|complete|0.48597|0.37481|0.41373|0.01212|0.01906|
|merchant|r4|0.04901|0.08034|0.05959|0.00831|0.02054|
|merchant|complete|0.25830|0.34160|0.26902|0.00667|0.00439|

## Interventions

|kind|model|recall|group_recall|seed SD of recall|
|---|---|---|---|---|
|amount|r4|0.42974|0.42974|0.05650|
|amount|complete|0.26874|0.26874|0.02333|
|frequency|r4|0.01267|0.07604|0.00187|
|frequency|complete|0.04458|0.20746|0.01233|
|duplicate|r4|0.01350|0.01350|0.00992|
|duplicate|complete|0.04624|0.04624|0.03319|
|unusual_category|r4|0.13192|0.13192|0.05057|
|unusual_category|complete|0.14558|0.14558|0.04794|
|merchant_activity|r4|0.01542|0.18501|0.00855|
|merchant_activity|complete|0.70090|0.88889|0.18619|
|recurring|r4|0.00106|0.00106|0.00183|
|recurring|complete|0.92528|0.92528|0.03629|

## Threshold alternatives

|policy|F1|FPR|FNR|mean profile F1 range|
|---|---|---|---|---|
|global|0.33480|0.00711|0.68892|0.17660|
|profile|0.35564|0.00728|0.66876|0.17499|
|user|0.26556|0.01517|0.66367|0.14520|
|hierarchical|0.33895|0.00852|0.66631|0.18392|

## Frozen budgets per thousand, mean counts per arm

|budget|model|alerts|tp|fp|fn|precision|recall|
|---|---|---|---|---|---|---|---|
|5|r4|276.88889|49.00000|227.88889|593.44444|0.17780|0.08112|
|5|complete|302.77778|138.55556|164.22222|503.88889|0.45922|0.24458|
|10|r4|562.66667|80.33333|482.33333|562.11111|0.14343|0.13037|
|10|complete|624.44444|197.00000|427.44444|445.44444|0.31881|0.32786|
|20|r4|1100.22222|111.22222|989.00000|531.22222|0.10197|0.18148|
|20|complete|1224.88889|252.88889|972.00000|389.55556|0.21189|0.40951|
|50|r4|2692.88889|156.00000|2536.88889|486.44444|0.05790|0.25087|
|50|complete|3093.66667|332.00000|2761.66667|310.44444|0.10925|0.53037|

## Duplicate specialist

|bp|precision|recall|F1|false matches|missed|
|---|---|---|---|---|---|
|50|0.49660|1.00000|0.66362|48.33333|0.00000|
|100|0.49847|1.00000|0.66530|102.66667|0.00000|
|200|0.49921|1.00000|0.66597|216.66667|0.00000|

## Timing

|model|fit_seconds|feature_seconds|inference_seconds|total_seconds|
|---|---|---|---|---|
|r4|0.44855|0.00000|0.41708|0.86563|
|complete|1.30085|2.62869|0.52564|4.45518|

## Figure guide

Run the [replication commands](R5.md) to generate these local vector PDFs and corresponding 320 dpi PNGs. Figures aggregate chronological experiments except where transfer is explicitly named.

- [overall](../exports/r5_results/study/figures/overall.pdf)
- [profiles](../exports/r5_results/study/figures/profiles.pdf)
- [types](../exports/r5_results/study/figures/types.pdf)
- [thresholds](../exports/r5_results/study/figures/thresholds.pdf)
- [tradeoff](../exports/r5_results/study/figures/tradeoff.pdf)
- [budget](../exports/r5_results/study/figures/budget.pdf)
- [ablation](../exports/r5_results/study/figures/ablation.pdf)
- [stability](../exports/r5_results/study/figures/stability.pdf)
- [duplicates](../exports/r5_results/study/figures/duplicates.pdf)
- [temporal](../exports/r5_results/study/figures/temporal.pdf)
- [cost](../exports/r5_results/study/figures/cost.pdf)
- [intervals](../exports/r5_results/study/figures/intervals.pdf)
