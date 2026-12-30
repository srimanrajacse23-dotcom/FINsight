"""Read the web unit's inherited environment. Never print supplied values."""

import os
import re
from pathlib import Path
from urllib.parse import parse_qs, urlsplit


def check(env):
    failures = []

    def require(condition, name):
        if not condition:
            failures.append(name)

    for key, value in (
        ("FINSIGHT_DEPLOYMENT", "hosted"),
        ("COOKIE_SECURE", "true"),
        ("FINSIGHT_REGISTRATION", "closed"),
    ):
        require(env.get(key) == value, key)
    require(not env.get("FINSIGHT_DEMO_ADMINS"), "FINSIGHT_DEMO_ADMINS")
    for key in ("JWT_SECRET", "POLICY_SECRET"):
        secret = env.get(key, "")
        require(len(secret) >= 32 and len(set(secret)) >= 10, key)
    require(env.get("JWT_SECRET") != env.get("POLICY_SECRET"), "distinct keys")
    try:
        value = env.get("WEB_ORIGIN", "")
        origin = urlsplit(value)
        require(
            origin.hostname
            and origin.port not in (0, 443)
            and re.fullmatch(r"https://[a-z0-9.-]+(:[0-9]+)?", value),
            "WEB_ORIGIN",
        )
    except ValueError:
        failures.append("WEB_ORIGIN")
    try:
        db = urlsplit(env.get("DATABASE_URL", ""))
        options = parse_qs(db.query, keep_blank_values=True)
        local = db.hostname in ("localhost", "127.0.0.1", "::1")
        socket = (
            not db.netloc
            and len(options.get("host", [])) == 1
            and options["host"][0].startswith("/")
            and "," not in options["host"][0]
        )
        require(
            db.scheme == "postgresql+psycopg"
            and (db.hostname or socket)
            and db.port != 0
            and db.path == "/finsight"
            and not db.fragment
            and not options.keys() & {"hostaddr", "service", "dbname"}
            and (socket or "host" not in options)
            and (socket or local or options.get("sslmode") == ["verify-full"]),
            "DATABASE_URL",
        )
    except ValueError:
        failures.append("DATABASE_URL")
    for key in ("ERASURE_DIR", "WEB_DIR"):
        try:
            folder = Path(env.get(key, ""))
            valid = folder.is_absolute() and folder.is_dir()
            if key == "ERASURE_DIR":
                valid = (
                    valid
                    and not folder.is_symlink()
                    and not folder.stat().st_mode & 0o077
                    and os.access(folder, os.W_OK | os.X_OK)
                )
            else:
                valid = valid and all(
                    (folder / name).is_file() and (folder / name).stat().st_size
                    for name in (
                        "index.html",
                        "main.dart.js",
                        "flutter_bootstrap.js",
                        "release.txt",
                    )
                )
                valid = valid and re.fullmatch(
                    "[a-f0-9]{40}", (folder / "release.txt").read_text().strip()
                )
            require(valid, key)
        except (OSError, ValueError):
            failures.append(key)
    if not failures:
        web = Path(env["WEB_DIR"]).resolve()
        journal = Path(env["ERASURE_DIR"]).resolve()
        require(
            not journal.is_relative_to(web) and not web.is_relative_to(journal),
            "separate journal storage",
        )
    return failures


if __name__ == "__main__":
    errors = check(os.environ)
    if errors:
        raise SystemExit(
            "Hosted pilot configuration rejected. Check " + ", ".join(errors)
        )
    print("Hosted pilot configuration accepted")
