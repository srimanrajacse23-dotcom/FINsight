"""One rolling window per pseudonymous source and operation across API workers."""

import hmac
import secrets

from sqlalchemy import ARRAY, Column, Float, Index, MetaData, String, Table, text

operations = MetaData()
windows = Table(
    "request_windows",
    operations,
    Column("bucket", String, primary_key=True),
    Column("hits", ARRAY(Float), nullable=False),
    Column("expires", Float, nullable=False),
)
Index("window_expiry", windows.c.expires)


def allow(engine, secret, identity, limit):
    key = hmac.digest(
        secret.encode(), ("limit:" + repr(identity)).encode(), "sha256"
    ).hex()
    with engine.begin() as db:
        db.execute(text("SET LOCAL lock_timeout = '2s'"))
        if secrets.randbelow(64) == 0:
            db.execute(
                text("""
                DELETE FROM request_windows WHERE bucket IN (
                    SELECT bucket FROM request_windows
                    WHERE expires <= extract(epoch from now())
                    ORDER BY expires LIMIT 256 FOR UPDATE SKIP LOCKED
                )
            """)
            )
        db.execute(
            text("""
            INSERT INTO request_windows VALUES (:key, '{}', 0)
            ON CONFLICT DO NOTHING
        """),
            {"key": key},
        )
        hits = db.scalar(
            windows.select()
            .with_only_columns(windows.c.hits)
            .where(windows.c.bucket == key)
            .with_for_update()
        )
        now = float(db.scalar(text("SELECT extract(epoch from clock_timestamp())")))
        recent = [hit for hit in hits if hit > now - 60]
        if len(recent) >= limit:
            return False
        db.execute(
            windows.update()
            .where(windows.c.bucket == key)
            .values(hits=[*recent, now], expires=now + 60)
        )
        return True
