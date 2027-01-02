"""Unsupervised fits. No label or identifier arguments."""

from dataclasses import dataclass
import numpy as np
from sklearn.ensemble import IsolationForest
from sklearn.neighbors import LocalOutlierFactor
from sklearn.preprocessing import OneHotEncoder, StandardScaler
from sklearn.svm import OneClassSVM
from .data_loader import COLUMNS, CAT

STAT = ("zscore", "iqr", "mad")
MODELS = (*STAT, "isolation", "lof", "svm", "hybrid")


def select(names: list[str]) -> list[int]:
    if not names or len(set(names)) != len(names) or not set(names) <= set(COLUMNS):
        raise ValueError("Only unique R3 predictor columns allowed")
    return [COLUMNS.index(n) for n in names]


class Transform:
    def __init__(self, names: list[str], scale: bool):
        select(names)
        self.nums = [COLUMNS.index(n) for n in names if n not in CAT]
        self.cats = [COLUMNS.index(n) for n in names if n in CAT]
        self.scale = scale
        self.encoder = OneHotEncoder(
            handle_unknown="ignore", sparse_output=False, dtype=np.float32
        )
        self.scaler = StandardScaler()

    def numeric(self, x: np.ndarray) -> np.ndarray:
        values = x[:, self.nums].astype(np.float32)
        if self.scale:
            return np.sign(values) * np.log1p(np.abs(values))
        return values

    def fit(self, train: np.ndarray):
        if self.cats:
            self.encoder.fit(train[:, self.cats])
        if self.nums and self.scale:
            self.scaler.fit(self.numeric(train))
        return self

    def transform(self, x: np.ndarray) -> np.ndarray:
        values = self.numeric(x)
        if self.nums and self.scale:
            values = self.scaler.transform(values)
        if self.cats:
            values = np.column_stack([values, self.encoder.transform(x[:, self.cats])])
        return np.ascontiguousarray(values)


class Statistical:
    def __init__(self, method: str, k: float):
        self.method = method
        self.k = k

    def fit(self, x: np.ndarray):
        self.params = {}
        for key in [None, *np.unique(x[:, 1])]:
            a = (x[:, 0] if key is None else x[x[:, 1] == key, 0]).astype(float)
            if self.method == "zscore":
                lo = hi = a.mean()
                scale = a.std()
            elif self.method == "iqr":
                lo, hi = np.percentile(a, [25, 75])
                scale = hi - lo
            else:
                lo = hi = np.median(a)
                scale = 1.4826 * np.median(abs(a - lo))
            self.params[key] = (lo, hi, max(1.0, scale))
        return self

    def score(self, x: np.ndarray) -> np.ndarray:
        out = np.empty(len(x))
        for key in np.unique(x[:, 1]):
            mask = x[:, 1] == key
            a = x[mask, 0]
            lo, hi, scale = self.params.get(key, self.params[None])
            out[mask] = np.maximum(lo - a, a - hi) / scale
        return out - self.k if self.method == "iqr" else out


class Novelty:
    def __init__(self, method: str, cfg: dict, param, train: np.ndarray):
        lim = cfg["limits"]
        self.batch = lim["batch"]
        scale = method == "lof" or (method == "svm" and cfg["svm"]["scale"])
        self.pre = Transform(cfg["features"], scale).fit(train)
        self.sample = None
        if method == "isolation":
            self.model = IsolationForest(
                **cfg["forest"], random_state=cfg["seed"], n_jobs=1
            )
            data = train
        else:
            size = min(len(train), cfg[method]["samples"])
            self.sample = np.random.default_rng(cfg["seed"]).choice(
                len(train), size, replace=False
            )
            data = train[self.sample]
            if method == "lof":
                self.model = LocalOutlierFactor(
                    n_neighbors=param, novelty=True, algorithm="brute", n_jobs=1
                )
            else:
                self.model = OneClassSVM(
                    kernel=cfg["svm"]["kernel"],
                    gamma=param,
                    nu=cfg["svm"]["nu"],
                    cache_size=lim["cache_mb"],
                )
        self.dtype = np.float32 if method == "isolation" else np.float64
        self.model.fit(self.pre.transform(data).astype(self.dtype, copy=False))

    def score(self, x: np.ndarray) -> np.ndarray:
        pieces = []
        for i in range(0, len(x), self.batch):
            data = self.pre.transform(x[i : i + self.batch]).astype(
                self.dtype, copy=False
            )
            pieces.append(-self.model.score_samples(data))
        return np.concatenate(pieces)


def components(x: np.ndarray, mad: np.ndarray, forest: np.ndarray) -> np.ndarray:
    amount, count, total, week, month = (
        x[:, COLUMNS.index(k)].astype(float)
        for k in (
            "amount_paise",
            "category_prior_count",
            "category_prior_total_paise",
            "previous_7d_count",
            "previous_30d_count",
        )
    )
    relative = np.where(
        count > 0, abs(np.log1p(amount) - np.log1p(total / np.maximum(count, 1))), 0
    )
    expected = month * 7 / 30
    frequency = abs(week - expected) / np.sqrt(1 + expected * 23 / 30)
    return np.column_stack([mad, forest, relative, frequency])


@dataclass
class Tail:
    reference: np.ndarray

    def transform(self, values: np.ndarray) -> np.ndarray:
        n = len(self.reference)
        # Inclusive upper-tail probability with one pseudo-observation.
        return np.column_stack(
            [
                -np.log((1 + n - np.searchsorted(a, b, side="left")) / (n + 1))
                for a, b in zip(self.reference.T, values.T, strict=True)
            ]
        )
