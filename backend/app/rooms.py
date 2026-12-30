"""Single-use room invitations and independent fictional owners in one sandbox."""

import hashlib
import secrets
from types import SimpleNamespace

from fastapi import APIRouter, Depends, HTTPException, Request
from pydantic import Field
from sqlalchemy import select, text

from .auth import current, new_id
from .database import database
from .demo import SeedStore
from .demo_scope import clear, create, namespace, room_enabled, state
from .models import metadata, users
from .schemas import Input
from .simulation import populate

router = APIRouter(prefix="/demo")


class Invitation(Input):
    code: str = Field(min_length=16, max_length=64)


def digest(code):
    return hashlib.sha256(code.encode()).hexdigest()


def check():
    if not room_enabled():
        raise HTTPException(404, "Shared simulations unavailable")


@router.post("/invite")
def invite(request: Request, user=Depends(current), db=Depends(database)):
    check()
    info = state(db, user.id)
    if (
        not info
        or info.get("guest")
        or info["generation"] != request.headers.get("x-finsight-demo")
    ):
        raise HTTPException(409, "Start your own simulation first")
    code = secrets.token_hex(10)
    db.execute(
        text("""INSERT INTO phone_demo.invites(host,token,expires)
        VALUES(:host,:token,now()+interval '10 minutes') ON CONFLICT(host)
        DO UPDATE SET token=excluded.token,expires=excluded.expires"""),
        dict(host=user.id, token=digest(code)),
    )
    db.commit()
    return {"code": code}


@router.post("/join")
def join(body: Invitation, user=Depends(current), db=Depends(database)):
    check()
    if state(db, user.id):
        raise HTTPException(409, "Exit your current simulation first")
    token = digest(body.code)
    host = db.scalar(
        text("SELECT host FROM phone_demo.invites WHERE token=:t AND expires>now()"),
        {"t": token},
    )
    if not host or host == user.id:
        raise HTTPException(409, "Invite expired or already used")
    db.execute(select(users.c.id).where(users.c.id == host).with_for_update())
    info = state(db, host)
    if (
        not info
        or info.get("guest")
        or not db.scalar(
            text(
                "DELETE FROM phone_demo.invites WHERE host=:h AND token=:t AND expires>now() RETURNING host"
            ),
            dict(h=host, t=token),
        )
    ):
        raise HTTPException(409, "Invite expired or already used")
    if not db.scalar(text("select pg_try_advisory_xact_lock(62711483)")):
        raise HTTPException(409, "Simulation busy. Retry shortly.")
    seats = db.scalar(
        text("SELECT count(*) FROM phone_demo.members WHERE host=:h"), {"h": host}
    )
    if seats >= 3:
        raise HTTPException(409, "This simulation has used all three guest places")
    # Generate with the existing guard in an isolated staging namespace.
    staging = new_id()
    uid = create(db, staging)
    populate(SeedStore(SimpleNamespace(id=uid), db))
    label = ["Juniper", "Studio Nine", "Cedar"][seats]
    db.execute(users.update().where(users.c.id == uid).values(name=label + " · Demo"))
    for table in metadata.sorted_tables:
        cols = ", ".join('"' + c.name + '"' for c in table.c)
        db.execute(
            text(
                f'INSERT INTO "{namespace(host)}"."{table.name}" ({cols}) SELECT {cols} FROM "{namespace(staging)}"."{table.name}"'
            )
        )
    db.execute(text("SET LOCAL search_path TO public"))
    clear(db, staging, uid)
    db.execute(
        text(
            "INSERT INTO phone_demo.members(host,guest,identity,label) VALUES(:h,:g,:i,:l)"
        ),
        dict(h=host, g=user.id, i=uid, l=label),
    )
    db.commit()
    return dict(generation=uid, guest=label)
