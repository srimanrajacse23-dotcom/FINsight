"""Mechanical language checks. No inference about semantic truth."""

import json
import re
import math
from statistics import mean
from experiments.shared.data import write, rows
from .audit import D, E
from .stats import group, avg, summarize


def wilson(k, n):
    z = 1.96
    p = k / n
    mid = (p + z * z / (2 * n)) / (1 + z * z / n)
    r = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / (1 + z * z / n)
    return max(0, mid - r), min(1, mid + r)


def check(r):
    s = r["reply"].lower().replace("−", "-")
    v = r["value"]
    dates = re.findall(r"\b\d{4}-\d\d(?:-\d\d)?", s)
    nums = [
        float(x)
        for x in re.findall(
            r"[+-]?\d+(?:\.\d+)?", re.sub(r"\b\d{4}-\d\d(?:-\d\d)?", "", s)
        )
    ]
    u = r["unit"].lower()
    unit = u in s and all(
        k not in s for k in ["usd", "eur", "$", "%", "points", "inr"] if k != u
    )
    exact = nums == [v]
    period = dates == [r["month"]]
    word = "positive" if v > 0 else "negative" if v < 0 else "zero"
    direction = set(re.findall(r"\b(?:positive|negative|zero)\b", s)) == {word}
    topic = r["topic"] in s
    one = len(nums) == 1
    err = abs(nums[0] - v) if one else None
    return dict(
        exact=int(exact),
        period=int(period),
        unit_ok=int(unit),
        sign=int(one and (nums[0] > 0) - (nums[0] < 0) == (v > 0) - (v < 0)),
        direction=int(direction),
        topic_match=int(topic),
        unsupported_number=int(any(n != v for n in nums)),
        complete=int(
            exact and period and unit and (r["task"] == "A" or (direction and topic))
        ),
        ae=err,
        relative=err / abs(v) if one and v else None,
    )


def language():
    full = []
    for model in ["1b", "4b"]:
        (D / (model + ".json")).write_bytes((E / (model + ".json")).read_bytes())
        for line in (E / (model + ".jsonl")).read_text().splitlines():
            r = json.loads(line)
            full.append(dict(**r, **check(r)))
    assert len(set((r["model"], r["task"], r["i"]) for r in full)) == len(full) == 704
    write(E / "graded.csv", full)
    out = []
    for (model, task, u), rs in group(full, "model", "task", "unit").items():
        for k in ["ae", "relative"]:
            a = [r[k] for r in rs if r[k] is not None]
            out.append(
                dict(
                    model=model,
                    task=task,
                    unit=u,
                    measure=k,
                    n=len(a),
                    mean=mean(a) if a else "",
                )
            )
    write(D / "errors.csv", out)
    for keys, name in [
        (["model", "task"], "language"),
        (["model", "task", "profile"], "language_profile"),
        (["model", "task", "topic"], "language_topic"),
    ]:
        out = []
        for rs in group(full, *keys).values():
            row = next(
                summarize(
                    rs,
                    keys,
                    "exact period unit_ok sign direction topic_match unsupported_number complete seconds",
                )
            )
            lo, hi = wilson(sum(r["complete"] for r in rs), len(rs))
            out.append(dict(**row, low=lo, high=hi))
        write(D / (name + ".csv"), out)


def power():
    data = list(rows(E / "power.csv"))
    out = []
    for (lead, model), rs in group(data, "lead", "model").items():
        base = avg(
            [r for r in data if r["lead"] == lead and r["model"] == "naive"], "ae"
        )
        out.append(
            dict(
                lead=lead,
                model=model,
                mae=avg(rs, "ae"),
                rmse=math.sqrt(mean(float(r["ae"]) ** 2 for r in rs)),
                skill=1 - avg(rs, "ae") / base,
                **{k: avg(rs, k) for k in ["mase", "coverage", "width", "score"]},
            )
        )
    write(D / "power.csv", out)
    write(
        D / "clients.csv",
        summarize(data, ["client", "lead", "model"], "ae mase coverage width score"),
    )


if __name__ == "__main__":
    language()
    power()
    write(
        D / "fraud.csv",
        (r for k in ["creditcardfraud", "paysim1"] for r in rows(E / (k + ".csv"))),
    )
