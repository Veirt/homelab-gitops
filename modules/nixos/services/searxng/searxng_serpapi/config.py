"""Configuration parsing and validation for the SearXNG SerpAPI plugin."""

from __future__ import annotations

import json
import logging
import math
import os
from collections.abc import Mapping, Sequence

from .models import BackendSelection, ConfigError, SerpApiConfig

_DEFAULT_LOGGER = logging.getLogger(__name__)


def parse_api_keys(value: object) -> tuple[str, ...]:
    """Normalize a key sequence or JSON-encoded array into deduplicated keys."""
    raw_items: object = value
    if isinstance(raw_items, str):
        try:
            raw_items = json.loads(raw_items)
        except json.JSONDecodeError:
            return ()

    if isinstance(raw_items, (str, bytes, bytearray)) or not isinstance(raw_items, Sequence):
        return ()

    keys: list[str] = []
    seen: set[str] = set()
    for item in raw_items:  # pyright: ignore[reportUnknownVariableType]
        if not isinstance(item, str):
            continue
        key = item.strip()
        if key and key not in seen:
            keys.append(key)
            seen.add(key)
    return tuple(keys)


def parse_api_key_value(value: object) -> tuple[str, ...]:
    """Accept a single scalar key or a JSON-encoded key array."""
    if not isinstance(value, str):
        return parse_api_keys(value)

    normalized = value.strip()
    if not normalized:
        return ()
    if normalized.startswith("["):
        return parse_api_keys(normalized)
    return (normalized,)


def parse_config(
    settings_block: Mapping[str, object],
    environ: Mapping[str, str] | None = None,
) -> SerpApiConfig:
    """Validate and construct a ``SerpApiConfig`` from SearXNG settings and env."""
    env = os.environ if environ is None else environ

    api_keys = parse_api_keys(settings_block.get("api_keys"))
    if not api_keys:
        api_keys = parse_api_key_value(settings_block.get("api_key"))
    if not api_keys:
        api_keys = parse_api_key_value(env.get("SERPAPI_API_KEY", ""))
    if not api_keys:
        raise ConfigError(
            "missing SerpAPI API key; set serpapi.api_keys, serpapi.api_key, or SERPAPI_API_KEY"
        )

    backend = _parse_backend(settings_block.get("backend"))
    results_per_page = _parse_results_per_page(settings_block.get("results_per_page"))
    timeout_s = _parse_positive_float(settings_block.get("timeout", 10.0), "timeout")
    key_cooldown_s = _parse_non_negative_float(
        settings_block.get("key_cooldown", 60.0), "key_cooldown"
    )
    language = _parse_language(settings_block.get("language"))
    country = _parse_country(settings_block.get("country"))
    safe_search = _parse_bool(settings_block.get("safe_search", True), "safe_search")

    return SerpApiConfig(
        api_keys=api_keys,
        backend=backend,
        results_per_page=results_per_page,
        timeout_s=timeout_s,
        key_cooldown_s=key_cooldown_s,
        language=language,
        country=country,
        safe_search=safe_search,
    )


def load_config(
    settings_block: Mapping[str, object],
    environ: Mapping[str, str] | None = None,
    *,
    logger: logging.Logger | None = None,
) -> SerpApiConfig | None:
    """Return a validated ``SerpApiConfig`` or log a warning and return ``None``."""
    log = _DEFAULT_LOGGER if logger is None else logger
    try:
        return parse_config(settings_block, environ=environ)
    except ConfigError as exc:
        log.warning("SerpAPI plugin disabled: %s", exc)
        return None


def _parse_backend(raw: object) -> BackendSelection:
    if raw is None or raw == "":
        return BackendSelection.AUTO
    if not isinstance(raw, str):
        raise ConfigError(f"unsupported SerpAPI backend: {raw!r}")
    normalized = raw.strip()
    if not normalized:
        return BackendSelection.AUTO
    try:
        return BackendSelection(normalized)
    except ValueError as exc:
        raise ConfigError(f"unsupported SerpAPI backend: {raw!r}") from exc


def _parse_results_per_page(raw: object) -> int | None:
    if raw is None or raw == 0 or raw == "0":
        return None
    if isinstance(raw, (bool, float)):
        raise ConfigError("results_per_page must be a positive integer")
    if isinstance(raw, int):
        number = raw
    elif isinstance(raw, str):
        try:
            number = int(raw.strip())
        except ValueError as exc:
            raise ConfigError("results_per_page must be a positive integer") from exc
    else:
        raise ConfigError("results_per_page must be a positive integer")

    if number < 1:
        raise ConfigError("results_per_page must be a positive integer")
    return number


def _parse_positive_float(raw: object, name: str) -> float:
    value = _parse_float(raw, name)
    if value <= 0:
        raise ConfigError(f"{name} must be > 0")
    return value


def _parse_non_negative_float(raw: object, name: str) -> float:
    value = _parse_float(raw, name)
    if value < 0:
        raise ConfigError(f"{name} must be >= 0")
    return value


def _parse_float(raw: object, name: str) -> float:
    if isinstance(raw, bool) or not isinstance(raw, (int, float, str)):
        raise ConfigError(f"{name} must be a finite number")
    try:
        value = float(raw)
    except ValueError as exc:
        raise ConfigError(f"{name} must be a finite number") from exc
    if not math.isfinite(value):
        raise ConfigError(f"{name} must be a finite number")
    return value


def _parse_language(raw: object) -> str:
    if raw is None:
        return ""
    if not isinstance(raw, str):
        raise ConfigError("language must be a string")
    return raw.strip().lower().replace("_", "-")


def _parse_country(raw: object) -> str:
    if raw is None:
        return ""
    if not isinstance(raw, str):
        raise ConfigError("country must be a two-letter ISO country code")
    country = raw.strip().lower()
    if country and (len(country) != 2 or not country.isascii() or not country.isalpha()):
        raise ConfigError("country must be a two-letter ISO country code")
    return country


def _parse_bool(raw: object, name: str) -> bool:
    if not isinstance(raw, bool):
        raise ConfigError(f"{name} must be a boolean")
    return raw
