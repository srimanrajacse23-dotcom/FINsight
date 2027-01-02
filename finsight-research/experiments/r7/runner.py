"""One-based leads, zero-based target months. No fitting on future outcomes."""

from time import perf_counter
import numpy as np
from threadpoolctl import threadpool_limits
from experiments.shared.data import cfg, write, dest, finish, verify, interval
from .finance import FIELDS, ledger, health, scenarios, window
from .forecast import forecast, metrics


def run(seed, c):
    start = perf_counter()
    d = dest(7, seed)
    d.mkdir(parents=True, exist_ok=False)
    users, profiles = ledger(seed)
    ids = np.array(sorted(users))
    p = np.array([profiles[i] for i in ids])
    first = c["first_target"]
    freeze = first - max(c["horizons"]) + 1
    if freeze <= 12 or not 0 < c["coverage"] < 1:
        raise ValueError("calibration")
    actual = []
    predictions = []
    bands = []
    summaries = []
    uncertainty = {}
    # Category vocabulary and eligibility determined before the earliest test origin.
    cats = sorted(
        {
            k
            for u in users.values()
            for k in u
            if k.startswith("cat_") and u[k][:freeze].any()
        }
    )
    for field in FIELDS[:-1] + cats:
        a = np.array([users[i][field] for i in ids])
        mask = (
            (a[:, :freeze] > 0).sum(1) >= c["min_active"]
            if field.startswith("cat_") or field == "saving"
            else np.ones(len(p), bool)
        )
        if not mask.any():
            continue
        arr, groups, uid = a[mask], p[mask], ids[mask]

        def fit(origin, h):
            return forecast(arr[:, :origin], groups, h, c, field != "net")

        residuals = [
            {k: abs(v - arr[:, i]) for k, v in fit(i, 1).items()}
            for i in range(12, freeze)
        ]
        for h in c["horizons"]:
            out = [fit(t - h + 1, h) for t in range(first, 24)]
            y = arr[:, first:]
            naive = np.column_stack([v["naive"] for v in out])
            for i, u in enumerate(uid):
                for j, t in enumerate(range(first, 24)):
                    actual.append(
                        dict(
                            user=u,
                            profile=groups[i],
                            field=field,
                            lead=h,
                            target=t,
                            actual=y[i, j],
                        )
                    )
            for model in out[0]:
                pred = np.column_stack([o[model] for o in out])
                radius = np.zeros_like(y)
                for group in np.unique(groups):
                    pick = groups == group
                    radius[pick] = int(
                        np.ceil(
                            np.quantile(
                                np.concatenate([r[model][pick] for r in residuals]),
                                c["coverage"],
                                method="higher",
                            )
                            * np.sqrt(h)
                        )
                    )
                for group in ["all", *np.unique(groups)]:
                    pick = (
                        groups == group
                        if group != "all"
                        else np.ones(len(groups), bool)
                    )
                    summaries.append(
                        dict(
                            field=field,
                            lead=h,
                            profile=group,
                            model=model,
                            **metrics(
                                y[pick], pred[pick], naive[pick], radius[pick], c
                            ),
                        )
                    )
                if model == "profile" and field in FIELDS:
                    uncertainty[field + str(h)] = interval(
                        (abs(pred - y) - abs(naive - y)).mean(1), cfg(6)
                    )
                for i, u in enumerate(uid):
                    for j, t in enumerate(range(first, 24)):
                        key = dict(
                            user=u,
                            profile=groups[i],
                            field=field,
                            lead=h,
                            target=t,
                            model=model,
                        )
                        predictions.append(dict(**key, forecast=pred[i, j]))
                        bands.append(
                            dict(
                                **key,
                                low=pred[i, j] - radius[i, j],
                                high=pred[i, j] + radius[i, j],
                            )
                        )
    for k, v in [
        ("forecast_predictions", predictions),
        ("forecast_actuals", actual),
        ("prediction_intervals", bands),
        ("forecast_metrics", summaries),
    ]:
        write(d / (k + ".csv"), v)
    scores = []
    components = []
    changes = []
    sensitivity = []
    for i in ids:
        for t in range(first, 24):
            key = dict(user=i, profile=profiles[i], month=t)
            a = window({k: users[i][k][: t + 1] for k in FIELDS}, c)
            base, parts = health(a, c)
            scores.append(dict(**key, score=base))
            for k, v in parts.items():
                components.append(
                    dict(
                        **key,
                        indicator=k,
                        value=v,
                        contribution=100
                        * v
                        * c["weights"][k]
                        / sum(c["weights"][j] for j in parts),
                    )
                )
                sensitivity.append(
                    dict(**key, removed=k, delta=health(a, c, k)[0] - base)
                )
            for name, sign, b in scenarios(a, c):
                delta = health(b, c)[0] - base
                changes.append(
                    dict(
                        **key,
                        scenario=name,
                        delta=delta,
                        expected=sign,
                        directional=int(delta * sign > 0),
                        opposite=int(delta * sign < 0),
                    )
                )
    for k, v in [
        ("financial_health_scores", scores),
        ("health_score_components", components),
        ("scenario_results", changes),
        ("health_sensitivity", sensitivity),
    ]:
        write(d / (k + ".csv"), v)
    finish(7, seed, seconds=perf_counter() - start, paired_mae_delta_95=uncertainty)
    verify(7, seed)
    print(seed, len(actual), flush=True)


if __name__ == "__main__":
    with threadpool_limits(cfg(6)["threads"]):
        for seed in cfg(6)["seeds"]:
            run(seed, cfg(7))
