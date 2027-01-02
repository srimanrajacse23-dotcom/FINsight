"""Predeclared stress rules. No test labels used in policies."""

import time
from unittest.mock import patch
from experiments.r9 import finance as old
from experiments.r9.statistics import ci
from experiments.shared.data import write
from .stats import summarize, group
from .audit import D, E
from .data import C

FAMILY = dict(
    income="income",
    irregular="income",
    revenue="income",
    rent="cost",
    emergency="cost",
    debt="cost",
    operations="cost",
    recurring="cost",
    saving="saving",
)


def cases(profile):
    labels = ["income", "irregular", "rent", "emergency", "debt", "recurring", "saving"]
    if profile == "business":
        labels.append("revenue")
    if profile == "merchant":
        labels.append("operations")
    for k in labels:
        yield {k: 15}
    for i in range(len(labels)):
        yield {labels[i]: 10, labels[(i + 1) % len(labels)]: 25}
    yield {}


def pressure(x, p):
    for i, (a, profile) in enumerate(zip(x, p)):
        # Six months before September. Shock amounts are percentage points of income.
        b = dict(zip(["earn", "out", "net", "save"], a[:4, 14:20].mean(1)))
        for j, case in enumerate(cases(profile)):
            shock = {k: int(b["earn"] * v / 100) for k, v in case.items()}
            if "saving" in shock:
                shock["saving"] = min(int(a[3, 20]), shock["saving"])
            shock = {k: v for k, v in shock.items() if v}
            lead = max(shock, key=shock.get) if shock else "stable"
            expect = FAMILY.get(lead, "stable")
            families = {FAMILY[k] for k in shock} or {"stable"}
            o = dict(earn=a[0, 20], out=a[1, 20], save=a[3, 20])
            fields = dict(cost="out", income="earn", saving="save")
            for k, v in shock.items():
                f = fields[FAMILY[k]]
                o[f] += v if f == "out" else -v
            for m in ["generic", "profile", "history", "integrated"]:
                # The forecast channel is unchanged. Both history-based rules receive zero projected change.
                action, value = old.policy(
                    m, dict(o, projected=0), dict(b, projected=0), profile
                )
                family = dict(
                    delay="income", sales="income", operations="cost", rent="cost"
                ).get(action, action)
                f = fields.get(family)
                supported = bool(
                    f and value > 0 and abs(abs(o[f] - b[f]) - value) < 0.01
                )
                yield dict(
                    user=i,
                    profile=profile,
                    case=j,
                    multi=int(len(shock) > 1),
                    method=m,
                    target=lead,
                    action=action,
                    relevant=int(family in families),
                    specific=int(action == lead),
                    priority=int(family == expect),
                    actionable=int(value > 0),
                    contradiction=int((action == "stable") != (not shock)),
                    grounded=int(supported),
                    appropriate=int(
                        action not in ["delay", "sales", "operations"]
                        or action
                        == dict(
                            freelancer="delay", merchant="sales", business="operations"
                        ).get(profile)
                    ),
                )


def run():
    times = []
    for name, fn, keys, metrics, main in [
        (
            "health",
            old.health_rows,
            ["method", "scenario"],
            "base delta opposite aligned",
            "delta",
        ),
        (
            "advice",
            pressure,
            ["method"],
            "relevant specific priority actionable contradiction grounded appropriate",
            "priority",
        ),
    ]:
        rs = []
        for seed in C["seeds"]:
            with patch.object(old, "DATA", E):
                x, p = old.ledger(seed)
            t = time.perf_counter()
            rs.extend(dict(seed=seed, **r) for r in fn(x, p))
            times.append(dict(seed=seed, stage=name, seconds=time.perf_counter() - t))
        write(E / (name + ".csv"), rs)
        out = []
        for subset in group(rs, *keys).values():
            lo, hi = ci(subset, main)
            out.append(dict(**next(summarize(subset, keys, metrics)), low=lo, high=hi))
        write(D / (name + ".csv"), out)
        write(D / (name + "_profile.csv"), summarize(rs, [*keys, "profile"], metrics))
        if name == "advice":
            write(D / "multi.csv", summarize(rs, ["multi", "method"], metrics))
    write(D / "financial_times.csv", times)


if __name__ == "__main__":
    run()
