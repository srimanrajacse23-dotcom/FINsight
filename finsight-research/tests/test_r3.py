"""End-to-end checks use disposable R2 fixtures only, never the study exports."""

import csv
import json
from dataclasses import replace
from collections import Counter
import pytest
import yaml
from experiments.verify_r3 import verify
from generator.config import ConfigError, load_config
from generator.dataset import generate_dataset, checksum
from generator.anomaly.pipeline import ROOT, run, baseline, audit, hashes
from generator.anomaly.plan import BLOCKS, load_plan, schedule, quotas
from generator.anomaly.features import FEATURES, features, feature_key
from generator.anomaly.injection import enrich, quantile
from generator.engine import allocate


@pytest.fixture(scope="module")
def study(tmp_path_factory):
    tmp = tmp_path_factory.mktemp("research")
    c = load_config(ROOT / "config/default_config.yaml")
    cfg = replace(
        c, users=8, profiles=dict.fromkeys(c.profiles, 2), minimum_transactions=1
    )
    generate_dataset(cfg, tmp)
    plan = load_plan(ROOT / "config/r3.yaml")
    plan.update(tolerance_bp=12, prevalence_bp=[200])
    return tmp, cfg, plan, baseline(tmp, cfg)


def read(path):
    with path.open() as stream:
        return list(csv.DictReader(stream))


def test_replay(study, tmp_path):
    base, cfg, plan, reference = study
    first = run(base, cfg, plan, 200, reference, tmp_path / "first")
    second = run(base, cfg, plan, 200, reference, tmp_path / "again")
    other = run(base, cfg, {**plan, "seed": 99}, 200, reference, tmp_path / "other")
    assert (
        verify(
            tmp_path / "first" / "bp_200",
            reference["sha256"],
            tmp_path / "again" / "bp_200",
        )
        == first
    )
    assert first["sha256"] == second["sha256"]
    assert first["sha256"]["transactions.csv"] != other["sha256"]["transactions.csv"]
    assert first["baseline_reference"]["sha256"] == hashes(base)
    assert abs(first["prevalence"] * 10000 - 200) <= plan["tolerance_bp"]
    assert first["normal"] == reference["transactions"]
    assert all(v["anomalies"] for v in first["profiles"].values())
    assert all(first["types"].values())
    out = tmp_path / "first/bp_200"
    assert all(
        checksum(out / name) == digest for name, digest in first["sha256"].items()
    )
    assert json.loads((out / "manifest.json").read_text()) == first
    with pytest.raises(FileExistsError):
        run(base, cfg, plan, 200, reference, tmp_path / "first")


def test_truth(study, tmp_path):
    base, cfg, plan, ref = study
    run(base, cfg, plan, 200, ref, tmp_path)
    out = tmp_path / "bp_200"
    original = {r["transaction_id"]: r for r in read(base / "transactions.csv")}
    tx = read(out / "transactions.csv")
    labels = read(out / "anomaly_labels.csv")
    feat = read(out / "features.csv")
    assert len({r["transaction_id"] for r in labels}) == len(tx) == len(labels)
    assert len({r["feature_key"] for r in feat}) == len(tx)
    assert not set(tx[0]) & {"is_anomaly", "event_id", "anomaly_type"}
    groups = Counter()
    for t, truth, f in zip(tx, labels, feat, strict=True):
        tid = t["transaction_id"]
        assert tid == truth["transaction_id"]
        assert tid.startswith(f"T-{t['user_id']}-{t['transaction_date'][:7]}-")
        assert tid.split("-")[-1].isdecimal()
        assert f["feature_key"] == truth["feature_key"] == feature_key(tid)
        day = t["transaction_date"]
        assert t["partition"] == (
            "training"
            if day < "2026-05-01"
            else "validation"
            if day < "2026-09-01"
            else "testing"
        )
        kind = truth["anomaly_type"]
        if tid in original:
            assert truth["is_anomaly"] == "0" and kind == "none"
            assert all(t[k] == original[tid][k] for k in t if k != "partition")
            continue
        assert day >= "2025-04-01"
        assert truth["is_anomaly"] == "1" and kind in BLOCKS
        groups[kind, truth["group_id"]] += 1
        source = original[truth["related_transaction_id"]]
        assert source["user_id"] == t["user_id"]
        if kind == "duplicate":
            assert all(
                source[k] == t[k] for k in t if k not in {"transaction_id", "partition"}
            )
        else:
            assert source["transaction_date"][:7] < day[:7]
        if kind in {"amount", "recurring"}:
            assert t["amount_paise"] != source["amount_paise"]
        if kind == "recurring":
            assert t["is_recurring"] == "true"
        if kind == "unusual_category":
            assert t["category"] != source["category"]
        if kind == "merchant_activity":
            assert t["profile"] == "merchant" and t["category"].endswith("_sale")
    assert all(n == BLOCKS[kind] for (kind, _), n in groups.items())


@pytest.mark.parametrize(
    ("file", "column", "value"),
    [
        ("anomaly_labels", "anomaly_type", "bad"),
        ("anomaly_labels", "transaction_id", "duplicate"),
        ("anomaly_labels", "related_transaction_id", "missing"),
        ("transactions", "amount_paise", "0"),
        ("transactions", "partition", "testing"),
        ("features", "prior_count", "999"),
        ("features", "amount_paise", ""),
        ("anomaly_labels", "is_anomaly", "drop"),
    ],
)
def test_corruption(study, tmp_path, file, column, value):
    base, cfg, plan, ref = study
    run(base, cfg, plan, 200, ref, tmp_path)
    out = tmp_path / "bp_200"
    path = out / (file + ".csv")
    with path.open() as f:
        rows = list(csv.reader(f))
    i = rows[0].index(column)
    if value == "drop":
        rows.pop()
    elif value == "duplicate":
        rows[1][i] = rows[2][i]
    else:
        rows[1][i] = value
    with path.open("w", newline="") as f:
        csv.writer(f).writerows(rows)
    with pytest.raises(ValueError):
        audit(out, base, cfg, plan, 200, ref["transactions"])


