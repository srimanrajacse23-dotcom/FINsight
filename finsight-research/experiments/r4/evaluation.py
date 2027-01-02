"""Outcome joins and metrics only after frozen inference."""

from collections import Counter
from itertools import combinations
import numpy as np
from sklearn.metrics import (
    average_precision_score,
    roc_auc_score,
    precision_recall_curve,
    auc,
)
from generator.config import PROFILES
from .data_loader import TYPES


def ratio(num, den):
    return num / den if den else 0.0


def metrics(y: np.ndarray, scores: np.ndarray, cut: float) -> dict:
    y = np.asarray(y, dtype=bool)
    if len(y) != len(scores) or not np.isfinite(scores).all():
        raise ValueError("score alignment or invalid scores")
    pred = scores >= cut
    tp = int((y & pred).sum())
    fp = int(pred.sum()) - tp
    fn = int(y.sum()) - tp
    tn = len(y) - tp - fp - fn
    recall = ratio(tp, tp + fn)
    spec = ratio(tn, tn + fp)
    both = bool((tp + fn) * (tn + fp))
    if both:
        precision, r, _ = precision_recall_curve(y, scores)
    return dict(
        n=len(y),
        positive=tp + fn,
        negative=tn + fp,
        prevalence=ratio(tp + fn, len(y)),
        normal_per_positive=(tn + fp) / (tp + fn) if tp + fn else None,
        threshold=float(cut),
        tp=tp,
        tn=tn,
        fp=fp,
        fn=fn,
        alerts=tp + fp,
        detected=tp,
        missed=fn,
        precision=ratio(tp, tp + fp),
        recall=recall,
        f1=ratio(2 * tp, 2 * tp + fp + fn),
        f2=ratio(5 * tp, 5 * tp + fp + 4 * fn),
        accuracy=ratio(tp + tn, len(y)),
        specificity=spec,
        fpr=ratio(fp, tn + fp),
        fnr=ratio(fn, fn + tp),
        balanced_accuracy=(recall + spec) / 2,
        mcc=ratio(
            tp * tn - fp * fn, ((tp + fp) * (tp + fn) * (tn + fp) * (tn + fn)) ** 0.5
        ),
        average_precision=float(average_precision_score(y, scores)) if both else None,
        pr_auc=float(auc(r, precision)) if both else None,
        roc_auc=float(roc_auc_score(y, scores)) if both else None,
    )


def breakdown(truth: np.ndarray, scores: np.ndarray, cut: float):
    y = truth["kind"] > 0
    hit = scores >= cut
    profiles = []
    types = []
    groups = []
    for i, p in enumerate(PROFILES):
        mask = truth["profile"] == i
        profiles.append(dict(profile=p, **metrics(y[mask], scores[mask], cut)))
    for i, k in enumerate(TYPES[1:], 1):
        mask = truth["kind"] == i
        positives = int(mask.sum())
        detected = int(hit[mask].sum())
        sizes = Counter(truth["group"][mask])
        caught = Counter(truth["group"][mask & hit])
        for g, n in sorted(sizes.items()):
            groups.append(
                dict(
                    kind=k,
                    group_id=g.decode(),
                    size=n,
                    detected=caught[g],
                    fraction=caught[g] / n,
                )
            )
        types.append(
            dict(
                kind=k,
                positive=positives,
                detected=detected,
                missed=positives - detected,
                recall=ratio(detected, positives),
                groups=len(sizes),
                groups_detected=len(caught),
                groups_missed=len(sizes) - len(caught),
                group_recall=ratio(len(caught), len(sizes)),
            )
        )
    return profiles, types, groups


def compare(
    truth: np.ndarray, predictions: dict, observed: dict, cfg: dict, arms: int
) -> dict:
    """Paired, profile-stratified user-cluster bootstrap for test F1."""
    b = cfg["replicates"]
    alpha = 1 - cfg["confidence"]
    rng = np.random.default_rng(cfg["seed"])
    users, index = np.unique(truth["user"], return_inverse=True)
    profiles = np.zeros(len(users), dtype=int)
    profiles[index] = truth["profile"]
    weights = np.zeros((b, len(users)))
    for p in np.unique(profiles):
        ids = np.flatnonzero(profiles == p)
        weights[:, ids] = rng.multinomial(
            len(ids), np.full(len(ids), 1 / len(ids)), size=b
        )
    y = truth["kind"] > 0
    results = {}
    samples = {}
    for key, hit in predictions.items():
        counts = np.column_stack(
            [
                np.bincount(index, weights=mask, minlength=len(users))
                for mask in (hit & y, hit, y)
            ]
        )
        tp, alerts, positives = (weights @ counts).T
        rep = 2 * tp / np.maximum(1, alerts + positives)
        samples[key] = rep
        results[key] = np.quantile(rep, [alpha / 2, 1 - alpha / 2]).tolist()
    pairs = list(combinations(samples, 2))
    diffs = []
    max_error = np.zeros(b)
    for a, d in pairs:
        change = observed[a]["f1"] - observed[d]["f1"]
        boot = samples[a] - samples[d]
        max_error = np.maximum(max_error, abs(boot - change))
        base = observed[d]["f1"]
        diffs.append(
            dict(
                left=a,
                right=d,
                f1_difference=change,
                relative_f1_percent=100 * change / base if base else None,
                average_precision_difference=observed[a]["average_precision"]
                - observed[d]["average_precision"],
                paired_interval=np.quantile(boot, [alpha / 2, 1 - alpha / 2]).tolist(),
            )
        )
    width = float(np.quantile(max_error, 1 - alpha / arms))
    for row in diffs:
        row["simultaneous_interval"] = [
            row["f1_difference"] - width,
            row["f1_difference"] + width,
        ]
    return dict(
        method="paired profile-stratified user bootstrap, maximum absolute centered F1 difference error within scenario and Bonferroni across scenarios",
        users=len(users),
        arms=arms,
        settings=cfg,
        f1_intervals=results,
        comparisons=diffs,
    )
