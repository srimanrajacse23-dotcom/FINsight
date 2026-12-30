from pathlib import Path
from secrets import token_hex
from tempfile import TemporaryDirectory
from unittest import TestCase

from tool.preflight import check


class PilotTest(TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name).resolve()
        web = self.root / "web"
        web.mkdir()
        self.journal = self.root / "journal"
        self.journal.mkdir(mode=0o700)
        for name in [
            "index.html",
            "main.dart.js",
            "flutter_bootstrap.js",
            "release.txt",
        ]:
            (web / name).write_text("a" * 40)
        self.env = {
            "FINSIGHT_DEPLOYMENT": "hosted",
            "FINSIGHT_REGISTRATION": "closed",
            "WEB_ORIGIN": "https://pilot.example.org",
            "COOKIE_SECURE": "true",
            "JWT_SECRET": token_hex(32),
            "POLICY_SECRET": token_hex(32),
            "DATABASE_URL": "postgresql+psycopg://localhost/finsight",
            "WEB_DIR": str(web),
            "ERASURE_DIR": str(self.journal),
        }

    def test_valid_targets(self):
        for target in [
            "//localhost/finsight",
            "///finsight?host=/run/postgresql",
            "//pilot/finsight?sslmode=verify-full",
        ]:
            self.assertEqual(
                check(self.env | {"DATABASE_URL": "postgresql+psycopg:" + target}), []
            )

    def test_reject_unsafe_settings(self):
        for key, value in [
            ("FINSIGHT_DEPLOYMENT", "local"),
            ("FINSIGHT_REGISTRATION", "open"),
            ("FINSIGHT_DEMO_ADMINS", "user"),
            ("COOKIE_SECURE", "false"),
            ("WEB_ORIGIN", "https://pilot:bad"),
            ("WEB_ORIGIN", "http://pilot"),
            ("DATABASE_URL", "postgresql+psycopg://remote/finsight"),
            ("DATABASE_URL", "postgresql+psycopg://localhost/finsight?host=remote"),
            ("JWT_SECRET", "tiny"),
            ("WEB_DIR", str(self.root)),
        ]:
            self.assertIn(key, check(self.env | {key: value}))
        self.assertTrue(check(self.env | {"JWT_SECRET": self.env["POLICY_SECRET"]}))
        nested = Path(self.env["WEB_DIR"]) / "journal"
        nested.mkdir(mode=0o700)
        self.assertTrue(check(self.env | {"ERASURE_DIR": str(nested)}))
        self.journal.chmod(0o755)
        self.assertIn("ERASURE_DIR", check(self.env))
