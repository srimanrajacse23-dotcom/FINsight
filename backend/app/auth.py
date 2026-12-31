import hashlib
import os
import secrets
from datetime import UTC, datetime, timedelta
from typing import Literal
from uuid import uuid4

import jwt
from argon2 import PasswordHasher
from argon2.exceptions import VerificationError
from fastapi import APIRouter, Depends, HTTPException, Request, Response
from fastapi.security import HTTPBearer
from pydantic import EmailStr, Field
from sqlalchemy import select, text

from . import factors
from .database import database
from .models import profiles, sessions, users
from .retention import erase_rows, record_request
from .schemas import (
    Change,
    Input,
    Login,
    Name,
    Password,
    PublicUser,
    Refresh,
    Register,
    Tokens,
)

router = APIRouter(prefix="/auth")
secret = os.environ["JWT_SECRET"]
if len(secret) < 32:
    raise RuntimeError("Generate a strong JWT_SECRET")
hasher = PasswordHasher()
dummy = hasher.hash(secrets.token_urlsafe())


def now():
    return datetime.now(UTC)


def new_id():
    return uuid4().hex


def digest(value):
    return hashlib.sha256(value.encode()).hexdigest()


def denied():
    raise HTTPException(401, "Invalid credentials or expired session")


def check(encoded, password):
    try:
        hasher.verify(encoded, password)
    except VerificationError:
        denied()


def current(
    request: Request, token=Depends(HTTPBearer(auto_error=False)), db=Depends(database)
):
    if not token:
        denied()
    try:
        claims = jwt.decode(
            token.credentials,
            secret,
            algorithms=["HS256"],
            options={"require": ["exp", "sid", "sub"]},
        )
    except jwt.InvalidTokenError:
        denied()
    # One transaction per request. Shared reads and exclusive writes serialize by owner.
    user = (
        db.execute(
            select(users)
            .where(users.c.id == claims["sub"], users.c.status == "active")
            .with_for_update(read=request.method == "GET")
        )
        .mappings()
        .first()
    )
    sid = claims["sid"]
    if not user or not db.scalar(
        select(sessions.c.id).where(
            sessions.c.uid == user.id,
            sessions.c.id == sid,
            sessions.c.status == "active",
            sessions.c.expires > now(),
        )
    ):
        denied()
    if (
        request.url.path.rstrip("/")
        in {
            "/api/v1/auth/change-password",
            "/api/v1/auth/recovery-code",
            "/api/v1/auth/factor",
            "/api/v1/auth/trust",
            "/api/v1/auth/change-email",
            "/api/v1/auth/sessions/end",
            "/api/v1/auth/erase",
            "/api/v1/auth/sessions/end-others",
            "/api/v1/auth/me",
        }
        and request.method != "GET"
    ):
        from .demo_scope import state

        if request.headers.get("x-finsight-demo") or state(db, user.id):
            raise HTTPException(409, "Clear the demo before changing your account.")
    request.state.sid = sid
    return user


def issue(db, user, response, native, session=None):
    raw = secrets.token_urlsafe(48)
    sid = session.id if session else new_id()
    expires = session.expires if session else now() + timedelta(days=14)
    if session:
        db.execute(
            sessions.update()
            .where(sessions.c.uid == user.id, sessions.c.id == sid)
            .values(digest=digest(raw), updated=now())
        )
    else:
        db.execute(
            sessions.insert().values(
                uid=user.id, id=sid, digest=digest(raw), expires=expires
            )
        )
    from .demo_scope import state

    demo = state(db, user.id)
    from .continuity import renew
    from .repository import Store

    if demo:
        from types import SimpleNamespace

        from .demo_scope import select_demo

        select_demo(db, user.id)
        renew(Store(SimpleNamespace(id=demo["generation"]), db))
    else:
        renew(Store(user, db))
    db.commit()
    if not native:
        response.set_cookie(
            "fin_refresh",
            raw,
            httponly=True,
            secure=os.getenv("COOKIE_SECURE", "true") != "false",
            samesite="strict",
            path="/api/v1/auth",
            expires=expires.astimezone(UTC),
        )
    return dict(
        access=jwt.encode(
            dict(sub=user.id, sid=sid, exp=now() + timedelta(minutes=10)),
            secret,
            algorithm="HS256",
        ),
        refresh=raw if native else None,
        demo=demo,
        user=user,
    )


