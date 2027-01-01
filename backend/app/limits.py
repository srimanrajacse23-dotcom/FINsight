"""Process-local, bounded sliding windows for expensive operations."""

from collections import OrderedDict, deque
from threading import Lock
from time import monotonic


class Windows:
    def __init__(self):
        self.buckets = OrderedDict()
        self.lock = Lock()

    def allow(self, key, limit, clock=monotonic):
        with self.lock:
            now = clock()
            bucket = self.buckets.pop(key, deque())
            while bucket and bucket[0] <= now - 60:
                bucket.popleft()
            self.buckets[key] = bucket
            if len(self.buckets) > 4096:
                self.buckets.popitem(last=False)
            if len(bucket) >= limit:
                return False
            bucket.append(now)
            return True


windows = Windows()
limits = {
    "export/ledger": 6,
    "work-coach/models/local": 12,
    "work-coach/business": 30,
    "work-coach/freelancer": 30,
    "work-coach/merchant": 30,
    "demo/start": 6,
    "demo/invite": 8,
    "demo/join": 8,
    "demo/clear": 6,
    "receipts/extract": 30,
    "wallet/lookup": 45,
    "wallet/receive": 30,
    "household": 40,
    **{
        f"household/coach/{p}": 30
        for p in ("personal", "merchant", "business", "freelancer")
    },
    "auth/login": 30,
    "auth/register": 30,
    "auth/recover": 5,
    "auth/factor": 8,
    "auth/trust": 6,
    "auth/change-email": 5,
    "auth/recovery-code": 5,
    "auth/sessions/end": 10,
    "auth/erase": 5,
    "auth/change-password": 5,
    "coach/query": 30,
    "coach/chat": 12,
    "work/business/viewer": 15,
}
