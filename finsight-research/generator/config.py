"""Strict YAML validation for the R1 research protocol."""

from dataclasses import dataclass
from pathlib import Path
from datetime import date
from math import isfinite

import yaml
from yaml.nodes import MappingNode

PROFILES = ("personal", "business", "freelancer", "merchant")


class ConfigError(ValueError):
    """The requested experiment configuration is invalid."""


class _Loader(yaml.SafeLoader):
    def construct_mapping(self, node: MappingNode, deep: bool = False) -> dict:
        result = super().construct_mapping(node, deep)
        if len(result) != len(node.value):
            raise ConfigError(
                f"duplicate YAML key near line {node.start_mark.line + 1}"
            )
        return result


@dataclass(frozen=True)
class Config:
    name: str
    version: str
    random_seed: int
    users: int
    months: int
    profiles: dict[str, int]
    minimum_transactions: int
    split: dict[str, int]
    include_metadata: bool
    behaviour: dict | None = None

    def as_mapping(self) -> dict:
        return {
            **({"behaviour": self.behaviour} if self.behaviour else {}),
            "dataset": {
                "name": self.name,
                "version": self.version,
                "random_seed": self.random_seed,
                "users": self.users,
                "months": self.months,
                "currency": "INR",
            },
            "profiles": self.profiles,
            "generation": {"minimum_transactions": self.minimum_transactions},
            "split": self.split,
            "exports": {"format": "csv", "include_metadata": self.include_metadata},
        }


def _fields(data: object, path: str, names: str) -> dict:
    if not isinstance(data, dict):
        raise ConfigError(f"{path} must be a mapping")
    expected = set(names.split())
    for key in expected - data.keys():
        raise ConfigError(f"missing {path}.{key}")
    for key in data.keys() - expected:
        raise ConfigError(f"unknown {path}.{key}")
    return data


def _number(value: object, path: str, minimum: int = 1) -> int:
    if type(value) is not int or value < minimum:
        raise ConfigError(f"{path} must be an integer >= {minimum}")
    return value


def load_config(path: Path | str) -> Config:
    try:
        raw = yaml.load(Path(path).read_text(encoding="utf-8"), Loader=_Loader)
    except (yaml.YAMLError, UnicodeError) as exc:
        raise ConfigError(f"invalid YAML in {path}: {exc}") from exc
    if isinstance(raw, dict) and "behaviour" in raw and raw["behaviour"] is None:
        raise ConfigError("behaviour must be a mapping")
    behaviour = (
        raw.pop("behaviour") if isinstance(raw, dict) and "behaviour" in raw else None
    )
    root = _fields(raw, "config", "dataset profiles generation split exports")
    d = _fields(
        root["dataset"], "dataset", "name version random_seed users months currency"
    )
    for key in ("name", "version"):
        if not isinstance(d[key], str) or not d[key].strip():
            raise ConfigError(f"dataset.{key} must be a nonempty string")
    if d["currency"] != "INR":
        raise ConfigError("dataset.currency must be INR")
    users = _number(d["users"], "dataset.users")
    months = _number(d["months"], "dataset.months")
    seed = _number(d["random_seed"], "dataset.random_seed", 0)
    counts = _fields(root["profiles"], "profiles", " ".join(PROFILES))
    profiles = {k: _number(counts[k], f"profiles.{k}", 0) for k in PROFILES}
    if sum(profiles.values()) != users:
        raise ConfigError("profile counts must sum to dataset.users")
    parts = _fields(root["split"], "split", "training validation testing")
    split = {
        k: _number(parts[k], f"split.{k}")
        for k in ("training", "validation", "testing")
    }
    if sum(split.values()) != months:
        raise ConfigError("chronological split must sum to dataset.months")
    generation = _fields(root["generation"], "generation", "minimum_transactions")
    target = _number(
        generation["minimum_transactions"], "generation.minimum_transactions", 0
    )
    exports = _fields(root["exports"], "exports", "format include_metadata")
    if exports["format"] != "csv":
        raise ConfigError("exports.format must be csv")
    if type(exports["include_metadata"]) is not bool:
        raise ConfigError("exports.include_metadata must be boolean")
    return Config(
        d["name"],
        d["version"],
        seed,
        users,
        months,
        profiles,
        target,
        split,
        exports["include_metadata"],
        validate_behaviour(behaviour, months) if behaviour is not None else None,
    )


