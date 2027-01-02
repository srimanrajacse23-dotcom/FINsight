"""Strict YAML validation for the R1 research protocol."""

from dataclasses import dataclass
from pathlib import Path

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

    def as_mapping(self) -> dict:
        return {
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
    )
