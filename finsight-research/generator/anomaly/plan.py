"""Validate study design, then allocate intervention blocks without reading outcomes."""

from collections import defaultdict
from pathlib import Path
import yaml

from ..config import PROFILES, Config, ConfigError, _Loader, _fields, _number
from ..random_manager import RandomManager

BLOCKS = dict(
    amount=1,
    frequency=6,
    duplicate=1,
    unusual_category=1,
    merchant_activity=12,
    recurring=1,
)


def load_plan(path: Path) -> dict:
    plan = yaml.load(path.read_text(), Loader=_Loader)
    _fields(
        plan,
        "r3",
        "seed prevalence_bp tolerance_bp warmup_months min_category_history rare_max_bp profile_weights type_weights",
    )
    for k in (
        "seed",
        "tolerance_bp",
        "warmup_months",
        "min_category_history",
        "rare_max_bp",
    ):
        _number(plan[k], k, 0 if k == "seed" else 1)
    rates = plan["prevalence_bp"]
    if (
        not isinstance(rates, list)
        or not rates
        or any(type(x) is not int or not 0 < x < 10000 for x in rates)
        or len(set(rates)) != len(rates)
    ):
        raise ConfigError("prevalence_bp needs distinct integer rates from 1 to 9999")
    if (
        plan["warmup_months"] < 3
        or plan["min_category_history"] < 4
        or plan["rare_max_bp"] >= 10000
    ):
        raise ConfigError(
            "require >=3 warmup_months, >=4 min_category_history and rare_max_bp below 10000"
        )
    for key in ("profile_weights", "type_weights"):
        _fields(plan[key], key, " ".join(PROFILES))
    for p in PROFILES:
        _number(plan["profile_weights"][p], p, 0)
        weights = _fields(plan["type_weights"][p], p, " ".join(BLOCKS))
        for k, v in weights.items():
            _number(v, k, 0)
        if not sum(weights.values()) or (
            p != "merchant" and weights["merchant_activity"]
        ):
            raise ConfigError(f"invalid type_weights for {p}")
    if not sum(plan["profile_weights"].values()):
        raise ConfigError("profile_weights cannot all be zero")
    return plan


def quotas(count: int, weights: dict[str, int]) -> dict[str, int]:
    """Largest remainders, with canonical tie breaking."""
    total = sum(weights.values())
    result = {k: count * v // total for k, v in weights.items()}
    order = sorted(weights, key=lambda k: (-(count * weights[k] % total), k))
    for key in order[: count - sum(result.values())]:
        result[key] += 1
    return result


def schedule(
    config: Config, plan: dict, rate: int, users: list[tuple[str, str]], n: int
) -> dict:
    if plan["warmup_months"] >= config.split["training"]:
        raise ConfigError("warmup must end during training")
    target = (2 * n * rate + 10000 - rate) // (2 * (10000 - rate))
    rng = RandomManager(plan["seed"])
    allocations = defaultdict(lambda: defaultdict(list))
    for profile, size in quotas(target, plan["profile_weights"]).items():
        cohort = [uid for uid, p in users if p == profile]
        windows = [
            (uid, m)
            for uid in cohort
            for m in range(plan["warmup_months"], config.months)
        ]
        weights = plan["type_weights"][profile]
        counts = quotas(size, weights)
        for k, length in BLOCKS.items():
            blocks = (counts[k] + length // 2) // length
            if blocks > len(windows):
                raise ConfigError(f"insufficient {profile} user-months for {k}")
            stream = rng.stream(profile, f"r3/{rate}/schedule/{k}")
            for index in stream.choice(len(windows), size=blocks, replace=False):
                uid, m = windows[index]
                allocations[uid][m].append(k)
    return allocations