@router.post("/register", response_model=PublicUser, status_code=201)
def register(body: Register, db=Depends(database)):
    uid = new_id()
    db.execute(
        users.insert().values(
            id=uid,
            email=body.email.lower(),
            name=body.name,
            password_hash=hasher.hash(body.password),
        )
    )
    db.execute(profiles.insert().values(id=uid, uid=uid, kind="personal"))
    db.commit()
    return dict(id=uid, email=body.email.lower(), name=body.name)


class PhoneLogin(Login):
    code: str | None = Field(default=None, pattern=r"^[0-9]{6}$")


@router.post("/login", response_model=Tokens)
def login(body: PhoneLogin, request: Request, response: Response, db=Depends(database)):
    user = (
        db.execute(
            select(users)
            .where(users.c.email == body.email.lower(), users.c.status == "active")
            .with_for_update()
        )
        .mappings()
        .first()
    )
    check(user.password_hash if user else dummy, body.password)
    if not user:
        denied()
    from .demo_scope import room_enabled

    if room_enabled():
        row = factors.read(db, user.id)
        if factors.active(row):
            factors.verify(db, row, body.code)
    return issue(db, user, response, request.headers.get("x-client") == "native")


@router.post("/refresh", response_model=Tokens)
def refresh(body: Refresh, request: Request, response: Response, db=Depends(database)):
    raw = body.refresh or request.cookies.get("fin_refresh")
    if not raw:
        return Response(status_code=204)
    session = (
        db.execute(
            select(sessions)
            .where(
                sessions.c.digest == digest(raw),
                sessions.c.status == "active",
                sessions.c.expires > now(),
            )
            .with_for_update()
        )
        .mappings()
        .first()
    )
    if not session:
        denied()
    user = (
        db.execute(
            select(users).where(users.c.id == session.uid, users.c.status == "active")
        )
        .mappings()
        .first()
    )
    if not user:
        denied()
    return issue(db, user, response, bool(body.refresh), session)


@router.get("/me", response_model=PublicUser)
def me(user=Depends(current)):
    return user


def revoke(db, response, where):
    db.execute(sessions.update().where(where).values(status="revoked", updated=now()))
    db.commit()
    response.delete_cookie("fin_refresh", path="/api/v1/auth")
    return {"ok": True}


@router.post("/logout")
def logout(
    request: Request, response: Response, user=Depends(current), db=Depends(database)
):
    return revoke(
        db, response, (sessions.c.uid == user.id) & (sessions.c.id == request.state.sid)
    )


@router.post("/change-password")
def change(
    body: Change, response: Response, user=Depends(current), db=Depends(database)
):
    try:
        check(user.password_hash, body.password)
    except HTTPException as exc:
        raise HTTPException(409, "Check your current password.") from exc
    db.execute(
        users.update()
        .where(users.c.id == user.id)
        .values(password_hash=hasher.hash(body.new_password), updated=now())
    )
    from .demo_scope import room_enabled

    if room_enabled():
        db.execute(
            text("DELETE FROM phone_demo.recovery WHERE uid=:uid"), dict(uid=user.id)
        )
        db.execute(
            text("DELETE FROM phone_demo.factors WHERE uid=:uid AND NOT enabled"),
            dict(uid=user.id),
        )
    return revoke(db, response, sessions.c.uid == user.id)


class Erase(Input):
    password: Password
    confirmation: Literal["DELETE"]


@router.post("/erase")
def erase(body: Erase, response: Response, user=Depends(current), db=Depends(database)):
    try:
        check(user.password_hash, body.password)
    except HTTPException as exc:
        raise HTTPException(409, "Check password.") from exc
    erase_rows(db, user.id)
    if os.getenv("ERASURE_DIR"):
        try:
            record_request(user.id)
        except (OSError, RuntimeError) as exc:
            raise HTTPException(503, "Erasure journal unavailable") from exc
    db.commit()
    response.delete_cookie("fin_refresh", path="/api/v1/auth")
    return {"ok": True}


