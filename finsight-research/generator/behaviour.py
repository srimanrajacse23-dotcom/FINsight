"""User-local, month-batched fictional cash movements. All money is integer paise."""

import math
from calendar import monthrange
from datetime import date, timedelta
from typing import Iterator, NamedTuple

import numpy as np

from .config import Config
from .random_manager import RandomManager

BP = 10000
INCOME = {
    "salary",
    "bonus",
    "customer_revenue",
    "service_revenue",
    "project",
    "advance",
    "cash_sale",
    "digital_sale",
}


def scale(amount: int, *factors: int) -> int:
    """Apply integer basis-point factors with one half-up rounding."""
    divisor = BP ** len(factors)
    return (amount * math.prod(factors) + divisor // 2) // divisor


def month(start: date, offset: int) -> date:
    year, m = divmod(start.year * 12 + start.month - 1 + offset, 12)
    return date(year, m + 1, 1)


class Movement(NamedTuple):
    day: date
    category: str
    amount: int
    detail: str
    party: str
    method: str
    recurring: bool


class Behaviour:
    def __init__(self, config: Config, uid: str, profile: str):
        self.uid = uid
        self.profile = profile
        self.b = config.behaviour
        self.p = self.b[profile]
        self.start = date.fromisoformat(self.b["start_date"])
        self.end = month(self.start, config.months)
        self.manager = RandomManager(config.random_seed)
        self.streams: dict[str, np.random.Generator] = {}
        self.size = self.log_factor("size", self.b["user_scale_sigma_bp"])
        self.prices = BP
        self.pending: list[Movement] = []
        self.loan = self.chance("loan", self.b["loan_bp"])

    def rng(self, key: str) -> np.random.Generator:
        if key not in self.streams:
            self.streams[key] = self.manager.stream(self.uid, key)
        return self.streams[key]

    def chance(self, key: str, bp: int) -> bool:
        return int(self.rng(key).integers(BP)) < bp

    def log_factor(self, key: str, sigma: int) -> int:
        return max(1, round(self.rng(key).lognormal(0, sigma / BP) * BP))

    def add(
        self,
        day: date,
        cat: str,
        amount: int,
        detail: str = "",
        party: str = "",
        method: str = "",
        recurring: bool = False,
    ) -> None:
        if not self.start <= day < self.end or amount <= 0:
            raise ValueError(f"invalid {cat} movement for {self.uid} on {day}")
        if not method:
            method = (
                "digital"
                if self.chance("method/" + cat, self.b["digital_bp"])
                else "cash"
            )
        self.pending.append(
            Movement(day, cat, amount, detail or cat, party or cat, method, recurring)
        )

    def random_day(self, key: str) -> date:
        return self.first.replace(
            day=int(self.rng("date/" + key).integers(1, self.days + 1))
        )

    def normal_factor(self, key: str, sigma: int) -> int:
        return max(1, round(self.rng(key).normal(BP, sigma)))

    def common(self) -> None:
        for cat, (base, day) in sorted(self.p["bills"].items()):
            self.add(
                self.first.replace(day=day),
                cat,
                scale(base, self.size, self.prices),
                method="digital",
                recurring=True,
            )
        if self.loan and self.profile in ("personal", "business"):
            self.add(
                self.first.replace(day=self.b["loan_day"]),
                "loan",
                scale(self.b["loan_paise"], self.size),
                method="digital",
                recurring=True,
            )
        for cat, (base, rate) in sorted(self.p["purchases"].items()):
            for _ in range(self.rng("count/" + cat).poisson(rate * self.season / BP)):
                factor = self.log_factor("amount/" + cat, self.b["purchase_sigma_bp"])
                self.add(
                    self.random_day(cat),
                    cat,
                    scale(base, self.size, self.prices, factor),
                )

    def personal(self) -> None:
        p = self.p
        day = self.first.replace(day=p["salary_day"])
        salary = scale(
            p["salary_paise"],
            self.size,
            self.normal_factor("salary", p["variation_bp"]),
        )
        self.add(day, "salary", salary, method="digital", recurring=True)
        saving = scale(salary, p["savings_bp"])
        if saving:
            self.add(day, "savings", saving, method="digital", recurring=True)
        if self.chance("bonus", p["bonus_bp"]):
            self.add(
                self.random_day("bonus"),
                "bonus",
                scale(
                    p["bonus_paise"],
                    self.size,
                    self.log_factor("bonus_size", self.b["purchase_sigma_bp"]),
                ),
            )
        if self.chance("emergency", self.b["emergency_bp"]):
            shape = self.b["gamma_shape"]
            factor = max(1, round(self.rng("emergency_size").gamma(shape, BP / shape)))
            self.add(
                self.random_day("emergency"),
                "emergency",
                scale(self.b["emergency_paise"], self.prices, factor),
            )

    def business(self) -> None:
        p = self.p
        if self.first == self.start:
            self.change = (
                -p["decline_bp"]
                if self.chance("decline", p["decline_probability_bp"])
                else p["growth_bp"]
            )
            self.trend = BP
        shock = self.normal_factor("revenue_shock", p["volatility_bp"])
        for cat, (base, rate) in sorted(p["revenue"].items()):
            for _ in range(self.rng("count/" + cat).poisson(rate)):
                factor = self.log_factor("amount/" + cat, self.b["purchase_sigma_bp"])
                self.add(
                    self.random_day(cat),
                    cat,
                    scale(base, self.size, self.trend, self.season, shock, factor),
                    "decline" if self.change < 0 else "growth",
                    method="digital",
                )
        self.trend = scale(self.trend, BP + self.change)

    def freelancer(self) -> None:
        p = self.p
        for j in range(self.rng("projects").poisson(p["projects"])):
            day = self.random_day("project")
            code = f"job-{self.first:%Y%m}-{j}"
            client = f"client-{self.rng('client').integers(p['clients']) + 1}"
            fee = scale(
                p["fee_paise"],
                self.size,
                self.log_factor("fee", self.b["purchase_sigma_bp"]),
            )
            advance = (
                scale(fee, p["advance_bp"])
                if self.chance("advance", p["advance_probability_bp"])
                else 0
            )
            if advance:
                self.add(day, "advance", advance, code, client, "digital")
            due = day + timedelta(days=p["terms_days"])
            delay = (
                int(self.rng("days_late").geometric(1 / p["mean_delay_days"]))
                if self.chance("late", p["delay_bp"])
                else 0
            )
            paid = due + timedelta(days=delay)
            # A receivable beyond the observation horizon is not a cash transaction.
            if paid < self.end:
                self.add(
                    paid,
                    "project",
                    fee - advance,
                    f"{code}_due_{due.isoformat()}",
                    client,
                    "digital",
                )

    def merchant(self) -> None:
        p = self.p
        for d in range(1, self.days + 1):
            day = self.first.replace(day=d)
            net = 0
            for j in range(
                1 + self.rng("sales").poisson(p["daily_extra_sales"] * self.season / BP)
            ):
                amount = scale(
                    p["ticket_paise"],
                    self.size,
                    self.prices,
                    self.log_factor("ticket", self.b["purchase_sigma_bp"]),
                )
                method = (
                    "digital" if self.chance("tender", self.b["digital_bp"]) else "cash"
                )
                ref = f"sale-{day:%Y%m%d}-{j}"
                self.add(day, method + "_sale", amount, ref, "buyer", method)
                if self.chance("return", p["refund_bp"]):
                    self.add(day, "refund", amount, ref, "buyer", method)
                else:
                    net += amount
            self.turnover += net
            self.elapsed += 1
            if self.elapsed == p["reorder_days"] or day == self.end - timedelta(days=1):
                cost = scale(self.turnover, p["cost_bp"])
                supplier = scale(cost, p["supplier_share_bp"])
                for cat, value in [
                    ("inventory", cost - supplier),
                    ("supplier", supplier),
                ]:
                    if value:
                        self.add(day, cat, value, "replenishment", method="digital")
                self.turnover = self.elapsed = 0

    def batches(self) -> Iterator[tuple[date, list[Movement], int]]:
        self.turnover = self.elapsed = 0
        self.first = self.start
        while self.first < self.end:
            self.days = monthrange(self.first.year, self.first.month)[1]
            angle = math.tau * (self.first.month - self.b["peak_month"]) / 12
            self.season = BP + round(self.b["seasonal_bp"] * math.cos(angle))
            self.common()
            getattr(self, self.profile)()
            following = month(self.first, 1)
            current = sorted(
                (x for x in self.pending if x.day < following), key=lambda x: x.day
            )
            self.pending = [x for x in self.pending if x.day >= following]
            budget = (
                scale(self.p["budget_paise"], self.size)
                if self.profile == "personal"
                else 0
            )
            yield self.first, current, budget
            self.first = following
            self.prices = scale(self.prices, BP + self.b["inflation_bp"])
