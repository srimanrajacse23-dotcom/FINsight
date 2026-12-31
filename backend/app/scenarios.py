"""Read-only worksheet projections. Paise, basis points and month-end deposits."""

from .repository import require

extra = {
    "personal": {
        "Net worth": (
            "Snapshot",
            "Cash",
            "Investments",
            "Property",
            "Other assets",
            "Loans",
            "Other debts",
        ),
        "Investment benchmark": (
            "Asset",
            "Original investment",
            "Current value",
            "Benchmark gain %",
        ),
        "Gold accumulation": (
            "Plan",
            "Monthly deposit",
            "Months",
            "Assumed price per gram",
            "Future price per gram",
        ),
        "Warranty": ("Item", "Purchase date", "Expiry date", "Purchase price"),
        "Financial milestone": (
            "Milestone",
            "Target",
            "Current savings",
            "Target date",
        ),
        "Life change": (
            "Scenario",
            "Cash",
            "Monthly income",
            "Monthly expenses",
            "Income lost",
            "Added expense",
            "One-off expense",
            "Months",
        ),
        "Group split": ("Expense", "Total paid", "People"),
        "Emergency reserve": (
            "Fund",
            "Monthly essentials",
            "Months",
            "Already saved",
            "Monthly deposit",
        ),
        "Household budget": (
            "Household",
            "First income",
            "Second income",
            "Essentials",
            "Debt payments",
            "Savings",
        ),
        "Savings challenge": ("Challenge", "Target", "Weeks", "Already saved"),
        "Credit usage": ("Card alias", "Limit", "Outstanding", "Target utilisation %"),
        "Recurring investment": (
            "Asset",
            "Opening amount",
            "Monthly deposit",
            "Annual return %",
            "Inflation %",
            "Years",
        ),
        "Retirement": (
            "Plan",
            "Monthly living cost",
            "Years to retirement",
            "Inflation %",
            "Withdrawal %",
            "Current portfolio",
            "Annual return %",
            "Monthly deposit",
        ),
        "Debt strategies": (
            "Plan",
            "First balance",
            "First APR %",
            "Second balance",
            "Second APR %",
            "Monthly payment",
        ),
    },
    "business": {
        "Break even": (
            "Product",
            "Fixed costs",
            "Unit price",
            "Variable cost",
            "Expected units",
        ),
        "Cash runway": (
            "Scenario",
            "Available cash",
            "Monthly receipts",
            "Monthly costs",
            "New monthly cost",
            "Upfront cost",
        ),
        "Working capital": (
            "Period",
            "Cash",
            "Receivables",
            "Inventory",
            "Short term liabilities",
        ),
    },
    "freelancer": {
        "Client risk": (
            "Client",
            "Total earnings",
            "Client earnings",
            "Cash buffer",
            "Monthly essentials",
            "Other monthly income",
        ),
        "Capacity": (
            "Period",
            "Available hours",
            "Billable hours",
            "Hours remaining",
            "Weekly capacity",
            "Revenue",
            "Expenses",
        ),
    },
    "merchant": {
        "Supplier comparison": (
            "Product",
            "Units",
            "First quote per unit",
            "First shipping",
            "Second quote per unit",
            "Second shipping",
        ),
        "Price change": (
            "Product",
            "Current price",
            "Current units",
            "New price",
            "New units",
            "Unit cost",
        ),
    },
}
examples = {
    "Net worth": ["Household", 3000000, 4500000, 0, 1500000, 2000000, 50000],
    "Investment benchmark": ["Index fund", 500000, 570000, 900],
    "Gold accumulation": ["12 monthly deposits", 500000, 12, 1000000, 1050000],
    "Life change": ["Moving home", 10000000, 6000000, 4000000, 0, 500000, 1800000, 6],
    "Group split": ["Dinner", 120001, 3],
    "Emergency reserve": ["Safety", 2000000, 6, 3000000, 500000],
    "Household budget": ["Home", 6000000, 3500000, 3000000, 500000, 1500000],
    "Savings challenge": ["Trip", 4000000, 20, 1000000],
    "Credit usage": ["Travel", 10000000, 4800000, 3000],
    "Recurring investment": ["Monthly fund", 500000, 250000, 700, 400, 10],
    "Retirement": ["Long term", 2500000, 25, 500, 400, 10000000, 800, 1500000],
    "Debt strategies": ["Two loans", 2000000, 1200, 4000000, 1800, 500000],
    "Break even": ["Workshop", 2500000, 120000, 70000, 60],
    "Cash runway": ["Hire", 10000000, 5000000, 4000000, 1500000, 1000000],
    "Working capital": ["Quarter", 2000000, 4000000, 3000000, 5000000],
    "Client risk": ["Sample client", 5000000, 3000000, 9000000, 3000000, 2000000],
    "Capacity": ["Week", 40, 30, 60, 20, 6000000, 1000000],
    "Supplier comparison": ["Tea", 50, 15000, 20000, 15500, 5000],
    "Price change": ["Tea", 18000, 150, 20000, 130, 11000],
}
counts = {
    "People",
    "Months",
    "Weeks",
    "Years",
    "Years to retirement",
    "Expected units",
    "Available hours",
    "Billable hours",
    "Hours remaining",
    "Weekly capacity",
    "Current units",
    "New units",
}


