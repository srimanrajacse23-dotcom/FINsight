"""Optional authenticator for hosted phone accounts. Secrets never enter the ledger."""

import base64
import os
import secrets
from datetime import UTC, datetime

from cryptography.fernet import Fernet
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.kdf.hkdf import HKDF
from cryptography.hazmat.primitives.twofactor import InvalidToken
from cryptography.hazmat.primitives.twofactor.totp import TOTP
from fastapi import HTTPException
from sqlalchemy import text


def vault():
    key = HKDF(
        algorithm=hashes.SHA256(), length=32, salt=None, info=b"finsight-phone-totp-v1"
    ).derive(os.environ["POLICY_SECRET"].encode())
    return Fernet(base64.urlsafe_b64encode(key))


def read(db, uid):
    return (
        db.execute(
            text("SELECT * FROM phone_demo.factors WHERE uid=:uid FOR UPDATE"),
            dict(uid=uid),
        )
        .mappings()
        .first()
    )


def active(row):
    return bool(row and row["enabled"])


def begin(db, user):
    if active(read(db, user.id)):
        raise HTTPException(409, "Already enabled.")
    if not db.scalar(
        text("SELECT uid FROM phone_demo.recovery WHERE uid=:uid"), dict(uid=user.id)
    ):
        raise HTTPException(409, "Generate and save a recovery code first.")
    key = secrets.token_bytes(20)
    db.execute(
        text("""INSERT INTO phone_demo.factors(uid,secret) VALUES(:uid,:secret)
    ON CONFLICT(uid) DO UPDATE SET secret=excluded.secret,created=now()"""),
        dict(uid=user.id, secret=vault().encrypt(key)),
    )
    db.commit()
    return {"key": base64.b32encode(key).decode()}


def verify(db, row, code):
    if not row or not code:
        raise HTTPException(409, "Enter your 6-digit authenticator code.")
    stamp = int(datetime.now(UTC).timestamp())
    if not active(row) and stamp - row["created"].timestamp() > 600:
        raise HTTPException(409, "Setup expired. Start again.")
    generator = TOTP(vault().decrypt(row["secret"]), 6, hashes.SHA1(), 30)
    for offset in (0, -30, 30):
        step = (stamp + offset) // 30
        if step <= row["last_step"]:
            continue
        try:
            generator.verify(code.encode(), stamp + offset)
        except InvalidToken:
            continue
        db.execute(
            text(
                "UPDATE phone_demo.factors SET enabled=true,last_step=:step WHERE uid=:uid"
            ),
            dict(step=step, uid=row["uid"]),
        )
        return
    raise HTTPException(409, "Check the authenticator code or wait for the next code.")


def clear(db, uid):
    db.execute(text("DELETE FROM phone_demo.factors WHERE uid=:uid"), dict(uid=uid))
