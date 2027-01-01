"""Fictional INR activity. All writes share the caller's isolated transaction."""

import base64
import io
from collections import Counter
from datetime import datetime, time, timedelta
from random import Random
from types import SimpleNamespace

from PIL import Image, ImageDraw
from sqlalchemy import text

from . import (
    api,
    business,
    ledger,
    operations,
    personal_plan,
    planner,
    schemas,
    studio,
    treasury,
    vault,
    wallet,
)
from . import models as m
from .auth import new_id, now
from .intelligence import api as intelligence
from .intelligence.context import build
from .ledger import shift, zone


def document(title, caption):
    with Image.new("RGB", (680, 300), "#faf8ef") as image:
        draw = ImageDraw.Draw(image)
        draw.rectangle((0, 0, 680, 70), fill="#095745")
        draw.text((24, 16), "FINsight   /   SIMULATION", fill="white", font_size=28)
        draw.text((24, 102), title, fill="#17362b", font_size=28)
        draw.text((24, 158), caption, fill="#17362b", font_size=21)
        draw.text(
            (24, 242),
            "Fictional record - no monetary or legal value",
            fill="#526557",
            font_size=18,
        )
        buf = io.BytesIO()
        image.save(buf, "PNG")
        return base64.b64encode(buf.getvalue()).decode()