def ceil(a, b):
    require(b > 0, "Enter a positive duration or quantity")
    return (a + b - 1) // b


def project(opening, deposit, rate, inflation, years):
    require(1 <= years <= 70, "Choose 1–70 years")
    balance = opening
    for _ in range(years * 12):
        balance += deposit + (balance * rate + 60000) // 120000
        require(balance <= 40000000000000, "Projection exceeds limit")
    scale = (10000 + inflation) ** years
    return balance, (balance * 10000**years + scale // 2) // scale


def debt(v, highest):
    a, r, b, s, p = v
    balances = [a, b]
    rates = [r, s]
    total = 0
    for month in range(1, 601):
        interest = [(x * y + 60000) // 120000 for x, y in zip(balances, rates)]
        require(p > sum(interest), "Payment must cover both monthly interest charges")
        left = p - sum(interest)
        total += sum(interest)
        for i in sorted(range(2), key=lambda j: -rates[j] if highest else balances[j]):
            paid = min(left, balances[i])
            balances[i] -= paid
            left -= paid
        if not any(balances):
            return month, total
    require(False, "Increase payment to repay within 50 years")


def calculate(kind, values):
    v = values[1:]
    if kind == "Net worth":
        return {
            "Assets": sum(v[:4]),
            "Liabilities": sum(v[4:]),
            "Net worth": sum(v[:4]) - sum(v[4:]),
        }
    if kind == "Investment benchmark":
        cost, value, rate = v
        require(cost > 0, "Enter a cost basis")
        benchmark = cost + (cost * rate + 5000) // 10000
        return {
            "Benchmark value": benchmark,
            "Excess over benchmark": value - benchmark,
        }
    if kind == "Life change":
        cash, income, cost, lost, added, expense, n = v
        require(lost <= income and 1 <= n <= 840, "Check lost income and months")
        net = income - cost - lost - added
        return {
            "Immediate cash": cash - expense,
            "Monthly net": net,
            "End balance": cash - expense + n * net,
            "Change from baseline": -expense - n * (lost + added),
        }
    if kind == "Gold accumulation":
        deposit, n, price, future = v
        require(
            price and deposit and 1 <= n <= 840,
            "Check the price, contribution and months",
        )
        units = deposit * 1000 // price
        require(units, "Contribution must cover one milligram")
        remainder = (deposit * 1000 - units * price) * n
        end = (units * n * future + remainder + 500) // 1000
        return {
            "Milligrams": units * n,
            "Contributions": deposit * n,
            "Value including spare cash": end,
            "Gain or loss": end - deposit * n,
        }
    if kind == "Warranty":
        require(v[1] >= v[0], "Check expiry date")
        from datetime import date

        return {
            "Calendar days": (date.fromisoformat(v[1]) - date.fromisoformat(v[0])).days
        }
    if kind == "Financial milestone":
        require(v[0] > 0, "Enter a target")
        return {
            "Remaining": max(0, v[0] - v[1]),
            "Progress %": min(10000, v[1] * 10000 // v[0]),
        }
    if kind == "Group split":
        total, n = v
        require(
            2 <= n <= 100 and total >= n,
            "Use 2–100 people and at least one paise per person",
        )
        share, remainder = divmod(total, n)
        return {"Base share": share, "People paying one extra paise": remainder}
    if kind == "Emergency reserve":
        cost, n, saved, pay = v
        require(cost and 1 <= n <= 120, "Check monthly essentials and months")
        gap = max(0, cost * n - saved)
        return {"Reserve target": cost * n, "Shortfall": gap, "Months": ceil(gap, pay)}
    if kind == "Household budget":
        a, b, c, d, e = v
        return {"Unallocated": a + b - c - d - e}
    if kind == "Savings challenge":
        target, n, saved = v
        return {"Weekly deposit": ceil(max(0, target - saved), n)}
    if kind == "Credit usage":
        limit, due, target = v
        require(limit > 0, "Enter a positive limit")
        return {
            "Utilisation %": (due * 10000 + limit // 2) // limit,
            "Pay down to target": max(0, due - limit * target // 10000),
        }
    if kind == "Recurring investment":
        balance, real = project(*v)
        return {
            "Contributions": v[0] + v[1] * v[4] * 12,
            "Future value": balance,
            "Today’s value": real,
        }
    if kind == "Retirement":
        cost, n, inflation, withdrawal, start, rate, pay = v
        _, real = project(start, pay, rate, inflation, n)
        target = ceil(cost * 12 * 10000, withdrawal)
        return {
            "Target in today’s money": target,
            "Today’s value": real,
            "Shortfall": max(0, target - real),
        }
    if kind == "Debt strategies":
        require(v[0] and v[2], "Enter two outstanding balances")
        a, b = debt(v, False)
        c, d = debt(v, True)
        return {
            "Snowball months": a,
            "Snowball interest": b,
            "Avalanche months": c,
            "Avalanche interest": d,
        }
    if kind == "Break even":
        fixed, price, cost, n = v
        require(price > cost, "Price must exceed variable cost")
        return {
            "Break-even units": ceil(fixed, price - cost),
            "Operating result": n * (price - cost) - fixed,
        }
    if kind in ("Cash runway", "Client risk"):
        if kind == "Cash runway":
            cash, inc, cost, extra, initial = v
            cash -= initial
            net = inc - cost - extra
        else:
            gross, client, cash, cost, inc = v
            require(0 < gross and client <= gross, "Check earnings")
            net = inc - cost
        return {
            "Monthly net": net,
            "After 12 months": cash + net * 12,
            **({"Full months covered": max(0, cash) // -net} if net < 0 else {}),
            **(
                {"Client share %": (client * 10000 + gross // 2) // gross}
                if kind == "Client risk"
                else {}
            ),
        }
    if kind == "Working capital":
        return {"Net working capital": sum(v[:3]) - v[3]}
    if kind == "Capacity":
        available, hours, remaining, weekly, income, cost = v
        require(0 < hours <= available, "Check billable hours")
        return {
            "Billable %": hours * 10000 // available,
            "Weeks required": ceil(remaining, weekly),
            "Net per billable hour": (income - cost) // hours,
        }
    if kind == "Supplier comparison":
        n, a, b, c, d = v
        require(n > 0, "Enter units")
        return {
            "First landed cost": n * a + b,
            "Second landed cost": n * c + d,
            "Savings with second": n * (a - c) + b - d,
        }
    if kind == "Price change":
        a, n, b, m, c = v
        return {
            "New gross profit": (b - c) * m,
            "Profit change": (b - c) * m - (a - c) * n,
        }
    require(False, "Unknown scenario")
