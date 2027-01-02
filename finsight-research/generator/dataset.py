"""Stream one user-month at a time and publish only validated output."""

import csv
import hashlib
import json
from contextlib import ExitStack
from datetime import date
from pathlib import Path
from tempfile import TemporaryDirectory
from time import perf_counter

from .behaviour import Behaviour, INCOME, month
from .config import Config

TX = "transaction_id user_id profile transaction_date amount_paise transaction_type category subcategory merchant_id payment_method is_recurring is_anomaly event_id fictional".split()
SUMMARY = "user_id profile month total_income_paise total_expenses_paise net_cash_flow_paise savings_paise transaction_count".split()
EVENT = "event_id user_id event_type event_date amount_paise severity description_code".split()
TABLES = {
    "transactions.csv": TX,
    "monthly_summary.csv": SUMMARY,
    "financial_events.csv": EVENT,
}


def ranges(config: Config) -> dict:
    start = date.fromisoformat(config.behaviour["start_date"])
    result = {}
    for key, length in config.split.items():
        end = month(start, length)
        result[key] = [start.isoformat(), end.isoformat()]
        start = end
    return result


def write_tables(config: Config, users: list[tuple[str, str]], folder: Path) -> None:
    with ExitStack() as stack:
        writers = []
        for filename, fields in TABLES.items():
            writer = csv.writer(
                stack.enter_context(
                    (folder / filename).open("w", encoding="utf-8", newline="")
                ),
                lineterminator="\n",
            )
            writer.writerow(fields)
            writers.append(writer)
        transactions, summaries, events = writers
        for uid, profile in users:
            for first, rows, budget in Behaviour(config, uid, profile).batches():
                income = expenses = savings = 0
                period = first.isoformat()[:7]
                for i, row in enumerate(rows, 1):
                    suffix = f"{uid}-{period}-{i}"
                    event = "E-" + suffix
                    credit = row.category in INCOME
                    if credit:
                        income += row.amount
                    else:
                        expenses += row.amount
                    if row.category == "savings":
                        savings += row.amount
                    transactions.writerow(
                        (
                            "T-" + suffix,
                            uid,
                            profile,
                            row.day,
                            row.amount,
                            "income" if credit else "expense",
                            row.category,
                            row.detail,
                            f"M-{uid}-{row.party}",
                            row.method,
                            str(row.recurring).lower(),
                            "false",
                            event,
                            "true",
                        )
                    )
                    kind = row.category
                    if (
                        kind == "project"
                        and row.day.isoformat() > row.detail.split("_due_")[1]
                    ):
                        kind = "delayed_payment"
                    events.writerow(
                        (
                            event,
                            uid,
                            kind,
                            row.day,
                            row.amount,
                            "high" if kind == "emergency" else "info",
                            row.detail,
                        )
                    )
                if budget and expenses - savings > budget:
                    events.writerow(
                        (
                            f"B-{uid}-{period}",
                            uid,
                            "budget_overrun",
                            rows[-1].day,
                            expenses - savings - budget,
                            "warning",
                            f"limit_{budget}",
                        )
                    )
                summaries.writerow(
                    (
                        uid,
                        profile,
                        period,
                        income,
                        expenses,
                        income - expenses,
                        savings,
                        len(rows),
                    )
                )


def checksum(path: Path) -> str:
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def generate_dataset(config: Config, output: Path) -> dict:
    from .engine import generate
    from .validation import validate

    if not config.behaviour:
        raise ValueError("R2 requires a behaviour section")
    output.mkdir(parents=True, exist_ok=True)
    start = perf_counter()
    with TemporaryDirectory(dir=output) as tmp:
        folder = Path(tmp)
        manifest = generate(config, folder)
        with (folder / "users.csv").open() as f:
            users = [(r["user_id"], r["profile"]) for r in csv.DictReader(f)]
        write_tables(config, users, folder)
        elapsed = perf_counter() - start
        report = validate(config, folder)
        report_path = folder / "validation_report.json"
        report_path.write_text(json.dumps(report, indent=2) + "\n")
        manifest.update(
            milestone="R2",
            split_start_end_exclusive=ranges(config),
            sha256={p.name: checksum(p) for p in sorted(folder.glob("*.csv"))},
            validation=report,
            performance={
                "generation_seconds": round(elapsed, 4),
                "transactions_per_second": round(report["transactions"] / elapsed, 2),
                "validation_and_hashing_seconds": round(
                    perf_counter() - start - elapsed, 4
                ),
            },
        )
        (folder / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
        for name in ["users.csv", *TABLES, "validation_report.json", "manifest.json"]:
            (folder / name).replace(output / name)
    return manifest
