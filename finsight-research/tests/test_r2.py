import csv
import json
from dataclasses import replace
from datetime import date
from pathlib import Path

import pytest
import yaml

from generator.config import Config, ConfigError, load_config
from generator.behaviour import Behaviour, scale
from generator.dataset import generate_dataset, checksum, ranges
from generator.validation import validate

DEFAULT = Path(__file__).resolve().parents[1] / "config/default_config.yaml"


@pytest.fixture
def config() -> Config:
    c = load_config(DEFAULT)
    return replace(
        c, users=4, profiles=dict.fromkeys(c.profiles, 1), minimum_transactions=1
    )


def records(config: Config, p: str, uid: str = "SYN-00000001") -> list:
    return [r for _, batch, _ in Behaviour(config, uid, p).batches() for r in batch]


@pytest.mark.parametrize(
    ("profile", "required"),
    [
        (
            "personal",
            "salary savings utilities groceries rent transportation healthcare shopping subscriptions education entertainment bonus",
        ),
        (
            "business",
            "customer_revenue service_revenue payroll office_rent utilities supplier marketing equipment taxes operations",
        ),
        (
            "freelancer",
            "project advance software_subscriptions internet equipment workspace professional_services taxes personal_expenses",
        ),
        (
            "merchant",
            "cash_sale digital_sale refund inventory supplier rent salaries electricity operating_costs",
        ),
    ],
)
def test_profiles(config: Config, profile: str, required: str) -> None:
    rows = records(config, profile)
    assert set(required.split()) <= {r.category for r in rows}
    assert all(type(r.amount) is int and r.amount > 0 for r in rows)
    assert all(date(2025, 1, 1) <= r.day < date(2027, 1, 1) for r in rows)
    assert [r.day for r in rows] == sorted(r.day for r in rows)
    for category, (_, day) in config.behaviour[profile]["bills"].items():
        assert [r.day.day for r in rows if r.category == category and r.recurring] == [
            day
        ] * 24


def test_personal(config: Config) -> None:
    config.behaviour.update(emergency_bp=10000, loan_bp=10000)
    rows = records(config, "personal")
    for cat in ["salary", "emergency", "loan", "savings"]:
        assert sum(r.category == cat for r in rows) == 24
    assert [scale(r.amount, 1400) for r in rows if r.category == "salary"] == [
        r.amount for r in rows if r.category == "savings"
    ]
    assert scale(2**60 + 1, 10000) == 2**60 + 1
    assert scale(1, 5000) == 1


@pytest.mark.parametrize("chance,scenario", [(0, "growth"), (10000, "decline")])
def test_trend(config: Config, chance: int, scenario: str) -> None:
    config.behaviour["business"]["decline_probability_bp"] = chance
    rows = records(config, "business")
    assert {r.detail for r in rows if r.category.endswith("_revenue")} == {scenario}


@pytest.mark.parametrize("delay", [0, 10000])
def test_due_dates(config: Config, delay: int) -> None:
    config.behaviour["freelancer"].update(delay_bp=delay, advance_probability_bp=10000)
    rows = records(config, "freelancer")
    advances = {r.detail: r for r in rows if r.category == "advance"}
    assert len({r.party for r in advances.values()}) > 1
    for r in rows:
        if r.category == "project":
            code, due = r.detail.split("_due_")
            lag = (r.day - date.fromisoformat(due)).days
            assert lag > 0 if delay else lag == 0
            assert r.party == advances[code].party
            assert (
                scale(r.amount + advances[code].amount, 2500) == advances[code].amount
            )


def test_daily_sales_and_refunds(config: Config) -> None:
    config.behaviour["merchant"]["refund_bp"] = 10000
    rows = records(config, "merchant")
    sales = {r.detail: r for r in rows if r.category.endswith("_sale")}
    assert len({r.day for r in sales.values()}) == 730
    assert not any(r.category in {"inventory", "supplier"} for r in rows)
    for r in rows:
        if r.category == "refund":
            original = sales.pop(r.detail)
            assert (r.amount, r.method, r.day) == (
                original.amount,
                original.method,
                original.day,
            )
    assert not sales


def test_stream_isolation(config: Config) -> None:
    original = records(config, "personal")
    records(config, "personal", "SYN-00000002")
    assert records(config, "personal") == original
    config.behaviour["emergency_bp"] = 10000
    assert [r for r in original if r.category != "emergency"] == [
        r for r in records(config, "personal") if r.category != "emergency"
    ]


