"""Provision one synthetic closed-pilot identity from an operator terminal."""

import os
import secrets
import sys

from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from app.auth import register
from app.database import engine
from app.schemas import Register


def provision(db):
    if (
        os.getenv("FINSIGHT_DEPLOYMENT") != "hosted"
        or os.getenv("FINSIGHT_REGISTRATION") != "closed"
    ):
        raise RuntimeError("Expected an explicitly closed hosted pilot")
    account = Register(
        name="Pilot tester",
        email=f"pilot-{secrets.token_hex(10)}@example.com",
        password=secrets.token_urlsafe(24),
    )
    register(account, db)
    return account


if __name__ == "__main__":
    if not sys.stdin.isatty() or not sys.stdout.isatty():
        raise SystemExit(
            "Use a private interactive terminal without output redirection."
        )
    if (
        input(
            "Create a synthetic account in the configured pilot database? Type CREATE: "
        )
        != "CREATE"
    ):
        raise SystemExit("Cancelled")
    try:
        with Session(engine) as session:
            user = provision(session)
    except SQLAlchemyError:
        raise SystemExit(
            "Could not confirm provisioning. Check the pilot database."
        ) from None
    print("Share privately and change the password on first use.")
    print(user.email, user.password)
