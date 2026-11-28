"""SerpAPI HTTP query parameter encoding and response parsing."""

from __future__ import annotations

import re
from collections.abc import Mapping, Sequence
from dataclasses import dataclass
from urllib.parse import urlsplit

from .models import (
    Backend,
    ImageResult,
    SearchRequest,
    SearchResult,
    WebResult,
)

BASE_URL = "https://serpapi.com/search.json"
DEFAULT_WEB_RESULTS_PER_PAGE = 10
DEFAULT_IMAGE_RESULTS_PER_PAGE = 50

_API_KEY_PARAM_RE = re.compile(r"(api_key=)[^&\s\"']+", re.IGNORECASE)

_KEY_ERROR_MARKERS = (
    "api key",
    "api_key",
    "invalid key",
    "unauthorized",
    "authentication",
    "quota",
    "rate limit",
    "too many requests",
    "run out of searches",
    "searches limit",
    "search limit",
    "monthly limit",
)

_INVALID_KEY_MARKERS = (
    "invalid api key",
    "invalid key",
    "api key",
    "api_key",
    "unauthorized",
    "authentication",
)

_EMPTY_RESULTS_MARKERS = (
    "hasn't returned any results",
    "has not returned any results",
)


@dataclass(frozen=True, slots=True)
class Success:
    """Successful SerpAPI response containing parsed results."""

    results: list[SearchResult]


@dataclass(frozen=True, slots=True)
class EmptyResults:
    """Valid SerpAPI response indicating zero matching results."""


@dataclass(frozen=True, slots=True)
class RetryNextKey:
    """Credential or quota failure where another API key may succeed."""

    reason: str
    permanent: bool = False
    retry_after_s: float | None = None


@dataclass(frozen=True, slots=True)
class UpstreamError:
    """Non-retryable upstream HTTP or payload error."""

    status_code: int
    message: str


ResponseOutcome = Success | EmptyResults | RetryNextKey | UpstreamError


def default_results_per_page(backend: Backend, results_per_page: int | None = None) -> int:
    """Return an explicit positive page size or the backend default."""
    if results_per_page is not None:
        if isinstance(results_per_page, bool) or results_per_page < 1:
            raise ValueError("results_per_page must be a positive integer")
        return results_per_page
    if backend is Backend.GOOGLE_IMAGES:
        return DEFAULT_IMAGE_RESULTS_PER_PAGE
    return DEFAULT_WEB_RESULTS_PER_PAGE


def build_query_params(request: SearchRequest, api_key: str) -> dict[str, str | int]:
    """Encode a ``SearchRequest`` into SerpAPI query parameters."""
    page_size = default_results_per_page(request.backend, request.results_per_page)
    params: dict[str, str | int] = {
        "engine": request.backend.value,
        "q": request.query,
        "api_key": api_key,
    }

    if request.backend is Backend.GOOGLE_IMAGES:
        params["ijn"] = request.pageno - 1
    else:
        params["start"] = (request.pageno - 1) * page_size
        # SerpAPI's Google web backend defaults to 10; send num only when overridden.
        if page_size != DEFAULT_WEB_RESULTS_PER_PAGE:
            params["num"] = page_size

    if request.safesearch is not None:
        params["safe"] = request.safesearch.to_serpapi()
    if request.time_range is not None:
        params["tbs"] = request.time_range.to_tbs()
    if request.hl:
        params["hl"] = request.hl
    if request.gl:
        params["gl"] = request.gl

    return params


def parse_results(payload: Mapping[str, object], backend: Backend) -> list[SearchResult]:
    """Parse a SerpAPI JSON payload into normalized domain results."""
    if backend is Backend.GOOGLE_IMAGES:
        return parse_image_results(payload)
    return parse_web_results(payload)


def parse_web_results(payload: Mapping[str, object]) -> list[SearchResult]:
    """Parse ``organic_results`` from SerpAPI's ``google`` backend."""
    raw_items = payload.get("organic_results")
    if not isinstance(raw_items, list):
        return []

    results: list[SearchResult] = []
    for item in raw_items:  # pyright: ignore[reportUnknownVariableType]
        if not isinstance(item, Mapping):
            continue
        item_map: Mapping[object, object] = item  # pyright: ignore[reportUnknownVariableType]
        url = _http_url(item_map.get("link"))
        title = _clean_str(item_map.get("title"))
        if not url or not title:
            continue
        content = _clean_str(item_map.get("snippet"))
        results.append(WebResult(url=url, title=title, content=content))
    return results


