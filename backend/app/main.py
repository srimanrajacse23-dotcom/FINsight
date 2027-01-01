import json
import logging
import os
from time import perf_counter
from urllib.parse import urlsplit
from uuid import uuid4

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from fastapi.staticfiles import StaticFiles
from sqlalchemy import text
from sqlalchemy.exc import DataError, IntegrityError, SQLAlchemyError
from starlette.concurrency import run_in_threadpool

from . import (
    api,
    auth,
    business,
    conversation,
    demo,
    desk,
    insights,
    market,
    operations,
    personal_plan,
    planner,
    pulse,
    receipts,
    rooms,
    shared_limits,
    studio,
    team,
    treasury,
    vault,
    wallet,
    work,
    work_coach,
)
from .database import engine
from .documents import limit
from .intelligence.api import router as intelligence
from .intelligence.history import router as history
from .limits import limits, windows
from .retention import journal_root


def check_deployment():
    mode = os.getenv("FINSIGHT_DEPLOYMENT", "local")
    if mode not in ("local", "showcase", "hosted"):
        raise RuntimeError("Invalid deployment mode")
    if mode != "hosted":
        return
    origin = urlsplit(os.getenv("WEB_ORIGIN", ""))
    if (
        origin.scheme != "https"
        or not origin.hostname
        or origin.username is not None
        or origin.port == 0
        or origin.path
        or origin.query
        or origin.fragment
        or os.getenv("COOKIE_SECURE", "true") != "true"
    ):
        raise RuntimeError("Hosted mode requires an HTTPS origin and secure cookies")
    journal_root()


check_deployment()
hosted = os.getenv("FINSIGHT_DEPLOYMENT") == "hosted"
app = FastAPI(
    title="FINsight", version="1.0", openapi_url=None if hosted else "/openapi.json"
)
for routes in (
    auth.router,
    api.router,
    intelligence,
    conversation.router,
    history,
    work.router,
    work_coach.router,
    treasury.router,
    business.router,
    desk.router,
    demo.router,
    rooms.router,
    team.router,
    studio.router,
    planner.router,
    receipts.router,
    insights.router,
    operations.router,
    market.router,
    pulse.router,
    personal_plan.router,
    wallet.router,
    vault.router,
):
    app.include_router(routes, prefix="/api/v1")


@app.middleware("http")
async def security(request: Request, call_next):
    if request.url.path.startswith("/api/"):
        if request.method != "GET" and request.headers.get("origin") not in (
            None,
            os.getenv("WEB_ORIGIN"),
        ):
            return JSONResponse({"detail": "Origin denied"}, 403)
        key = request.url.path.removeprefix("/api/v1/").rstrip("/")
        if (
            key in {"export/ledger", "work-coach/models/local"}
            and request.method == "GET"
        ):
            limited = True
        else:
            limited = request.method == "POST"
        if (
            hosted
            and key == "auth/register"
            and request.method == "POST"
            and os.getenv("FINSIGHT_REGISTRATION") != "open"
            and not (
                os.getenv("FINSIGHT_REGISTRATION") == "native"
                and request.headers.get("x-client") == "native"
                and "origin" not in request.headers
            )
        ):
            return JSONResponse(
                {"detail": "Registration is closed for this beta."}, 403
            )
        if key in limits and limited:
            identity = (request.client.host if request.client else "unknown", key)
            if hosted:
                try:
                    allowed = await run_in_threadpool(
                        shared_limits.allow, engine, auth.secret, identity, limits[key]
                    )
                except SQLAlchemyError:
                    return JSONResponse(
                        {"detail": "Service temporarily unavailable"}, 503
                    )
            else:
                allowed = windows.allow(identity, limits[key])
            if not allowed:
                return JSONResponse(
                    {"detail": "Retry in one minute"},
                    429,
                    headers={"Retry-After": "60", "Cache-Control": "no-store"},
                )
        size = request.headers.get("content-length")
        if request.method in ("POST", "PUT") and (
            not size
            or not size.isascii()
            or not size.isdecimal()
            or len(size) > 12
            or int(size)
            > (limit * 4 // 3 if request.url.path.endswith("/insurance") else limit)
            + 16384
        ):
            return JSONResponse({"detail": "Invalid body size"}, 413)
    return await call_next(request)


@app.middleware("http")
async def response_policy(request: Request, call_next):
    start = perf_counter()
    request_id = uuid4().hex
    if (
        hosted
        and request.headers.get("host", "").lower()
        != urlsplit(os.environ["WEB_ORIGIN"]).netloc.lower()
    ):
        response = JSONResponse({"detail": "Invalid host"}, 400)
    else:
        response = await call_next(request)
    response.headers["Content-Security-Policy"] = (
        "frame-ancestors 'none'; base-uri 'self'; object-src 'none'"
    )
    response.headers["Permissions-Policy"] = (
        "camera=(self), microphone=(self), geolocation=()"
        if os.getenv("FINSIGHT_LOCAL_DICTATION") == "1"
        else "camera=(self), microphone=(), geolocation=()"
    )
    response.headers["Cache-Control"] = "no-store"
    response.headers["X-Content-Type-Options"] = "nosniff"
    response.headers["Referrer-Policy"] = "no-referrer"
    response.headers["X-Frame-Options"] = "DENY"
    response.headers["Cross-Origin-Resource-Policy"] = "same-origin"
    if request.url.path.startswith("/api/"):
        response.headers["Content-Security-Policy"] = (
            "frame-ancestors 'none'; default-src 'none'; base-uri 'none'; form-action 'none'"
        )
    if hosted:
        response.headers["Strict-Transport-Security"] = "max-age=31536000"
    response.headers["X-Request-ID"] = request_id
    route = request.scope.get("route")
    logging.getLogger("uvicorn.error").info(
        json.dumps(
            dict(
                route=getattr(route, "path", "static"),
                method=request.method,
                status=response.status_code,
                request_id=request_id,
                elapsed_ms=round((perf_counter() - start) * 1000, 2),
            )
        )
    )
    return response


@app.exception_handler(RequestValidationError)
async def invalid(request, exc):
    return JSONResponse({"detail": "Check the supplied fields"}, 422)


@app.exception_handler(SQLAlchemyError)
async def database_problem(request, exc):
    if isinstance(exc, (IntegrityError, DataError)):
        return JSONResponse({"detail": "Duplicate or invalid record"}, 409)
    return JSONResponse({"detail": "Database unavailable"}, 503)


@app.get("/ready")
def ready():
    try:
        with engine.connect() as db:
            revisions = (
                db.execute(text("select version_num from alembic_version"))
                .scalars()
                .all()
            )
        if revisions == ["1220"] and (
            not hosted or os.access(journal_root(), os.W_OK | os.X_OK)
        ):
            return {"status": "ready"}
    except (SQLAlchemyError, OSError, RuntimeError):
        pass
    return JSONResponse({"status": "unavailable"}, 503)


@app.get("/health")
def health():
    with engine.connect() as db:
        db.execute(text("select 1"))
    return {"status": "ok"}


if os.getenv("WEB_DIR"):
    app.mount("/", StaticFiles(directory=os.environ["WEB_DIR"], html=True))