def populate(s, months=6, pace="Balanced", trend="Seasonal"):
    # Refuse accidental invocation against the real tables, including from a script.
    schema = s.db.scalar(text("select current_schema()"))
    if (
        not schema
        or not schema.startswith("fin_demo_")
        or s.db.scalar(
            text("select generation from simulation where owner=:schema"),
            {"schema": schema},
        )
        != s.uid
    ):
        raise RuntimeError("Missing isolated demo namespace")
    instant = now().astimezone(zone)
    today = instant.date()
    first = shift(today, -months, today.day) + timedelta(days=1)
    rng = Random(first.toordinal())

    def stamp(day, hour=9):
        return min(instant, datetime.combine(day, time(hour, rng.randrange(60)), zone))

    start = stamp(first, 7)

    def person(uid, name):
        s.db.execute(
            m.users.insert().values(
                id=uid,
                name=name,
                email=f"{uid}@demo.invalid",
                password_hash="disabled",
                created=start,
            )
        )

    person(s.uid, "Demo · Ananya")
    for profile, target in [
        ("personal", 0),
        ("business", 32000000),
        ("freelancer", 9400000),
        ("merchant", 21000000),
    ]:
        s.add(
            m.profiles,
            id=s.uid if not target else profile,
            kind=profile,
            preferences={"target": target} if target else {},
            created=start,
        )
    sequences = Counter()

    def plan(p, kind, when, **details):
        sequences[p] += 1
        return s.add(
            m.plans,
            profile=p,
            kind=kind,
            sequence=sequences[p],
            details=details,
            created=stamp(when),
            updated=stamp(when, 18),
        ).id

    bank = s.add(
        m.accounts,
        name="Daily banking",
        kind="bank",
        opening=4650000,
        balance=4650000,
        created=start,
    ).id
    cash = s.add(
        m.accounts,
        name="Cash wallet",
        kind="cash",
        opening=850000,
        balance=850000,
        created=start,
    ).id

    def post(
        day,
        kind,
        amount,
        category,
        merchant,
        account=bank,
        *,
        hour=None,
        note=None,
        **links,
    ):
        when = stamp(day, hour or (22 if kind == "refund" else rng.randrange(8, 21)))
        bill = links.get("bill")
        row = s.add(
            m.transactions,
            account=account,
            date=when,
            created=when,
            updated=when,
            amount=amount,
            category=category,
            merchant=merchant,
            description=note or f"{merchant} · {category}",
            kind=kind,
            source="recurring" if bill else "manual",
            **links,
        )
        ledger.adjust(s, row)
        if bill:
            pay = s.add(
                m.payments,
                account=bank,
                recipient=merchant,
                description=row.description,
                bill=bill,
                amount=amount,
                status="successful",
                entry=row.id,
                created=when,
                updated=when,
            )
            s.add(
                m.wallet,
                kind="audit",
                details=dict(
                    id=pay.id, status="successful", entry=row.id, amount=amount
                ),
                created=when,
            )
        return row.id

    # Category, weekday/weekend weights, price band in rupees, venue and typical hour.
    shops = [
        (
            "Food & Dining",
            21,
            27,
            95,
            380,
            [
                ("Udupi Kitchen", "Lunch thali", 13),
                ("Terrace Cafe", "Dinner with friends", 20),
                ("Mango Leaf", "Takeaway dinner", 19),
            ],
        ),
        (
            "Transport",
            23,
            6,
            40,
            180,
            [
                ("Metro card", "Commute top-up", 8),
                ("City Auto", "Ride home", 18),
                ("Park Square", "Day parking", 9),
            ],
        ),
        (
            "Groceries",
            15,
            24,
            420,
            1650,
            [
                ("Neighbourhood Fresh", "Weekly groceries", 18),
                ("Market Yard", "Fruit and vegetables", 9),
                ("Pantry Mart", "Kitchen staples", 17),
            ],
        ),
        (
            "Food & Dining",
            18,
            12,
            65,
            210,
            [
                ("Filter Coffee House", "Morning coffee", 8),
                ("Hilltop Bakery", "Breakfast", 9),
                ("Chai Corner", "Tea and snacks", 16),
            ],
        ),
        (
            "Health",
            6,
            3,
            180,
            930,
            [
                ("Green Cross Pharmacy", "Pharmacy refill", 17),
                ("Cedar Clinic", "Consultation", 11),
            ],
        ),
        (
            "Shopping",
            6,
            15,
            480,
            2900,
            [
                ("Paper & Pine", "Office supplies", 14),
                ("Indigo Loom", "Clothing", 16),
                ("Home Studio", "Household supplies", 18),
            ],
        ),
        (
            "Entertainment",
            11,
            13,
            280,
            760,
            [
                ("City Cinema", "Evening show", 19),
                ("Stage Door", "Theatre tickets", 20),
                ("Court Club", "Badminton booking", 17),
            ],
        ),
    ]
    refunds = {}

    def capture(day):
        data = build(s, as_of=stamp(day, 23))
        s.add(
            m.forecast_history,
            id=str(day),
            created=stamp(day, 23),
            payload=dict(
                score=data["health"]["score"],
                estimate=data["forecast"]["estimates"].get("Monthly expenses"),
                bills=data["reserved"],
                spent=data["summary"]["expenses"],
            ),
        )

    for offset in range((today - first).days + 1):
        d = first + timedelta(days=offset)
        if d == first or d.day == 1:
            month = datetime.combine(d.replace(day=1), time.min, zone)
            budget = s.add(
                m.budgets,
                start=month,
                end=shift(month, 1, 1),
                name="Monthly essentials",
                amount=rng.randrange(480, 530) * 10000,
                created=stamp(d),
            ).id
            for label, limit in [
                ("Housing", 18000),
                ("Groceries", 8500),
                ("Food & Dining", 4500),
                ("Transport", 2500),
                ("Shopping", 4800),
                ("Utilities", 3800),
            ]:
                s.add(
                    m.categories,
                    budget=budget,
                    name=label,
                    amount=limit * 100,
                    created=stamp(d),
                )
        if d.day == 1:
            post(
                d,
                "income",
                8250000
                + movement(d, first, today, trend) * 82500
                + rng.choice([0, 125000, 345000, 0]),
                "Salary",
                "Aster Design Studio",
            )
        if d.day == 3:
            post(d, "transfer", 450000, "Transfer", "ATM withdrawal", destination=cash)
        if d.day == 16:
            post(
                d,
                "income",
                rng.randrange(35, 94) * 10000,
                "Freelance",
                "Editorial illustrations",
            )
        if d.day in (4, 10, 20):
            name, cat, value = {
                4: ("Apartment rent", "Housing", 1750000),
                10: ("Fibre broadband", "Utilities", 99900),
                20: ("Electricity", "Utilities", rng.randrange(1120, 2310) * 100),
            }[d.day]
            bill = s.add(
                m.bills,
                name=name,
                due=stamp(d, 7),
                anchor=d.day,
                category=cat,
                amount=value,
                frequency="once",
                status="paid",
                created=stamp(d, 6),
            ).id
            post(d, "expense", value, cat, name, bill=bill)
        available = shops.copy()
        weekend = d.weekday() >= 5
        weights = [7, 34, 42, 17] if weekend else [10, 49, 32, 9]
        for _ in range(rng.choices([0, 1, 2, 3], weights)[0] if d != today else 2):
            choice = rng.choices(
                available, [item[2 if weekend else 1] for item in available]
            )[0]
            available.remove(choice)
            cat, _, _, lo, hi, venues = choice
            name, note, hour = rng.choices(venues, [3] + [1] * (len(venues) - 1))[0]
            scale = {"Balanced": 100, "Conservative": 75, "High spending": 128}[pace]
            amount = (
                round(rng.triangular(lo, hi, lo + (hi - lo) * 0.3) * scale / 100) * 100
            )
            post(
                d,
                "expense",
                amount,
                cat,
                name,
                cash if amount < 13000 and rng.random() < 0.6 else bank,
                hour=hour,
                note=note,
            )
        if offset in refunds:
            retailer, credit, purchase = refunds.pop(offset)
            post(
                d,
                "refund",
                credit,
                "Shopping",
                retailer,
                expense=purchase,
                note="Partial return · " + retailer,
            )
        if offset in (26, 93, 162):
            retailer, price, credit = {
                26: ("Trail Outfitters", 249900, 49900),
                93: ("Home Linen", 185000, 85000),
                162: ("Southbank Books", 164500, 39500),
            }[offset]
            purchase = post(d, "expense", price, "Shopping", retailer)
            refunds[offset + rng.randint(2, 5)] = retailer, credit, purchase
        if d.day == 12:
            plan(
                "personal",
                "buy",
                d,
                mg=rng.choice([200, 250, 350]),
                price=982300 - (today - d).days * 510 + rng.randint(-12500, 12500),
            )
        if d.day in (7, 21):
            capture(d)
        if (d + timedelta(days=1)).day == 1:
            plan(
                "personal",
                "worth",
                d,
                cash=sum(a.balance for a in s.rows(m.accounts)),
                assets=24500000 + offset * 8500,
                debts=7800000
                - ((d.year - first.year) * 12 + d.month - first.month) * 425000,
            )
    plan("personal", "price", today, price=982300)
    for name, target, saved, months in [
        ("Emergency reserve", 240000, 96000, 14),
        ("Camera upgrade", 85000, 35500, 6),
        ("Coastal holiday", 46000, 41500, 3),
    ]:
        goal = s.add(
            m.goals,
            name=name,
            target=target * 100,
            deadline=shift(instant, months, 15),
            created=start,
        )
        ledger.contribute(s, goal.id, saved * 100)
    for name, cat, anchor, value in [
        ("Apartment rent", "Housing", 4, 1750000),
        ("Fibre broadband", "Utilities", 10, 99900),
        ("Electricity", "Utilities", 20, 159900),
    ]:
        due = shift(instant, int(today.day >= anchor), anchor)
        s.add(
            m.bills,
            name=name,
            due=due,
            anchor=anchor,
            amount=value,
            category=cat,
            frequency="monthly",
        )
    personal_plan.track(
        personal_plan.Debt(
            id=new_id(),
            name="Laptop instalments",
            principal=3250000,
            rate=850,
            payment=485000,
            due=today + timedelta(days=6),
        ),
        s,
    )
    personal_plan.subscribe(
        personal_plan.Subscription(
            id=new_id(),
            name="Sound library",
            amount=29900,
            frequency="monthly",
            due=today + timedelta(days=2),
        ),
        s,
    )
    policy = api.policy(
        schemas.NewPolicy(
            provider="Juniper Mutual (demo)",
            kind="Health",
            number="SAMPLE-4826",
            premium=1540000,
            coverage=100000000,
            start=instant - timedelta(days=350),
            renewal=instant + timedelta(days=15),
            expiry=instant + timedelta(days=15),
            image=document("Health cover · DEMO", "Juniper Mutual  /  SAMPLE-4826"),
        ),
        s,
    )
    plan(
        "personal",
        "claim",
        today - timedelta(days=6),
        parent=policy["id"],
        name="Outpatient tests",
        amount=365000,
    )
    peer = new_id()
    person(peer, "Kiran (demo)")
    other = type(s)(SimpleNamespace(id=peer), s.db)
    other.add(m.profiles, id=peer, kind="personal")
    other.add(
        m.accounts,
        id="peer",
        name="Demo bank",
        kind="bank",
        opening=650000,
        balance=650000,
    )
    handle = other.add(
        m.wallet,
        id="fin-" + new_id()[:16],
        kind="address",
        details=dict(account="peer", profile="personal"),
    ).id
    wallet.contact(wallet.Contact(handle=handle, label="Kiran", action="favourite"), s)
    for sender, account, recipient, amount, note in [
        (s, bank, handle, 84500, "Dinner share"),
        (
            other,
            "peer",
            wallet.receive(
                wallet.Receive(profile="personal", account=bank, note="Cab share"), s
            )["handle"],
            48000,
            "Cab share",
        ),
    ]:
        key = new_id()
        wallet.review(
            wallet.Order(
                id=key,
                kind="recipient",
                account=account,
                amount=amount,
                code=recipient,
                note=note,
            ),
            sender,
        )
        ledger.resolve(sender, key)
    wallet.review(
        wallet.Order(
            id=new_id(),
            kind="recipient",
            account=bank,
            amount=32500,
            code=handle,
            note="Lunch share",
        ),
        s,
    )
    plan(
        "personal",
        "worth",
        today,
        cash=sum(a.balance for a in s.rows(m.accounts)),
        assets=26500000,
        debts=3250000,
    )
    data = build(s)
    if data["insights"]:
        intelligence.mark(data["insights"][0]["id"], "save", s)
    work_history(s, first, today, rng, stamp, plan, trend)
    for p, label in [
        ("personal", "Household budget"),
        ("business", "Supplier schedule"),
        ("freelancer", "Project brief"),
        ("merchant", "Stock count"),
    ]:
        vault.upload(
            p,
            vault.Upload(
                title=label, image=document(label, f"Demo archive  /  {today}")
            ),
            s,
        )


