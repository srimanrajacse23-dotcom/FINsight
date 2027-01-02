"""Stable random stream addressing without shared mutable RNG state."""

from dataclasses import dataclass

import numpy as np


@dataclass(frozen=True)
class RandomManager:
    seed: int

    def stream(self, user_id: str, component: str) -> np.random.Generator:
        """Return a fresh stream. Keep the returned generator for successive draws."""
        if not user_id or not component:
            raise ValueError("user_id and component must be nonempty")
        # 256 separates two UTF-8 byte sequences without ambiguous concatenation.
        key = (*user_id.encode("utf-8"), 256, *component.encode("utf-8"))
        sequence = np.random.SeedSequence(self.seed, spawn_key=key)
        return np.random.Generator(np.random.PCG64(sequence))