@router.get("/sessions")
def list_sessions(request: Request, user=Depends(current), db=Depends(database)):
    from .demo_scope import room_enabled

    trusted = {}
    if room_enabled():
        trusted = dict(
            db.execute(
                text("SELECT sid,label FROM phone_demo.trusted WHERE uid=:u"),
                dict(u=user.id),
            ).all()
        )
    c = sessions.c
    active = db.execute(
        select(c.id, c.created, c.updated, c.expires)
        .where(c.uid == user.id, c.status == "active", c.expires > now())
        .order_by(c.updated.desc())
    )
    return {
        "items": [
            dict(
                key=digest(r.id),
                current=r.id == request.state.sid,
                **(dict(trusted=trusted[r.id]) if r.id in trusted else {}),
                created=r.created,
                updated=r.updated,
                expires=r.expires,
            )
            for r in active
        ]
    }


@router.get("/sign-ins")
def sign_ins(user=Depends(current), db=Depends(database)):
    c = sessions.c
    return {
        "items": [
            r
            for r in db.scalars(
                select(c.created)
                .where(c.uid == user.id)
                .order_by(c.created.desc())
                .limit(20)
            )
        ]
    }


@router.post("/sessions/end-others")
def end_others(request: Request, user=Depends(current), db=Depends(database)):
    c = sessions.c
    db.execute(
        sessions.update()
        .where(c.uid == user.id, c.id != request.state.sid, c.status == "active")
        .values(status="revoked", updated=now())
    )
    db.commit()
    return {"ok": True}


class Rename(Input):
    name: Name


@router.put("/me", response_model=PublicUser)
def rename(body: Rename, user=Depends(current), db=Depends(database)):
    db.execute(
        users.update()
        .where(users.c.id == user.id)
        .values(name=body.name, updated=now())
    )
    db.commit()
    return dict(id=user.id, email=user.email, name=body.name)


class ResetWithCode(Input):
    email: EmailStr
    code: str = Field(min_length=32, max_length=64)
    new_password: Password


class VerifyPassword(Input):
    password: Password


def recovery_enabled():
    from .demo_scope import room_enabled

    if not room_enabled():
        raise HTTPException(404, "Recovery unavailable")


class RecoveryRequest(VerifyPassword):
    code: str | None = Field(default=None, pattern=r"^[0-9]{6}$")


@router.post("/recovery-code")
def issue_recovery(body: RecoveryRequest, user=Depends(current), db=Depends(database)):
    recovery_enabled()
    try:
        check(user.password_hash, body.password)
    except HTTPException as exc:
        raise HTTPException(409, "Check your current password.") from exc
    row = factors.read(db, user.id)
    if factors.active(row):
        factors.verify(db, row, body.code)
    code = secrets.token_hex(20)
    db.execute(
        text("""INSERT INTO phone_demo.recovery(uid,token) VALUES(:uid,:token)
    ON CONFLICT(uid) DO UPDATE SET token=excluded.token"""),
        dict(uid=user.id, token=digest(user.password_hash + code)),
    )
    db.commit()
    return {"code": code}


@router.post("/recover")
def recover(body: ResetWithCode, response: Response, db=Depends(database)):
    recovery_enabled()
    user = (
        db.execute(
            select(users)
            .where(users.c.email == body.email.lower(), users.c.status == "active")
            .with_for_update()
        )
        .mappings()
        .first()
    )
    if not user or not db.scalar(
        text(
            "DELETE FROM phone_demo.recovery WHERE uid=:uid AND token=:token RETURNING uid"
        ),
        dict(uid=user.id, token=digest(user.password_hash + body.code)),
    ):
        denied()
    db.execute(
        users.update()
        .where(users.c.id == user.id)
        .values(password_hash=hasher.hash(body.new_password), updated=now())
    )
    factors.clear(db, user.id)
    return revoke(db, response, sessions.c.uid == user.id)


class EndSession(Input):
    key: str = Field(min_length=64, max_length=64)


