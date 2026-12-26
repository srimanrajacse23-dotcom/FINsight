import json
import logging
import os

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from fastapi.staticfiles import StaticFiles
from sqlalchemy import text
from sqlalchemy.exc import DataError, IntegrityError, SQLAlchemyError

from . import api, auth, work
from .database import engine
from .documents import limit
from .intelligence.api import router as intelligence
from .intelligence.history import router as history
from .limits import limits, windows

app = FastAPI(title="FINsight", version="1.0")
for routes in (auth.router, api.router, intelligence, history, work.router):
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
            key in limits
            and request.method == "POST"
            and not windows.allow(
                (request.client.host if request.client else "unknown", key), limits[key]
            )
        ):
            return JSONResponse(
                {"detail": "Retry in one minute"},
                429,
                headers={"Retry-After": "60", "Cache-Control": "no-store"},
            )
        size = request.headers.get("content-length")
        if request.method in ("POST", "PUT") and (
            not size
            or int(size)
            > (limit * 4 // 3 if request.url.path.endswith("/insurance") else limit)
            + 16384
        ):
            return JSONResponse({"detail": "Invalid body size"}, 413)
    response = await call_next(request)
    response.headers["Cache-Control"] = "no-store"
    response.headers["X-Content-Type-Options"] = "nosniff"
    route = request.scope.get("route")
    logging.getLogger("uvicorn.error").info(
        json.dumps(
            dict(
                route=getattr(route, "path", "static"),
                method=request.method,
                status=response.status_code,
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


@app.get("/health")
def health():
    with engine.connect() as db:
        db.execute(text("select 1"))
    return {"status": "ok"}


if os.getenv("WEB_DIR"):
    app.mount("/", StaticFiles(directory=os.environ["WEB_DIR"], html=True))
