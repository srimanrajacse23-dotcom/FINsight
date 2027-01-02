"""Independent synthetic questions. One fresh request per task and scenario."""

import json
import random
import time
from experiments.r8.local import request
from .audit import E

TOPICS = "income expenditure net savings recurring budget forecast health anomaly advice simulation".split()


def scenario(i):
    r = random.Random(850000 + i)
    a, b = r.randint(1, 900), r.randint(1, 900)
    k = i % 11
    month = f"2026-{r.randint(1, 12):02}"
    profile = ["personal", "business", "merchant", "freelancer"][i % 4]
    unit = "%" if k == 3 else "points" if k == 7 else "INR"
    if k == 3:
        a, b = r.randint(1, 90), 100
    if k == 7:
        a, b = r.randint(20, 80), r.randint(1, 19)
    expr = [
        "income payments A plus B",
        "expenses A plus B",
        "income A less expenses B",
        "saved A as percent of income B",
        "recurring fees A plus B",
        "budget A less spent B",
        "baseline A plus projected rise B",
        "health A minus penalty B",
        "charge A minus usual B",
        "shortfall B minus reserves A for review",
        "balance A after purchase B",
    ][k]
    net = [a + b, a + b, a - b, a, a + b, a - b, a + b, a - b, a - b, b - a, a - b][k]
    return dict(
        i=i,
        profile=profile,
        month=month,
        topic=TOPICS[k],
        a=a,
        b=b,
        expr=expr,
        value=net,
        unit=unit,
    )


def prompt(r, task):
    s = f"{r['profile']} {r['month']} {r['topic']}: {r['expr']}, A={r['a']} B={r['b']}. "
    if task == "A":
        return s + f"Calculate. Output only YYYY-MM signed integer {r['unit']}."
    return (
        s
        + f"Verified {r['value']} {r['unit']}. Repeat period, result, unit, sign word (positive/negative/zero), explain using {r['topic']} in one short clause. No other numbers."
    )


def run():
    opts = dict(temperature=0, num_ctx=1024, seed=20270151)
    for model, n in [("gemma3:1b", 308), ("gemma3:4b", 44)]:
        f = E / (model[-2:] + ".jsonl")
        if not f.exists():
            (E / (model[-2:] + ".json")).write_text(
                json.dumps(
                    dict(
                        options=opts,
                        runtime=request("version", 30),
                        model=next(
                            m
                            for m in request("tags", 30)["models"]
                            if m["name"] == model
                        ),
                    )
                )
            )
        for j in range(len(f.read_text().splitlines()) if f.exists() else 0, n * 2):
            r = scenario(j // 2)
            task = "AB"[j % 2]
            q = prompt(r, task)
            t = time.perf_counter()
            resp = request(
                "generate",
                120,
                dict(
                    model=model,
                    prompt=q,
                    stream=False,
                    options=dict(opts, num_predict=18 if task == "A" else 36),
                ),
            )
            with f.open("a") as out:
                print(
                    json.dumps(
                        dict(
                            **r,
                            task=task,
                            model=model,
                            prompt=q,
                            reply=resp["response"],
                            stop=resp.get("done_reason"),
                            seconds=time.perf_counter() - t,
                        )
                    ),
                    file=out,
                )


if __name__ == "__main__":
    run()