def work_history(s, first, today, rng, stamp, plan, trend):
    biz, free, shop = "business", "freelancer", "merchant"

    def cash(p, day, kind, label, amount, key=None, **links):
        when = stamp(
            day,
            9 + ((day.toordinal() * 7) % 11)
            if kind == "sale"
            else 21
            if kind == "refund"
            else 16,
        )
        return s.add(
            m.work_entries,
            id=key or new_id(),
            profile=p,
            posted=when,
            created=when,
            updated=when,
            kind=kind,
            label=label,
            amount=amount,
            **links,
        ).id

    def payment(p, day, parent, label, amount, method):
        entry = cash(p, day, "receipt" if p == free else "sale", label, amount)
        plan(
            p,
            "x_payment",
            day,
            parent=parent,
            entry=entry,
            method=method,
            amount=amount,
        )
        return entry

    clients = [
        plan(biz, "customer", first, name=name)
        for name in ("Lotus Hospitality", "Copper Lane Books", "Southbank Labs")
    ]
    vendor = plan(biz, "vendor", first, name="Malabar Paper Works")
    projects = []
    for name, title in [
        ("Meadow Press", "Editorial illustration"),
        ("Beacon Studio", "Brand identity"),
        ("Ochre Labs", "Product UX"),
    ]:
        party = plan(free, "x_client", first, name=name)
        project = plan(
            free,
            "project",
            first,
            name=title,
            party=party,
            amount=34500000,
            hours=220,
            due=str(today + timedelta(days=rng.randint(10, 55))),
        )
        projects.append((party, project, title))
        plan(
            free,
            "x_task",
            first,
            parent=project,
            name="Deliver final assets",
            day=str(today + timedelta(days=7)),
        )
        plan(
            free,
            "x_milestone",
            first,
            parent=project,
            name="Design sign-off",
            day=str(today + timedelta(days=3)),
            amount=2400000,
        )
    supplier = plan(shop, "x_supplier", first, name="Western Ghats Wholesale")
    customer = plan(shop, "x_customer", first, name="Terrace Cafe")
    catalog = []
    for i, (name, cost, price) in enumerate(
        [
            ("Nilgiri tea", 16500, 25500),
            ("Filter coffee", 23500, 34900),
            ("Wildflower honey", 29200, 43500),
            ("Pepper", 9600, 14500),
            ("Cardamom", 37500, 52500),
        ]
    ):
        key = plan(shop, "product", first, name=name, cost=cost, units=95)
        sku = f"GH-{101 + i}"
        plan(
            shop,
            "x_catalog",
            first,
            parent=key,
            sku=sku,
            barcode=f"89001000102{i}",
            amount=price,
            party=supplier,
            category="Pantry",
            minimum=14,
            day=str(today + timedelta(days=8 if i == 4 else 180)),
        )
        catalog.append((key, name, sku, price))
    levels = Counter({k: 95 for k, *_ in catalog})
    for n in range((today - first).days + 1):
        day = first + timedelta(days=n)
        if n % 7 == 0 or day == today:
            client = rng.randrange(len(clients))
            label_pair = rng.choice(
                [
                    [
                        ("Menu redesign", "Laminated menu stock"),
                        ("Hotel welcome kits", "Presentation folders"),
                    ],
                    [
                        ("Book launch posters", "Poster paper"),
                        ("Seasonal booklets", "Binding materials"),
                    ],
                    [
                        ("Conference signage", "Display boards"),
                        ("Research reports", "Report covers"),
                    ],
                ][client]
            )
            quote = rng.randint(460, 875) * (
                10000 + 100 * movement(day, first, today, trend)
            )
            for sale in (True, False):
                label = label_pair[0 if sale else 1]
                value = quote if sale else quote // 100 * rng.randint(21, 36)
                doc = plan(
                    biz,
                    "invoice" if sale else "payable",
                    day,
                    name=label,
                    amount=value,
                    due=str(day + timedelta(days=9)),
                    party=clients[client] if sale else vendor,
                    **({} if sale else dict(category="Direct costs")),
                )
                if day != today - timedelta(days=14) and not (
                    sale and 11 < (today - day).days < 19
                ):
                    amount = value if day < today else value // 2
                    settled = min(today, day + timedelta(days=rng.randint(1, 5)))
                    ref = plan(
                        biz,
                        "collect" if sale else "pay",
                        settled,
                        parent=doc,
                        method="Bank",
                        amount=amount,
                    )
                    cash(
                        biz,
                        settled,
                        "receipt" if sale else "payment",
                        label,
                        amount,
                        "plan-" + ref,
                    )
        if n % 3 == 0 or day == today:
            party, parent, title = projects[(n // 3) % 3]
            stages = {
                "Editorial illustration": [
                    "Thumbnail sketches",
                    "Colour studies",
                    "Final artwork",
                ],
                "Brand identity": [
                    "Mood board",
                    "Logo exploration",
                    "Brand guidelines",
                ],
                "Product UX": ["User interviews", "Wireframes", "Prototype testing"],
            }
            minutes = 15 * rng.randint(6, 16 + movement(day, first, today, trend) // 2)
            task = plan(
                free,
                "x_time",
                day,
                parent=parent,
                day=str(day),
                minutes=minutes,
                name=stages[title][(n // 9) % 3],
                billable=True,
            )
            if (today - day).days >= 6:
                value = minutes * 3200
                invoice = plan(
                    free,
                    "x_hourly",
                    day,
                    party=party,
                    parent=parent,
                    amount=value,
                    rate=192000,
                    minutes=minutes,
                    entries=[task],
                    name=title,
                    day=str(day + timedelta(days=8)),
                )
                if not 9 <= (today - day).days <= 13:
                    payment(
                        free,
                        min(today, day + timedelta(days=rng.randint(2, 8))),
                        invoice,
                        title,
                        value,
                        "Bank",
                    )
            if n % 9 == 0:
                amount = rng.randint(5, 28) * 10000
                ref = plan(free, "expense", day, parent=parent, amount=amount)
                cash(free, day, "expense", title, amount, "plan-" + ref)
        if day.weekday() != 6 or day == today:
            lines = []
            for key, name, sku, price in rng.sample(catalog, rng.choice([1, 2, 2, 3])):
                if levels[key] < 15:
                    order = plan(
                        shop, "x_order", day, parent=key, party=supplier, units=54
                    )
                    plan(shop, "x_receive", day, parent=order, units=54)
                    levels[key] += 54
                peak = day.weekday() == 5 or day.day <= 5
                demand = 4 + int(peak) + round(movement(day, first, today, trend) / 8)
                qty = rng.randint(1, demand)
                levels[key] -= qty
                lines.append(
                    dict(product=key, name=name, sku=sku, price=price, units=qty)
                )
            amount = sum(item["units"] * item["price"] for item in lines)
            discount = 5000 if amount > 140000 and rng.random() < 0.3 else 0
            amount -= discount
            bill = plan(
                shop,
                "x_bill",
                day,
                lines=lines,
                amount=amount,
                name="Retail sale",
                tax=0,
                taxAmount=0,
                discount=discount,
                **(dict(party=customer) if n % 4 == 0 else {}),
            )
            entry = payment(
                shop,
                day,
                bill,
                "Counter · " + lines[0]["name"],
                amount,
                rng.choice(["Card", "Bank", "Cash"]),
            )
            if n in (38, 101, 159):
                plan(
                    shop,
                    "x_return",
                    day,
                    parent=bill,
                    name="Wrong pack size",
                    restock=True,
                )
                cash(shop, day, "refund", "Wrong pack size", amount, sale=entry)
                for line in lines:
                    levels[line["product"]] += line["units"]
        if day.day in (6, 18):
            plan(
                shop,
                "x_cost",
                day,
                name="Shop rent" if day.day == 6 else "Delivery service",
                amount=1250000 if day.day == 6 else rng.randint(2100, 3600) * 100,
            )
    key = catalog[0][0]
    plan(shop, "x_transfer", today, parent=key, units=levels[key] - 6)
    order = plan(shop, "x_order", today, party=supplier, parent=catalog[1][0], units=35)
    plan(shop, "x_receive", today, parent=order, units=10)
    plan(
        shop,
        "x_count",
        today,
        parent=key,
        expectedUnits=6,
        counted=5,
        delta=-1,
        name="Shelf audit",
    )
    plan(
        shop,
        "x_bill",
        today,
        party=customer,
        name="Retail sale",
        lines=[
            dict(
                product=key, name=catalog[0][1], sku=catalog[0][2], price=25500, units=2
            )
        ],
        amount=51000,
        discount=0,
        tax=0,
        taxAmount=0,
    )
    daily = studio.closing(s)
    plan(shop, "x_close", today, counted=daily, expected=daily, difference=0)

    # Use the same operational allowlists and approval logic as the interactive screens.
    def act(p, k, parent=None, **values):
        version = operations.state(s, p)[0]["version"]
        return operations.submit(
            p,
            operations.Request(
                id=new_id(), kind=k, version=version, parent=parent, values=values
            ),
            s,
        )["id"]

    due = str(today + timedelta(days=5))
    emp = act(
        biz, "employee", name="Nisha Rao", department="Production", base="4850000"
    )
    payroll = act(
        biz,
        "payroll",
        emp,
        period=str(today),
        bonus="150000",
        advance="50000",
        deduction="75000",
        due=due,
    )
    act(biz, "approve", payroll)
    act(biz, "claim", emp, name="Sample delivery", amount="86500", due=due)
    act(biz, "budget", department="Production", amount="7500000")
    quote = act(
        biz,
        "quote",
        clients[0],
        name="Menu printing",
        cycle="Monthly",
        discount="45000",
        tax="500",
        due=due,
    )
    act(biz, "line", quote, name="Laminated menus", units="120", amount="9500")
    act(free, "lead", name="Juniper Editions", contact="hello@example.com")
    act(
        free,
        "proposal",
        projects[1][0],
        name="Launch campaign",
        amount="8200000",
        hours="45",
        due=due,
    )
    act(
        free,
        "retainer",
        projects[0][1],
        amount="1800000",
        hours="8",
        rate="225000",
        due=str(today),
    )
    act(free, "reserve", amount="4250000", tax="1350000")
    for p in (biz, free, shop):

        def funds(action, account="Main", **kw):
            treasury.save(
                p, treasury.Action(id=new_id(), action=action, account=account, **kw), s
            )

        funds("account", "Reserve", amount=1000000)
        funds("transfer", target="Reserve", amount=500000)
        funds(
            "budget",
            category="Other",
            amount={biz: 11500000, free: 1200000, shop: 1800000}[p],
        )
        funds("reconcile", "Reserve", amount=1500000)
    if business.books(s)["errors"]:
        raise RuntimeError("Demo journal did not balance")
    studio.validate_stock(planner.records(s, shop))
    worksheets(s, today)


def movement(day, first, today, trend):
    if trend == "Seasonal":
        return (0, 1, -2, 3, 1, -3, 0, 1, 4, 6, 3, 8)[day.month - 1]
    progress = 16 * (day - first).days // (today - first).days - 8
    return progress if trend == "Growth" else -progress


def worksheets(s, today):
    from .desk import Edit, edit

    day = str(today)
    later = str(today + timedelta(days=30))
    examples = {
        "personal": {
            "Subscriptions": ["Music", 14900, later],
            "Investments": ["Index fund", 750000, 808000],
            "Compare cover": ["Family cover", 1200000, 50000000],
            "Savings plan": ["Replacement laptop", 7800000, 3250000, 650000],
        },
        "business": {
            "Attendance": ["Priya", day, 450, 35000],
            "Leave requests": ["Arun", day, str(today + timedelta(days=2))],
            "Purchase approvals": ["Packing boxes", 150, 1800, 1200],
            "Tax worksheet": ["Demo order", 650000, 1800, 23000],
        },
        "freelancer": {
            "Contracts": ["Cedar · Brand identity", day, later, 4500000, 900000],
            "Retainers": ["Studio", 3600000, 24, 26, 180000],
            "Foreign receipts": ["North", "USD", 85000, 8400, 500],
            "Pricing": ["Design sprint", 16, 120000, 260000, 2500],
            "Pipeline": ["Website refresh", 6450000, 6500, later],
        },
        "merchant": {
            "Loyalty": ["Anil", 220000, 300, 2000],
            "Promotions": ["Weekend tea", 17500, 1000, 11500, 25],
            "Store closing": [
                "Market Road",
                "Leela",
                day,
                250000,
                690000,
                62000,
                878000,
            ],
            "Reorder plan": ["Assam tea", 86, 30, 7, 8, 5],
        },
    }
    from .scenarios import examples as samples
    from .scenarios import extra

    samples = {
        **samples,
        "Warranty": ["Monitor", day, later, 1800000],
        "Financial milestone": ["Travel", 5000000, 2000000, later],
    }
    for p, items in examples.items():
        items.update({kind: samples[kind] for kind in extra[p]})
        for version, (kind, values) in enumerate(items.items()):
            edit(p, Edit(version=version, kind=kind, action="add", values=values), s)
