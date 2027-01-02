# R5 · Component analysis

The full model includes nine active candidates. Each drop row excludes one signal before refitting validation weights and cuts. Differences measure the change in the whole recalibrated procedure and cannot be added as independent causal effects. The primary model was retained even when an ablation scored higher.

Removing user deviation reduced mean F1 by 0.07772. Removing recurrence reduced it by 0.05101. Removing the forest changed it by less than 0.001. Omitting profile deviation, frequency or category deviation increased mean F1. Removing profile deviation and removing profile thresholds are different interventions. Profile cuts still helped on average. Treat small differences as exploratory pending replication.

Global amount and amount use global cuts. Profile-aware combines user, profile and category deviation. Temporal combines count, spending and merchant context. Duplicate and recurring rows score those signals against all anomaly labels. The separate duplicate-specific cut and outcomes appear in the main results chapter. No-user retains profile, global and same-day matching only, excluding forest because its inputs contain personal history. No-profile-cut retains adaptive weights and changes only the decision boundary. No-forest retains all other full-model signals.

Reported costs include shared computations even when a variant discards a computed signal. They represent evaluation within this pipeline. They do not estimate savings from separately optimized implementations. Pairwise bootstrap intervals for all ablations are in each arm's confidence_intervals.json.

## Equal-arm means

|model|precision|recall|f1|pr_auc|mcc|fpr|total seconds|F1 minus full|
|---|---|---|---|---|---|---|---|---|
|r4|0.12793|0.12592|0.12483|0.05359|0.11518|0.01062|0.86563|-0.23082|
|global_amount|0.11216|0.16848|0.13111|0.05524|0.12272|0.01596|4.44678|-0.22454|
|amount|0.35881|0.22344|0.27082|0.15838|0.27405|0.00450|4.46224|-0.08482|
|profile_aware|0.24023|0.28403|0.25532|0.11525|0.24878|0.01089|4.47602|-0.10032|
|temporal|0.45754|0.18698|0.26162|0.08856|0.28487|0.00247|4.45628|-0.09402|
|duplicate|0.49809|0.18845|0.27282|0.34123|0.30081|0.00243|4.44278|-0.08282|
|recurring|0.59143|0.19156|0.28870|0.13828|0.33174|0.00163|4.43356|-0.06694|
|no_forest|0.39893|0.32945|0.35515|0.26419|0.35184|0.00720|4.45357|-0.00049|
|no_user|0.22463|0.26680|0.23929|0.12945|0.23230|0.01110|4.44873|-0.11636|
|no_profile_cut|0.36786|0.31108|0.33480|0.26798|0.32938|0.00711|4.44455|-0.02084|
|complete|0.39778|0.33124|0.35564|0.26798|0.35223|0.00728|4.45518|0.00000|
|drop_user|0.22826|0.36526|0.27792|0.19558|0.27608|0.01549|4.45289|-0.07772|
|drop_profile|0.40468|0.34859|0.36318|0.28886|0.36240|0.00706|4.45018|0.00754|
|drop_frequency|0.43768|0.31277|0.36006|0.28997|0.36034|0.00602|4.46824|0.00442|
|drop_burst|0.39272|0.32815|0.35241|0.26119|0.34853|0.00732|4.45770|-0.00323|
|drop_recurring|0.28249|0.33581|0.30463|0.17949|0.29745|0.01090|4.46109|-0.05101|
|drop_duplicate|0.39239|0.32330|0.34982|0.25696|0.34602|0.00717|4.45695|-0.00583|
|drop_merchant|0.37298|0.34704|0.34920|0.29340|0.34625|0.00860|4.46337|-0.00645|
|drop_category|0.38014|0.35161|0.35940|0.27846|0.35447|0.00857|4.45933|0.00376|