def test_export(config: Config, tmp_path: Path) -> None:
    first = generate_dataset(config, tmp_path)
    assert first == json.loads((tmp_path / "manifest.json").read_text())
    assert first["configuration"] == config.as_mapping()
    assert first["validation"] == json.loads(
        (tmp_path / "validation_report.json").read_text()
    )
    assert ranges(config) == {
        "training": ["2025-01-01", "2026-05-01"],
        "validation": ["2026-05-01", "2026-09-01"],
        "testing": ["2026-09-01", "2027-01-01"],
    }
    assert first["sha256"] == {f.name: checksum(f) for f in tmp_path.glob("*.csv")}
    assert first["sha256"] == generate_dataset(config, tmp_path)["sha256"]

    def rows(name: str) -> list[dict]:
        with (tmp_path / name).open() as f:
            return list(csv.DictReader(f))

    users = {r["user_id"]: r["profile"] for r in rows("users.csv")}
    tx = rows("transactions.csv")
    assert len({r["transaction_id"] for r in tx}) == len(tx)
    assert all(
        users[r["user_id"]] == r["profile"]
        and r["fictional"] == "true"
        and r["is_anomaly"] == "false"
        for r in tx
    )
    assert all(
        r["transaction_type"] == "expense" for r in tx if r["category"] == "refund"
    )
    summaries = rows("monthly_summary.csv")
    assert len(summaries) == 96
    for r in summaries:
        group = [
            t
            for t in tx
            if t["user_id"] == r["user_id"]
            and t["transaction_date"].startswith(r["month"])
        ]
        income = sum(
            int(t["amount_paise"]) for t in group if t["transaction_type"] == "income"
        )
        total = sum(int(t["amount_paise"]) for t in group)
        assert [
            int(r[k])
            for k in (
                "transaction_count",
                "total_income_paise",
                "total_expenses_paise",
                "net_cash_flow_paise",
            )
        ] == [len(group), income, total - income, 2 * income - total]
    assert {"delayed_payment", "budget_overrun"} <= {
        r["event_type"] for r in rows("financial_events.csv")
    }


def test_minimum(config: Config, tmp_path: Path) -> None:
    with pytest.raises(ValueError, match="minimum_transactions"):
        generate_dataset(replace(config, minimum_transactions=500000), tmp_path)
    assert not list(tmp_path.iterdir())


@pytest.mark.parametrize(
    ("table", "column", "bad"),
    [
        ("transactions", 0, "duplicate"),
        ("transactions", 1, "missing"),
        ("transactions", 3, "2027-01-01"),
        ("transactions", 4, "-1"),
        ("transactions", 4, "1.2"),
        ("transactions", 5, "unknown"),
        ("transactions", 6, "invalid"),
        ("transactions", 7, ""),
        ("transactions", 13, "false"),
        ("transactions", 11, "true"),
        ("financial_events", 4, "0"),
        ("monthly_summary", 5, "0"),
        ("users", 0, "unknown"),
    ],
)
def test_reject_corruption(
    config: Config, tmp_path: Path, table: str, column: int, bad: str
) -> None:
    generate_dataset(config, tmp_path)
    path = tmp_path / (table + ".csv")
    with path.open() as f:
        rows = list(csv.reader(f))
    rows[1][column] = rows[2][column] if bad == "duplicate" else bad
    with path.open("w", newline="") as f:
        csv.writer(f).writerows(rows)
    with pytest.raises(ValueError):
        validate(config, tmp_path)


@pytest.mark.parametrize(
    ("key", "value"),
    [
        ("start_date", "2025-01-02"),
        ("loan_day", 29),
        ("emergency_bp", 10001),
        ("gamma_shape", 0),
        ("merchant", None),
    ],
)
def test_parameters(tmp_path: Path, key: str, value: object) -> None:
    raw = yaml.safe_load(DEFAULT.read_text())
    raw["behaviour"][key] = value
    path = tmp_path / "bad.yaml"
    path.write_text(yaml.safe_dump(raw))
    with pytest.raises(ConfigError):
        load_config(path)


def test_legacy_config(tmp_path: Path) -> None:
    raw = yaml.safe_load(DEFAULT.read_text())
    del raw["behaviour"]
    path = tmp_path / "legacy.yaml"
    path.write_text(yaml.safe_dump(raw))
    legacy = load_config(path)
    assert legacy.as_mapping() == raw
    assert legacy.behaviour is None


def test_leap_calendar_and_short_months(config: Config, tmp_path: Path) -> None:
    config.behaviour["start_date"] = "2024-02-01"
    cfg = replace(config, months=3, split=dict(training=1, validation=1, testing=1))
    result = generate_dataset(cfg, tmp_path)["validation"]
    assert (result["first_date"], result["last_date"]) == ("2024-02-01", "2024-04-30")
    assert sum(result["split_counts"].values()) == result["transactions"]
    assert date(2024, 2, 29) in {r.day for r in records(cfg, "merchant")}


def test_replenishment(config: Config) -> None:
    sales = cost = 0
    for r in records(config, "merchant"):
        if r.category.endswith("_sale"):
            sales += r.amount
        elif r.category == "refund":
            sales -= r.amount
        elif r.category == "inventory":
            cost = r.amount
        elif r.category == "supplier":
            assert cost + r.amount == scale(sales, 5700)
            sales = cost = 0
    assert sales == 0
