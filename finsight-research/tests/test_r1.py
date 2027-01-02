import csv
import hashlib
import json
from collections import Counter
from datetime import datetime, timedelta
from pathlib import Path

import pytest
import yaml

from generator.config import ConfigError, load_config
from generator.engine import allocate, generate
from generator.random_manager import RandomManager

DEFAULT = Path(__file__).resolve().parents[1] / "config/default_config.yaml"


def test_default_config() -> None:
    config = load_config(DEFAULT)
    assert config.as_mapping() == yaml.safe_load(DEFAULT.read_text())
    assert (config.users, config.months, config.random_seed) == (1000, 24, 20270102)
    assert list(config.split.values()) == [16, 4, 4]


@pytest.mark.parametrize(
    ("field", "value", "message"),
    [
        ("dataset.users", 0, "dataset.users"),
        ("dataset.users", True, "dataset.users"),
        ("dataset.months", -1, "dataset.months"),
        ("dataset.random_seed", -1, "random_seed"),
        ("dataset.random_seed", 1.5, "random_seed"),
        ("dataset.currency", "USD", "INR"),
        ("dataset.version", "", "version"),
        ("profiles.personal", 249, "profile counts"),
        ("profiles.business", -1, "profiles.business"),
        ("profiles.merchat", 250, "unknown"),
        ("generation.minimum_transactions", -1, "minimum_transactions"),
        ("split.validation", 5, "chronological split"),
        ("split.testing", 0, "split.testing"),
        ("exports.format", "xls", "exports.format"),
        ("exports.include_metadata", "true", "boolean"),
    ],
)
def test_invalid_config(
    tmp_path: Path, field: str, value: object, message: str
) -> None:
    raw = yaml.safe_load(DEFAULT.read_text())
    section, key = field.split(".")
    raw[section][key] = value
    path = tmp_path / "invalid.yaml"
    path.write_text(yaml.safe_dump(raw))
    with pytest.raises(ConfigError, match=message):
        load_config(path)


@pytest.mark.parametrize(
    ("content", "message"),
    [
        ("dataset: [", "invalid YAML"),
        ("{}", "missing"),
        ("dataset: {}\ndataset: {}", "duplicate"),
        ("[]", "mapping"),
    ],
)
def test_bad_document(tmp_path: Path, content: str, message: str) -> None:
    path = tmp_path / "bad.yaml"
    path.write_text(content)
    with pytest.raises(ConfigError, match=message):
        load_config(path)


def test_allocation() -> None:
    config = load_config(DEFAULT)
    rows = allocate(config)
    assert len(rows) == len({uid for uid, _ in rows}) == 1000
    assert Counter(profile for _, profile in rows) == config.profiles


def test_streams() -> None:
    def draw(seed: int, uid: str, component: str) -> bytes:
        return RandomManager(seed).stream(uid, component).bytes(64)

    sample = draw(0, "ab", "c")
    assert sample == draw(0, "ab", "c")
    assert (
        len(
            {
                sample,
                draw(1, "ab", "c"),
                draw(0, "ab", "d"),
                draw(0, "a", "bc"),
                draw(0, "x", "c"),
            }
        )
        == 5
    )


def test_independent_draw_order() -> None:
    random = RandomManager(123)
    first = random.stream("A", "profile")
    before = first.bytes(32)
    random.stream("A", "other").bytes(900)
    random.stream("B", "profile").bytes(27)
    assert before + first.bytes(32) == random.stream("A", "profile").bytes(64)


def test_repeated_run(tmp_path: Path) -> None:
    config = load_config(DEFAULT)
    a = generate(config, tmp_path)
    data = (tmp_path / "users.csv").read_bytes()
    b = generate(config, tmp_path)
    assert data == (tmp_path / "users.csv").read_bytes()
    for manifest in (a, b):
        del manifest["generated_at_utc"]
    assert a == b


def test_csv_and_manifest(tmp_path: Path) -> None:
    config = load_config(DEFAULT)
    generate(config, tmp_path)
    assert {p.name for p in tmp_path.iterdir()} == {"users.csv", "manifest.json"}
    data = (tmp_path / "users.csv").read_bytes()
    assert b"\r" not in data
    rows = list(csv.DictReader(data.decode().splitlines()))
    assert rows == [
        dict(user_id=u, profile=p, fictional="true") for u, p in allocate(config)
    ]
    manifest = json.loads((tmp_path / "manifest.json").read_text())
    assert manifest["synthetic"] is True
    assert manifest["configuration"] == config.as_mapping()
    assert manifest["version"] == config.version
    assert manifest["seed"] == config.random_seed
    assert manifest["users"] == {
        "file": "users.csv",
        "rows": 1000,
        "sha256": hashlib.sha256(data).hexdigest(),
    }
    assert manifest["assignment"]["counts"] == config.profiles
    assert datetime.fromisoformat(
        manifest["generated_at_utc"]
    ).utcoffset() == timedelta(0)


def test_custom_profiles(tmp_path: Path) -> None:
    raw = yaml.safe_load(DEFAULT.read_text())
    raw["profiles"] = dict(merchant=3, freelancer=0, personal=12, business=5)
    raw["dataset"].update(users=20, random_seed=0)
    raw["exports"]["include_metadata"] = False
    path = tmp_path / "custom.yaml"
    path.write_text(yaml.safe_dump(raw, sort_keys=False))
    cfg = load_config(path)
    rows = allocate(cfg)
    assert Counter(p for _, p in rows) == Counter(cfg.profiles)
    manifest = generate(cfg, tmp_path)
    assert "runtime" not in manifest
    assert manifest["assignment"]["counts"] == cfg.profiles
    path.write_text(yaml.safe_dump(raw, sort_keys=True))
    assert rows == allocate(load_config(path))
    raw["dataset"]["random_seed"] = 99
    path.write_text(yaml.safe_dump(raw))
    assert rows != allocate(load_config(path))


def test_r1_reference_checksum(tmp_path: Path) -> None:
    generate(load_config(DEFAULT), tmp_path)
    assert hashlib.sha256((tmp_path / "users.csv").read_bytes()).hexdigest() == (
        "55bbaeeb046bc311930b3dad4862c466271e0b9c9cc1e16ad800866b0b85aa1e"
    )
