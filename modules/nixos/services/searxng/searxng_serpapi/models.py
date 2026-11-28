"""Domain types and validated invariants for the SearXNG SerpAPI plugin."""

from __future__ import annotations

import math
from dataclasses import dataclass, field
from enum import Enum, IntEnum


class ConfigError(ValueError):
    """Raised when SerpAPI plugin configuration violates an invariant."""


class Backend(str, Enum):
    """Supported SerpAPI search backends."""

    GOOGLE = "google"
    GOOGLE_IMAGES = "google_images"


class BackendSelection(str, Enum):
    """Configured backend routing policy for SearXNG queries."""

    AUTO = "auto"
    GOOGLE = "google"
    GOOGLE_IMAGES = "google_images"

    def resolve(self, categories: tuple[str, ...] | list[str]) -> Backend:
        """Resolve the SerpAPI backend for a query's SearXNG categories."""
        if self is BackendSelection.AUTO:
            if "images" in categories:
                return Backend.GOOGLE_IMAGES
            return Backend.GOOGLE
        return Backend(self.value)


class TimeRange(str, Enum):
    """SearXNG time-range filters supported by SerpAPI Google backends."""

    DAY = "day"
    WEEK = "week"
    MONTH = "month"
    YEAR = "year"

    def to_tbs(self) -> str:
        """Map a SearXNG time range to Google's ``tbs`` parameter."""
        return _TBS_BY_TIME_RANGE[self]


_TBS_BY_TIME_RANGE: dict[TimeRange, str] = {
    TimeRange.DAY: "qdr:d",
    TimeRange.WEEK: "qdr:w",
    TimeRange.MONTH: "qdr:m",
    TimeRange.YEAR: "qdr:y",
}


class SafeSearch(IntEnum):
    """SearXNG safe-search levels (0 = off, 1 = moderate, 2 = strict)."""

    OFF = 0
    MODERATE = 1
    STRICT = 2

    def to_serpapi(self) -> str:
        """Map a SearXNG safe-search level to SerpAPI's ``safe`` parameter."""
        return "off" if self is SafeSearch.OFF else "active"


@dataclass(frozen=True, slots=True)
class SerpApiConfig:
    """Validated immutable configuration for ``SXNGPlugin``."""

    api_keys: tuple[str, ...] = field(repr=False)
    backend: BackendSelection = BackendSelection.AUTO
    results_per_page: int | None = None
    timeout_s: float = 10.0
    key_cooldown_s: float = 60.0
    language: str = ""
    country: str = ""
    safe_search: bool = True

    def __post_init__(self) -> None:
        if not self.api_keys or any(not key.strip() for key in self.api_keys):
            raise ConfigError("at least one non-empty SerpAPI key is required")
        if self.results_per_page is not None and (
            isinstance(self.results_per_page, bool) or self.results_per_page < 1
        ):
            raise ConfigError("results_per_page must be a positive integer")
        if (
            isinstance(self.timeout_s, bool)
            or not math.isfinite(self.timeout_s)
            or self.timeout_s <= 0
        ):
            raise ConfigError("timeout must be a positive finite number")
        if (
            isinstance(self.key_cooldown_s, bool)
            or not math.isfinite(self.key_cooldown_s)
            or self.key_cooldown_s < 0
        ):
            raise ConfigError("key_cooldown must be a non-negative finite number")


@dataclass(frozen=True, slots=True)
class SearchRequest:
    """Normalized query intent sent to SerpAPI."""

    query: str
    backend: Backend = Backend.GOOGLE
    pageno: int = 1
    results_per_page: int | None = None
    safesearch: SafeSearch | None = None
    time_range: TimeRange | None = None
    hl: str = ""
    gl: str = ""

    def __post_init__(self) -> None:
        if not self.query.strip():
            raise ValueError("query must not be empty")
        if isinstance(self.pageno, bool) or self.pageno < 1:
            raise ValueError("pageno must be a positive integer")
        if self.results_per_page is not None and (
            isinstance(self.results_per_page, bool) or self.results_per_page < 1
        ):
            raise ValueError("results_per_page must be a positive integer")


@dataclass(frozen=True, slots=True)
class WebResult:
    """Normalized web result parsed from SerpAPI ``organic_results``."""

    url: str
    title: str
    content: str = ""


@dataclass(frozen=True, slots=True)
class ImageResult:
    """Normalized image result parsed from SerpAPI ``images_results``."""

    url: str
    img_src: str
    title: str = ""
    thumbnail_src: str = ""
    source: str = ""
    resolution: str = ""


SearchResult = WebResult | ImageResult
