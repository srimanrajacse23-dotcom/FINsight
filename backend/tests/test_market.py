from datetime import UTC, datetime, timedelta

import httpx
import pytest

from app import market


def test_units_and_validation():
    stamp = datetime(2026, 1, 1, tzinfo=UTC)

    def parse(price, currency="INR"):
        return market.parse(
            '{"symbol":"XAU","currency":"'
            + currency
            + '","price":'
            + price
            + ',"updatedAt":"2026-01-01T00:00:00Z"}',
            stamp,
        )

    assert parse("311034.768") == (1000000, stamp)
    for bad in ("-10", "null", "true", "NaN", "0", "1e99"):
        with pytest.raises(ValueError):
            parse(bad)
    with pytest.raises(ValueError):
        parse("100", "USD")


def test_offline_and_old_prices(monkeypatch):
    calls = []

    def fail(url, **kwargs):
        calls.append(url)
        raise httpx.TimeoutException("offline")

    monkeypatch.setattr(market.httpx, "get", fail)
    monkeypatch.setattr(market, "_last", None)
    monkeypatch.setattr(market, "_failed", False)
    monkeypatch.setattr(market, "_retry", 0)
    assert market.quote() == market.quote() == {"status": "unavailable"}
    assert len(calls) == 1
    monkeypatch.setattr(market, "_last", (123, datetime.now(UTC) - timedelta(hours=1)))
    assert market.quote()["status"] == "stale"
