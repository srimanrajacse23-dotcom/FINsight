import unittest

import httpx

from tool.watch_release import ORIGIN, probe


class TestRelease(unittest.TestCase):
    def check_service(self, build=7, commit="a", status=401, ready="ready"):
        def serve(request):
            responses = {
                "/ready": {"status": ready},
                "/health": {"status": "ok"},
                "/api/v1/release": {
                    "androidBuild": 7,
                    "androidVersion": "1.5.0",
                    "commit": "a",
                },
            }
            if request.url.path == "/api/v1/pulse":
                return httpx.Response(status)
            return httpx.Response(200, json=responses[request.url.path])

        with httpx.Client(
            transport=httpx.MockTransport(serve), base_url=ORIGIN
        ) as client:
            return probe(client, build, commit)

    def test_release_identity_and_readiness(self):
        self.assertEqual(self.check_service(), "1.5.0")
        for fault in [
            {"build": 6},
            {"commit": "b"},
            {"status": 200},
            {"ready": "unavailable"},
        ]:
            with self.subTest(fault=fault), self.assertRaises(ValueError):
                self.check_service(**fault)
