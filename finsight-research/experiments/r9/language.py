"""Local only. One synthetic ledger per profile. No benchmark labels in prompts."""

import re
from time import perf_counter
from experiments.shared.data import cfg, write, save
from experiments.r8.local import request
from .finance import ledger
from .data import C, OUT


def assess(text, net):
    # Score only explicit numeric tokens. Extra numbers are sent to review.
    numbers = re.findall(r"(?<![\w.])[-+]?\d+(?:\.\d+)?", text.replace(",", ""))
    values = [float(x) for x in numbers if x != "2026"]
    term = "deficit" if net < 0 else "surplus" if net > 0 else "balanced"
    label = term in text.lower()
    exact = net in values
    period = "september" in text.lower() and "2026" in numbers
    return dict(
        numeric=int(exact),
        direction=int(label),
        temporal=int(period),
        extra_number=int(any(x != net for x in values)),
        complete=int(exact and label and period),
        reason_proxy=int(
            any(
                t in text.lower()
                for t in [
                    "because",
                    "exceed",
                    "less than",
                    "greater than",
                    "higher than",
                    "lower than",
                ]
            )
        ),
    )


def run():
    d = OUT / "ollama"
    d.mkdir(exist_ok=False)
    x, p = ledger(C["seeds"][-1])
    cases = []
    for profile in cfg(6)["profiles"]:
        b = x[list(p).index(profile)]
        cases.append((profile, int(b[0, 20]), int(b[1, 20])))
    records = []
    status = {}
    try:
        status["runtime"] = request("version", 6)
        tags = request("tags", 6)["models"]
        for model in C["models"]:
            tag = next((r for r in tags if r["name"] == model), None)
            status[model] = tag
            if not tag:
                continue
            for mode in ("natural", "json", "schema", "tool", "grounded"):
                for profile, inc, out in cases:
                    net = inc - out
                    prompt = f"Synthetic {profile} account, September 2026. Income {inc} paise, expenditure {out} paise. "
                    if mode in ("tool", "grounded"):
                        prompt += f"Calculator result: signed net {net} paise. "
                    if mode == "grounded":
                        prompt += "Explain briefly why with only the supplied facts. "
                    prompt += "Give period (September 2026), signed net in integer paise and direction (surplus, deficit or balanced). Do not repeat inputs. "
                    payload = dict(
                        model=model,
                        stream=False,
                        keep_alive="2m",
                        options=dict(
                            temperature=0,
                            seed=C["seed"],
                            num_ctx=C["context"],
                            num_predict=64,
                        ),
                    )
                    if mode in ("json", "schema"):
                        prompt += "Return JSON only: period, net, direction."
                        payload["format"] = (
                            "json"
                            if mode == "json"
                            else dict(
                                type="object",
                                properties=dict(
                                    period=dict(type="string"),
                                    net=dict(type="integer"),
                                    direction=dict(type="string"),
                                ),
                                required=["period", "net", "direction"],
                                additionalProperties=False,
                            )
                        )
                    else:
                        prompt += "One short sentence."
                    tick = perf_counter()
                    result = request(
                        "generate", C["timeout"], dict(**payload, prompt=prompt)
                    )
                    text = result["response"]
                    records.append(
                        dict(
                            model=model,
                            mode=mode,
                            profile=profile,
                            prompt=prompt,
                            response=text,
                            reference=net,
                            seconds=perf_counter() - tick,
                            stop=result.get("done_reason", ""),
                            **assess(text, net),
                        )
                    )
                    write(d / "responses.csv", records)
                print(model, mode, flush=True)
            request("generate", 60, dict(model=model, keep_alive=0))
    except (KeyError, ValueError, OSError) as exc:
        status["failure"] = repr(exc)
    save(
        d / "status.json",
        dict(**status, completed=len(records), config=C, temperature=0),
    )


if __name__ == "__main__":
    run()