def parse_image_results(payload: Mapping[str, object]) -> list[SearchResult]:
    """Parse ``images_results`` from SerpAPI's ``google_images`` backend."""
    raw_items = payload.get("images_results")
    if not isinstance(raw_items, list):
        return []

    results: list[SearchResult] = []
    for item in raw_items:  # pyright: ignore[reportUnknownVariableType]
        if not isinstance(item, Mapping):
            continue
        item_map: Mapping[object, object] = item  # pyright: ignore[reportUnknownVariableType]
        url = _http_url(item_map.get("link"))
        img_src = _http_url(item_map.get("original"))
        if not url or not img_src:
            continue

        title = _clean_str(item_map.get("title"))
        thumbnail_src = _http_url(item_map.get("thumbnail"))
        source = _clean_str(item_map.get("source"))
        resolution = _format_resolution(
            item_map.get("original_width"),
            item_map.get("original_height"),
        )
        results.append(
            ImageResult(
                url=url,
                img_src=img_src,
                title=title,
                thumbnail_src=thumbnail_src,
                source=source,
                resolution=resolution,
            )
        )
    return results


def classify_response(
    status_code: int,
    payload: object,
    headers: Mapping[str, str] | None = None,
    *,
    backend: Backend,
) -> ResponseOutcome:
    """Classify an HTTP status + decoded JSON payload into an explicit outcome."""
    retry_after = _parse_retry_after(headers)

    if status_code in {401, 403}:
        message = _extract_error(payload) or f"HTTP {status_code}"
        return RetryNextKey(reason=redact_secrets(message), permanent=status_code == 401)

    if status_code == 429:
        message = _extract_error(payload) or "HTTP 429 rate/quota limit"
        return RetryNextKey(
            reason=redact_secrets(message),
            permanent=False,
            retry_after_s=retry_after,
        )

    if not isinstance(payload, Mapping):
        return UpstreamError(status_code=status_code, message="expected JSON object from SerpAPI")

    payload_map: Mapping[object, object] = payload  # pyright: ignore[reportUnknownVariableType]
    error_text = _extract_error(payload_map)
    if error_text:
        folded = error_text.casefold()
        if status_code == 200 and any(marker in folded for marker in _EMPTY_RESULTS_MARKERS):
            return EmptyResults()
        if any(marker in folded for marker in _KEY_ERROR_MARKERS):
            return RetryNextKey(
                reason=redact_secrets(error_text),
                permanent=any(marker in folded for marker in _INVALID_KEY_MARKERS),
                retry_after_s=retry_after,
            )
        return UpstreamError(status_code=status_code, message=redact_secrets(error_text))

    if status_code >= 400:
        return UpstreamError(status_code=status_code, message=f"HTTP {status_code}")

    return Success(results=parse_results(payload_map, backend))  # pyright: ignore[reportArgumentType]


def redact_secrets(text: str, secrets: Sequence[str] = ()) -> str:
    """Scrub SerpAPI credentials from URLs, error strings, and log messages."""
    scrubbed = _API_KEY_PARAM_RE.sub(r"\1[REDACTED]", text)
    for secret in secrets:
        if secret:
            scrubbed = scrubbed.replace(secret, "[REDACTED]")
    return scrubbed


def _clean_str(value: object) -> str:
    if isinstance(value, str):
        return value.strip()
    return ""


def _http_url(value: object) -> str:
    if not isinstance(value, str):
        return ""
    candidate = value.strip()
    if not candidate:
        return ""
    try:
        parsed = urlsplit(candidate)
    except ValueError:
        return ""
    if parsed.scheme.lower() in {"http", "https"} and parsed.netloc:
        return candidate
    return ""


def _format_resolution(width: object, height: object) -> str:
    if (
        isinstance(width, int)
        and not isinstance(width, bool)
        and isinstance(height, int)
        and not isinstance(height, bool)
        and width > 0
        and height > 0
    ):
        return f"{width} x {height}"
    return ""


def _extract_error(payload: object) -> str:
    if not isinstance(payload, Mapping):
        return ""
    payload_map: Mapping[object, object] = payload  # pyright: ignore[reportUnknownVariableType]
    error = payload_map.get("error")
    if isinstance(error, str):
        return error.strip()
    return ""


def _parse_retry_after(headers: Mapping[str, str] | None) -> float | None:
    if not headers:
        return None
    for key, value in headers.items():
        if key.casefold() == "retry-after":
            try:
                seconds = float(value.strip())
            except ValueError:
                return None
            if seconds >= 0:
                return min(seconds, 3600.0)
            return None
    return None