def validate_behaviour(data: object, months: int) -> dict:
    """Check parameter names, units, probabilities and calendar constraints."""
    specs = {
        "personal": "salary_paise salary_day variation_bp bonus_bp bonus_paise savings_bp budget_paise",
        "business": "growth_bp decline_bp decline_probability_bp volatility_bp revenue",
        "freelancer": "clients projects fee_paise advance_probability_bp advance_bp terms_days delay_bp mean_delay_days",
        "merchant": "daily_extra_sales ticket_paise refund_bp reorder_days cost_bp supplier_share_bp",
    }
    common = "inflation_bp seasonal_bp peak_month user_scale_sigma_bp purchase_sigma_bp gamma_shape emergency_bp emergency_paise loan_bp loan_day loan_paise digital_bp"
    b = _fields(data, "behaviour", "start_date " + " ".join(PROFILES) + " " + common)
    try:
        start = date.fromisoformat(b["start_date"])
        if (
            start.day != 1
            or start.isoformat() != b["start_date"]
            or start.year * 12 + start.month - 1 + months >= 120000
        ):
            raise ValueError
    except (TypeError, ValueError) as exc:
        raise ConfigError(
            "start_date requires a valid YYYY-MM-01 and representable horizon"
        ) from exc

    def rate(value: object, key: str) -> None:
        if type(value) not in (int, float) or not isfinite(value) or value < 0:
            raise ConfigError(f"{key} must be a finite nonnegative frequency")

    for section, keys in {"behaviour": common, **specs}.items():
        fields = (
            b
            if section == "behaviour"
            else _fields(b[section], section, keys + " bills purchases")
        )
        for key in keys.split():
            value = fields[key]
            if key in ("projects", "daily_extra_sales"):
                rate(value, key)
            elif key == "revenue":
                continue
            elif key.endswith("_bp"):
                limit = (
                    9999
                    if key
                    in ("seasonal_bp", "decline_bp", "advance_bp", "supplier_share_bp")
                    else 10000
                )
                if _number(value, key, 0) > limit:
                    raise ConfigError(f"{key} exceeds {limit} basis points")
            else:
                if _number(value, key) > {
                    "peak_month": 12,
                    "salary_day": 28,
                    "loan_day": 28,
                }.get(key, 2**63 - 1):
                    raise ConfigError(f"invalid {key}")
        if section == "behaviour":
            continue
        for group in ("bills", "purchases", "revenue"):
            if group not in fields:
                continue
            for category, pair in _fields(
                fields[group], group, CATEGORIES[section][group]
            ).items():
                if not isinstance(pair, list) or len(pair) != 2:
                    raise ConfigError(f"{category} requires [paise, day or rate]")
                _number(pair[0], category)
                if group == "bills":
                    if _number(pair[1], category) > 28:
                        raise ConfigError(f"{category} day exceeds 28")
                else:
                    rate(pair[1], category)
    return b


CATEGORIES = {
    "personal": {
        "bills": "rent utilities subscriptions",
        "purchases": "groceries transportation healthcare entertainment shopping education",
    },
    "business": {
        "bills": "payroll office_rent utilities taxes",
        "purchases": "supplier marketing equipment operations",
        "revenue": "customer_revenue service_revenue",
    },
    "freelancer": {
        "bills": "software_subscriptions internet workspace taxes",
        "purchases": "equipment professional_services personal_expenses",
    },
    "merchant": {"bills": "rent salaries electricity", "purchases": "operating_costs"},
}