def test_causal_features():
    def row(day, value):
        return [
            "id" + day,
            "u",
            "p",
            day,
            str(value),
            "expense",
            "food",
            "x",
            "m",
            "digital",
            "false",
            "false",
        ]

    rows = [
        row("2025-04-30", 10),
        row("2025-04-30", 30),
        row("2025-05-01", 50),
        row("2025-06-01", 70),
    ]
    before = list(features(rows))
    rows[-1][4] = "100000"
    rows[-1][11] = "true"
    assert before[:-1] == list(features(rows))[:-1]
    data = [dict(zip(FEATURES, x, strict=True)) for x in before]
    assert data[0]["previous_gap_days"] == -1
    assert data[0]["prior_count"] == data[1]["prior_count"] == 0
    assert data[2]["prior_sd_paise"] == 10
    assert data[2]["prior_median_paise"] == data[2]["prior_mean_paise"] == 20
    assert data[2]["previous_day_count"] == 2
    assert data[2]["previous_30d_expense_paise"] == 40
    assert data[3]["previous_30d_count"] == 0
    assert data[3]["prior_count"] == 3
    assert not set(FEATURES) & {
        "is_anomaly",
        "anomaly_type",
        "transaction_id",
        "injection_seed",
        "event_id",
        "profile",
        "partition",
        "user_id",
        "injection_method",
        "related_transaction_id",
        "group_id",
    }


def test_statistical_mechanisms(study):
    base, cfg, plan, ref = study
    slots = schedule(cfg, plan, 200, allocate(cfg), ref["transactions"])
    by_user = {}
    with (base / "transactions.csv").open() as f:
        stream = csv.reader(f)
        next(stream)
        for r in stream:
            by_user.setdefault(r[1], []).append(r)
    for uid, raw in by_user.items():
        rows, truth = enrich(raw, slots[uid], plan, 200)
        for row in rows:
            if row[0] not in truth:
                continue
            proof = truth[row[0]]
            history = [r for r in raw if r[3][:7] < row[3][:7]]
            pool = [r for r in history if r[6] == row[6]]
            if proof.kind in ("frequency", "merchant_activity"):
                if proof.kind == "merchant_activity":
                    pool = [r for r in history if r[6].endswith("_sale")]
                assert BLOCKS[proof.kind] > quantile(
                    list(Counter(r[3] for r in pool).values()), 95
                )
            if proof.kind == "unusual_category":
                count = sum(
                    r[5] == "expense" and r[6] not in ("refund", "savings")
                    for r in history
                )
                assert len(pool) * 10000 <= count * plan["rare_max_bp"]
            if proof.kind in ("amount", "recurring"):
                amounts = [int(r[4]) for r in pool]
                assert int(row[4]) < quantile(amounts, 25) or int(row[4]) > quantile(
                    amounts, 75
                )


@pytest.mark.parametrize(
    ("key", "bad"),
    [
        ("seed", False),
        ("warmup_months", 0),
        ("rare_max_bp", 10000),
        ("prevalence_bp", [0]),
        ("prevalence_bp", [50, 50]),
        ("profile_weights", {}),
        ("type_weights", None),
    ],
)
def test_invalid_plans(tmp_path, key, bad):
    plan = load_plan(ROOT / "config/r3.yaml")
    plan[key] = bad
    path = tmp_path / "bad.yml"
    path.write_text(yaml.safe_dump(plan))
    with pytest.raises(ConfigError):
        load_plan(path)


def test_reference_guard(study, tmp_path):
    base, cfg, plan, ref = study
    for name in ref["sha256"]:
        (tmp_path / name).write_bytes((base / name).read_bytes())
    with (tmp_path / "transactions.csv").open("a") as f:
        f.write("extra")
    with pytest.raises(ValueError, match="checksum"):
        baseline(tmp_path, cfg)
    assert quotas(9, {"x": 1, "y": 2}) == {"x": 3, "y": 6}


def test_controlled_rates(study):
    base, cfg, plan, ref = study
    plan = load_plan(ROOT / "config/r3.yaml")
    for rate in plan["prevalence_bp"]:
        allocation = schedule(cfg, plan, rate, allocate(cfg), ref["transactions"])
        for months in allocation.values():
            assert min(months) >= plan["warmup_months"]
    assert schedule(cfg, plan, 50, allocate(cfg), ref["transactions"]) != schedule(
        cfg, plan, 100, allocate(cfg), ref["transactions"]
    )


def test_isolated_user_features():
    first = [
        "a",
        "user",
        "merchant",
        "2025-05-01",
        "100",
        "expense",
        "operating_costs",
        "x",
        "m",
        "cash",
        "false",
        "false",
    ]
    second = first.copy()
    second[0] = "b"
    second[3] = "2025-05-02"
    sample = list(features([first, second]))
    first[11] = "true"
    assert list(features([first, second])) == sample
    assert dict(zip(FEATURES, sample[1], strict=True))["previous_day_count"] == 1


def test_rate_tolerance(study, tmp_path):
    base, cfg, plan, ref = study
    plan = {**plan, "prevalence_bp": [1], "tolerance_bp": 0}
    with pytest.raises(ValueError, match="prevalence tolerance"):
        run(base, cfg, plan, 1, ref, tmp_path)
    assert not list(tmp_path.iterdir())
