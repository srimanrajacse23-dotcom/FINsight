"""An isolated PostgreSQL namespace per allowlisted demo administrator."""

import hashlib
import os
from types import SimpleNamespace

from fastapi import Depends, HTTPException, Request
from sqlalchemy import Column, MetaData, String, Table, select, text
from sqlalchemy.schema import CreateSchema, DropSchema

from .auth import current, new_id
from .database import database
from .models import metadata


def phone_sandbox():
    return (
        os.getenv("FINSIGHT_DEPLOYMENT") == "hosted"
        and os.getenv("FINSIGHT_PHONES") == "1"
        and os.getenv("FINSIGHT_PHONE_SANDBOX") == "1"
    )


def room_enabled():
    return phone_sandbox() and os.getenv("FINSIGHT_ROOMS") == "1"


def membership(db, uid):
    if room_enabled():
        return db.execute(
            text(
                "SELECT host,identity,label FROM phone_demo.members WHERE guest=:g FOR SHARE"
            ),
            {"g": uid},
        ).first()
    return None


def allowed(uid):
    if phone_sandbox():
        return bool(uid)
    return os.getenv("FINSIGHT_DEPLOYMENT", "local") in (
        "local",
        "showcase",
    ) and uid in os.getenv("FINSIGHT_DEMO_ADMINS", "").split(",")


def namespace(uid):
    return "fin_demo_" + hashlib.sha256(uid.encode()).hexdigest()[:40]


def marker(uid):
    return Table(
        "simulation",
        MetaData(),
        Column("generation", String, primary_key=True),
        Column("owner", String, nullable=False),
        schema=namespace(uid),
    )


def state(db, uid):
    if not allowed(uid):
        return None
    guest = membership(db, uid)
    if guest:
        return {"generation": guest.identity, "guest": guest.label}
    schema = namespace(uid)
    if not db.scalar(
        text("select to_regnamespace(:schema) is not null"), {"schema": schema}
    ):
        return {}
    row = db.execute(select(marker(uid))).one()
    if row.owner != schema:
        raise HTTPException(409, "Demo namespace mismatch")
    return {"generation": row.generation}


def select_demo(db, uid):
    guest = membership(db, uid)
    if guest:
        uid = guest.host
    # Never fall through to public objects. SET LOCAL ends even after a rollback.
    db.execute(
        text("select set_config('search_path', :schema, true)"),
        {"schema": namespace(uid)},
    )


def workspace(request: Request, user=Depends(current), db=Depends(database)):
    expected = request.headers.get("x-finsight-demo")
    generation = (state(db, user.id) or {}).get("generation")
    if expected != generation:
        raise HTTPException(409, "Workspace changed. Reload FINsight.")
    if not generation:
        return user
    select_demo(db, user.id)
    return SimpleNamespace(id=generation)


def create(db, uid):
    schema = namespace(uid)
    db.execute(CreateSchema(schema))
    select_demo(db, uid)
    marker(uid).create(db.connection())
    generation = new_id()
    db.execute(marker(uid).insert().values(generation=generation, owner=schema))
    metadata.create_all(db.connection(), checkfirst=False)
    return generation


def clear(db, uid, generation):
    if not generation or (state(db, uid) or {}).get("generation") != generation:
        raise HTTPException(409, "Workspace changed. Reload FINsight.")
    if room_enabled():
        if membership(db, uid):
            db.execute(
                text("UPDATE phone_demo.members SET guest=NULL WHERE guest=:g"),
                {"g": uid},
            )
            return
        db.execute(text("DELETE FROM phone_demo.invites WHERE host=:h"), {"h": uid})
        db.execute(text("DELETE FROM phone_demo.members WHERE host=:h"), {"h": uid})
    # Explicit schema qualification and RESTRICT prevent removal of unrelated objects.
    connection = db.connection()
    from sqlalchemy.schema import DropTable

    for table in reversed(metadata.sorted_tables):
        connection.execute(
            DropTable(Table(table.name, MetaData(), schema=namespace(uid)))
        )
    marker(uid).drop(connection)
    db.execute(DropSchema(namespace(uid)))
