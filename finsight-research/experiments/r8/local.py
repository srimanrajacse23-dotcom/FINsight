"""Optional Ollama benchmark, isolated from validated responses."""

import json
from urllib.request import Request, urlopen
from collections import Counter
from experiments.shared.data import cfg, dest, rows, save, verify, ROOT, write
from .coach import answers

KEYS = ["expense", "net", "remaining", "saving_rate"]


def request(endpoint, timeout, payload=None):
    data = None if payload is None else json.dumps(payload).encode()
    req = Request(
        "http://127.0.0.1:11434/api/" + endpoint,
        data=data,
        headers={"Content-Type": "application/json"},
    )
    with urlopen(req, timeout=timeout) as response:
        return json.load(response)


def prompt(f):
    context = {k: f[k] for k in ["month", "income", "categories", "saving", "budget"]}
    return (
        "Use only this synthetic ledger. Integer paise. Saving is already included in categories. Return JSON with exactly four integer fields. expense = sum of category amounts, net = income minus expense, remaining = budget minus expense, saving_rate = 10000 times saving divided by income rounded to nearest integer. "
        + json.dumps(context)
    )


def validate(raw, ref):
    try:
        r = json.loads(raw)
    except ValueError:
        r = {}
    if not isinstance(r, dict):
        r = {}
    return {
        k: int(type(r.get(k)) is int and r[k] == ref[k] and not set(r) - set(KEYS))
        for k in KEYS
    }


def run(strict=False):
    c = cfg(8)
    out = ROOT / c["output"] / ("schema" if strict else "local")
    out.mkdir(exist_ok=False)
    status = dict(available=False, model=c["model"])
    results = []
    try:
        status["version"] = request("version", 5)
        status["details"] = next(
            m for m in request("tags", 5)["models"] if m["name"] == c["model"]
        )
        status["available"] = True
        for seed in cfg(6)["seeds"]:
            verify(8, seed)
            counts = Counter()
            for r in rows(dest(8, seed) / "contexts.csv"):
                f = json.loads(r["context"])
                p = f["profile"]
                if counts[p] >= c["per_profile"]:
                    continue
                counts[p] += 1
                response = request(
                    "generate",
                    c["timeout"],
                    dict(
                        model=c["model"],
                        prompt=prompt(f),
                        stream=False,
                        format=dict(
                            type="object",
                            properties={k: dict(type="integer") for k in KEYS},
                            required=KEYS,
                            additionalProperties=False,
                        )
                        if strict
                        else "json",
                        options=dict(
                            temperature=0, seed=cfg(6)["seed"], num_predict=128
                        ),
                    ),
                )
                raw = response["response"]
                values = answers(f)
                results.append(
                    dict(
                        seed=seed,
                        profile=p,
                        user=r["user"],
                        response=raw,
                        **validate(raw, values),
                    )
                )
                print(seed, p, flush=True)
    except (OSError, ValueError, StopIteration, KeyError) as exc:
        status["failure"] = repr(exc)
    if results:
        write(out / "responses.csv", results)
    save(out / "status.json", dict(**status, completed=len(results)))


if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser()
    parser.add_argument("--schema", action="store_true")
    run(parser.parse_args().schema)
