"""SerpAPI client orchestrating key rotation, fallback, and safe logging."""

from __future__ import annotations

import logging
from collections.abc import Mapping
from typing import Protocol

from .keys import KeyRing
from .models import SearchRequest, SearchResult, SerpApiConfig
from .serpapi import (
    BASE_URL,
    EmptyResults,
    RetryNextKey,
    Success,
    UpstreamError,
    build_query_params,
    classify_response,
    redact_secrets,
)

_DEFAULT_LOGGER = logging.getLogger(__name__)
_PERMANENT_KEY_COOLDOWN_S = 3600.0


class HttpResponse(Protocol):
    """Minimal HTTP response surface consumed by ``SerpApiClient``."""

    status_code: int

    def json(self) -> object: ...


class HttpGet(Protocol):
    """Callable transport seam for executing SerpAPI HTTP GET requests."""

    def __call__(
        self,
        url: str,
        *,
        params: Mapping[str, str | int],
        timeout: float,
    ) -> HttpResponse: ...


class SerpApiClient:
    """Executes SerpAPI searches across a ``KeyRing`` with structured fallback."""

    def __init__(
        self,
        config: SerpApiConfig,
        key_ring: KeyRing,
        http_get: HttpGet,
        *,
        logger: logging.Logger | None = None,
    ) -> None:
        self._config = config
        self._key_ring = key_ring
        self._http_get = http_get
        self._logger = _DEFAULT_LOGGER if logger is None else logger

    def search(self, request: SearchRequest) -> list[SearchResult]:
        """Query SerpAPI using round-robin keys and fallback on key/quota errors."""
        for api_key in self._key_ring.order():
            params = build_query_params(request, api_key)
            try:
                response = self._http_get(
                    BASE_URL,
                    params=params,
                    timeout=self._config.timeout_s,
                )
            except Exception as exc:
                self._logger.warning(
                    "SerpAPI request failed for backend=%s: %s",
                    request.backend.value,
                    redact_secrets(str(exc) or exc.__class__.__name__, (api_key,)),
                )
                return []

            status_code = int(getattr(response, "status_code", 200))
            try:
                payload = response.json()
            except (ValueError, TypeError) as exc:
                self._logger.warning(
                    "SerpAPI returned invalid JSON (status=%d, backend=%s): %s",
                    status_code,
                    request.backend.value,
                    redact_secrets(str(exc), (api_key,)),
                )
                return []

            headers = _extract_headers(response)
            outcome = classify_response(
                status_code,
                payload,
                headers,
                backend=request.backend,
            )

            match outcome:
                case Success(results=results):
                    self._key_ring.mark_succeeded(api_key)
                    return results
                case EmptyResults():
                    self._key_ring.mark_succeeded(api_key)
                    return []
                case RetryNextKey(reason=reason, permanent=permanent, retry_after_s=retry_after_s):
                    cooldown = self._cooldown_for(permanent=permanent, retry_after_s=retry_after_s)
                    self._key_ring.mark_failed(api_key, cooldown_s=cooldown)
                    self._logger.warning(
                        "SerpAPI key rejected (%s); trying next key if available",
                        redact_secrets(reason, (api_key,)),
                    )
                    continue
                case UpstreamError(status_code=err_status, message=message):
                    self._logger.warning(
                        "SerpAPI upstream error (status=%d, backend=%s): %s",
                        err_status,
                        request.backend.value,
                        redact_secrets(message, (api_key,)),
                    )
                    return []

        self._logger.error(
            "All %d SerpAPI key(s) rejected for backend=%s",
            len(self._key_ring),
            request.backend.value,
        )
        return []

    def _cooldown_for(self, *, permanent: bool, retry_after_s: float | None) -> float:
        if retry_after_s is not None:
            return retry_after_s
        if permanent:
            return max(self._config.key_cooldown_s, _PERMANENT_KEY_COOLDOWN_S)
        return self._config.key_cooldown_s


def _extract_headers(response: HttpResponse) -> Mapping[str, str] | None:
    raw_headers = getattr(response, "headers", None)
    if not isinstance(raw_headers, Mapping):
        return None
    items = raw_headers.items()  # pyright: ignore[reportUnknownMemberType,reportUnknownVariableType]
    return {
        str(k): str(v)  # pyright: ignore[reportUnknownArgumentType]
        for k, v in items  # pyright: ignore[reportUnknownVariableType]
    }