@router.post("/sessions/end")
def end_session(
    body: EndSession, request: Request, user=Depends(current), db=Depends(database)
):
    c = sessions.c
    sid = next(
        (
            sid
            for sid in db.scalars(
                select(c.id).where(
                    c.uid == user.id, c.status == "active", c.id != request.state.sid
                )
            )
            if digest(sid) == body.key
        ),
        None,
    )
    if not sid:
        raise HTTPException(409, "Session no longer available.")
    db.execute(
        sessions.update()
        .where(c.uid == user.id, c.id == sid)
        .values(status="revoked", updated=now())
    )
    db.commit()
    return {"ok": True}


class FactorAction(VerifyPassword):
    action: Literal["begin", "enable", "disable"]
    code: str | None = Field(default=None, pattern=r"^[0-9]{6}$")


@router.get("/factor")
def factor_status(user=Depends(current), db=Depends(database)):
    recovery_enabled()
    return {
        "enabled": factors.active(factors.read(db, user.id)),
        "recoveryAvailable": bool(
            db.scalar(
                text("SELECT 1 FROM phone_demo.recovery WHERE uid=:uid"),
                dict(uid=user.id),
            )
        ),
    }


@router.post("/factor")
def factor(
    body: FactorAction, request: Request, user=Depends(current), db=Depends(database)
):
    recovery_enabled()
    try:
        check(user.password_hash, body.password)
    except HTTPException as exc:
        raise HTTPException(409, "Check your password.") from exc
    if body.action == "begin":
        return factors.begin(db, user)
    row = factors.read(db, user.id)
    if factors.active(row) != (body.action == "disable"):
        raise HTTPException(409, "Settings changed. Reopen authenticator setup.")
    factors.verify(db, row, body.code)
    if body.action == "disable":
        factors.clear(db, user.id)
    db.execute(
        sessions.update()
        .where(sessions.c.uid == user.id, sessions.c.id != request.state.sid)
        .values(status="revoked", updated=now())
    )
    db.commit()
    return {"ok": True}


class ChangeEmail(VerifyPassword):
    email: EmailStr
    code: str | None = Field(default=None, pattern=r"^[0-9]{6}$")


@router.post("/change-email")
def change_email(
    body: ChangeEmail, response: Response, user=Depends(current), db=Depends(database)
):
    recovery_enabled()
    try:
        check(user.password_hash, body.password)
    except HTTPException as exc:
        raise HTTPException(409, "Check your password.") from exc
    if body.email.lower() == user.email:
        raise HTTPException(409, "Choose a different email.")
    row = factors.read(db, user.id)
    if factors.active(row):
        factors.verify(db, row, body.code)
    db.execute(
        text("DELETE FROM phone_demo.recovery WHERE uid=:uid"), dict(uid=user.id)
    )
    db.execute(
        users.update()
        .where(users.c.id == user.id)
        .values(email=body.email.lower(), updated=now())
    )
    return revoke(db, response, sessions.c.uid == user.id)


class Trust(VerifyPassword):
    label: str = Field(default="", max_length=48)
    code: str | None = Field(default=None, pattern=r"^[0-9]{6}$")
    action: Literal["trust", "forget", "endUnknown"]


@router.post("/trust")
def trust(body: Trust, request: Request, user=Depends(current), db=Depends(database)):
    recovery_enabled()
    try:
        check(user.password_hash, body.password)
    except HTTPException as exc:
        raise HTTPException(409, "Check your password.") from exc
    factor = factors.read(db, user.id)
    if factors.active(factor):
        factors.verify(db, factor, body.code)
    args = dict(u=user.id, s=request.state.sid)
    if body.action == "trust":
        label = body.label.strip()
        if not label or not label.isprintable():
            raise HTTPException(409, "Enter a short device name.")
        db.execute(
            text("""INSERT INTO phone_demo.trusted(uid,sid,label) VALUES(:u,:s,:label)
              ON CONFLICT(uid,sid) DO UPDATE SET label=excluded.label"""),
            dict(args, label=label),
        )
    elif body.action == "forget":
        db.execute(text("DELETE FROM phone_demo.trusted WHERE uid=:u AND sid=:s"), args)
    else:
        db.execute(
            text("""UPDATE public.sessions SET status='revoked',updated=now()
            WHERE uid=:u AND id<>:s AND status='active' AND id NOT IN
            (SELECT sid FROM phone_demo.trusted WHERE uid=:u)"""),
            args,
        )
    db.commit()
    return {"ok": True}
