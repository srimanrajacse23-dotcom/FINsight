from sqlalchemy import (
    BigInteger,
    CheckConstraint,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    Index,
    Integer,
    LargeBinary,
    MetaData,
    String,
    Table,
    UniqueConstraint,
    func,
    text,
)
from sqlalchemy import Column as C
from sqlalchemy.dialects.postgresql import JSONB

metadata = MetaData()
time = DateTime(timezone=True)


def col(name, t=String, **kw):
    return C(name, t, nullable=False, **kw)


def stamp(name):
    return col(name, time, server_default=func.now())


def state(value="active"):
    return col("status", server_default=value)


def amount(name="amount", minimum=1):
    return col(name, BigInteger), CheckConstraint(
        f"{name} between {minimum} and 999999999999"
    )


def owned(name, *cols):
    return Table(
        name,
        metadata,
        C("uid", ForeignKey("users.id"), primary_key=True),
        C("id", String, primary_key=True),
        *cols,
        stamp("created"),
        stamp("updated"),
    )


def link(key, table):
    return ForeignKeyConstraint(["uid", key], [table + ".uid", table + ".id"])


users = Table(
    "users",
    metadata,
    C("id", String, primary_key=True),
    col("email", unique=True),
    col("name"),
    col("password_hash"),
    state(),
    stamp("created"),
    stamp("updated"),
)
profiles = owned(
    "profiles",
    col("kind"),
    col("currency", server_default="INR"),
    col("preferences", JSONB, server_default="{}"),
    col("personal", JSONB, server_default="{}"),
    UniqueConstraint("uid", "kind"),
)
sessions = owned("sessions", col("digest", unique=True), col("expires", time), state())
accounts = owned(
    "accounts",
    col("name"),
    col("kind"),
    *amount("opening", 0),
    col("balance", BigInteger),
    col("currency", server_default="INR"),
    state(),
    UniqueConstraint("uid", "name"),
    CheckConstraint("abs(balance)<=9007199254740991"),
)
budgets = owned(
    "budgets",
    col("name"),
    *amount(),
    col("start", time),
    col("end", time),
    state(),
    CheckConstraint('"end">start'),
)
Index(
    "one_active_month",
    budgets.c.uid,
    budgets.c.start,
    unique=True,
    postgresql_where=text("status='active'"),
)
categories = owned(
    "budget_categories",
    col("budget"),
    link("budget", "budgets"),
    col("name"),
    *amount(),
    UniqueConstraint("uid", "budget", "name"),
)
bills = owned(
    "bills",
    col("name"),
    *amount(),
    col("frequency"),
    col("due", time),
    col("anchor", Integer),
    col("category"),
    state(),
)
goals = owned(
    "goals",
    col("name"),
    *amount("target"),
    col("saved", BigInteger, server_default="0"),
    col("deadline", time),
    state(),
    CheckConstraint("saved between 0 and target"),
)
policies = owned(
    "policies",
    col("provider"),
    col("kind"),
    col("reference"),
    col("suffix"),
    *amount("premium"),
    *amount("coverage"),
    col("frequency"),
    col("start", time),
    col("renewal", time),
    col("expiry", time),
    state(),
    UniqueConstraint("uid", "reference"),
)
documents = owned(
    "documents",
    col("policy"),
    link("policy", "policies"),
    col("mime"),
    col("content", LargeBinary),
    UniqueConstraint("uid", "policy"),
)
transactions = owned(
    "transactions",
    col("account"),
    link("account", "accounts"),
    C("destination", String),
    link("destination", "accounts"),
    C("expense", String),
    link("expense", "transactions"),
    C("bill", String),
    link("bill", "bills"),
    col("kind"),
    *amount(),
    col("description"),
    col("merchant"),
    col("category"),
    col("date", time),
    col("source"),
    col("revision", Integer, server_default="0"),
    state("posted"),
    CheckConstraint("kind in ('income','expense','transfer','refund')"),
    CheckConstraint("status in ('posted','pending','failed','reversed')"),
)
Index("ledger_date", transactions.c.uid, transactions.c.date, transactions.c.id)
Index(
    "one_settlement",
    transactions.c.uid,
    transactions.c.bill,
    unique=True,
    postgresql_where=text("status='posted'"),
)
payments = owned(
    "payments",
    col("account"),
    link("account", "accounts"),
    col("recipient"),
    col("description"),
    *amount(),
    C("bill", String),
    link("bill", "bills"),
    C("entry", String),
    link("entry", "transactions"),
    state("pending"),
    UniqueConstraint("uid", "entry"),
)
Index("due_dates", bills.c.uid, bills.c.due)

insight_history = owned("insight_history", col("payload", JSONB), state("saved"))

forecast_history = owned("forecast_history", col("payload", JSONB))

work_entries = owned(
    "work_entries",
    col("profile"),
    col("kind"),
    col("label"),
    *amount(),
    col("posted", time),
    C("sale", String),
    link("sale", "work_entries"),
    CheckConstraint(
        "(profile='business' and kind in ('receipt','payment')) or (profile='freelancer' and kind in ('receipt','expense')) or (profile='merchant' and kind in ('sale','refund'))"
    ),
    CheckConstraint("(kind='refund') = (sale is not null)"),
)
Index("work_dates", work_entries.c.uid, work_entries.c.profile, work_entries.c.posted)

plans = owned(
    "plans",
    col("profile"),
    col("kind"),
    col("details", JSONB),
    col("sequence", Integer),
    UniqueConstraint("uid", "profile", "sequence"),
)
Index("payment_review", payments.c.uid, payments.c.bill, payments.c.status)
Index("scheduled_date", bills.c.uid, bills.c.status, bills.c.due, bills.c.id)

wallet = owned("wallet", col("kind"), col("details", JSONB), UniqueConstraint("id"))
Index("wallet_owner_kind", wallet.c.uid, wallet.c.kind, wallet.c.created)

vault = owned(
    "vault",
    col("profile"),
    col("label", LargeBinary),
    col("image", LargeBinary),
)
Index("vault_owner_profile", vault.c.uid, vault.c.profile, vault.c.created)
