"""Thread-safe round-robin API key ring with failure cooldown tracking."""

from __future__ import annotations

import threading
import time
from collections.abc import Callable, Sequence


class KeyRing:
    """Selects API keys round-robin while deprioritizing keys in cooldown."""

    def __init__(
        self,
        keys: Sequence[str],
        *,
        cooldown_s: float = 60.0,
        clock: Callable[[], float] = time.monotonic,
    ) -> None:
        normalized = tuple(k for k in keys if k)
        if not normalized:
            raise ValueError("KeyRing requires at least one key")
        if cooldown_s < 0:
            raise ValueError("cooldown_s must be non-negative")

        self._keys = normalized
        self._cooldown_s = float(cooldown_s)
        self._clock = clock
        self._lock = threading.Lock()
        self._cursor = 0
        self._cooldown_until: dict[str, float] = {}

    def __len__(self) -> int:
        return len(self._keys)

    def __repr__(self) -> str:
        return f"KeyRing(count={len(self._keys)}, cooldown_s={self._cooldown_s})"

    def order(self) -> list[str]:
        """Return candidate keys for one request: healthy round-robin, then cooling."""
        with self._lock:
            now = self._clock()
            count = len(self._keys)
            start = self._cursor % count
            rotated = [
                ((start + offset) % count, self._keys[(start + offset) % count])
                for offset in range(count)
            ]

            healthy: list[str] = []
            cooling: list[tuple[float, str]] = []
            first_healthy_idx: int | None = None
            for idx, key in rotated:
                until = self._cooldown_until.get(key)
                if until is not None and until > now:
                    cooling.append((until, key))
                else:
                    self._cooldown_until.pop(key, None)
                    if first_healthy_idx is None:
                        first_healthy_idx = idx
                    healthy.append(key)

            self._cursor = ((start if first_healthy_idx is None else first_healthy_idx) + 1) % count
            cooling.sort(key=lambda item: item[0])
            return healthy + [key for _, key in cooling]

    def mark_failed(self, key: str, *, cooldown_s: float | None = None) -> None:
        """Put ``key`` in cooldown so healthy keys are tried first."""
        duration = self._cooldown_s if cooldown_s is None else cooldown_s
        if duration <= 0 or key not in self._keys:
            return
        with self._lock:
            until = self._clock() + duration
            existing = self._cooldown_until.get(key, 0.0)
            if until > existing:
                self._cooldown_until[key] = until

    def mark_succeeded(self, key: str) -> None:
        """Clear any cooldown state for ``key`` after a successful response."""
        with self._lock:
            self._cooldown_until.pop(key, None)
