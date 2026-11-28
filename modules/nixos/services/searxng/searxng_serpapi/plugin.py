"""SearXNG external plugin adapter for SerpAPI."""

from __future__ import annotations

import importlib
import logging
import threading
from collections.abc import Callable, Iterable, Mapping
from dataclasses import dataclass
from typing import TYPE_CHECKING, Protocol, cast

from .client import HttpGet, HttpResponse, SerpApiClient
from .config import load_config
from .keys import KeyRing
from .models import (
    ImageResult,
    SafeSearch,
    SearchRequest,
    SearchResult,
    SerpApiConfig,
    TimeRange,
    WebResult,
)


class _PluginInfoProto:
    def __init__(
        self,
        *,
        id: str,
        name: str,
        description: str,
        preference_section: str | None = "general",
    ) -> None: ...


class _PluginBase:
    id: str = ""
    active: bool = False
    log: logging.Logger
    info: object

    def __init__(self, plg_cfg: object) -> None:
        for name, value in getattr(plg_cfg, "__dict__", {}).items():
            setattr(self, name, value)

    def init(self, app: object) -> bool:
        return True


if TYPE_CHECKING:
    Plugin = _PluginBase
    PluginInfo = _PluginInfoProto
else:
    try:  # pragma: no cover - exercised when SearXNG is installed.
        from searx.plugins import Plugin, PluginInfo
    except ImportError:  # pragma: no cover - keeps package importable outside SearXNG.

        @dataclass
        class PluginInfo:
            """Minimal compatibility stand-in for tests outside SearXNG."""

            id: str
            name: str
            description: str
            preference_section: str | None = "general"

        Plugin = _PluginBase


class _CounterStorage(Protocol):
    def configure(self, *args: str) -> None: ...


class _MetricsModule(Protocol):
    counter_storage: _CounterStorage | None

    def counter(self, *args: str) -> int: ...


class _SettingsModule(Protocol):
    def get(self, key: str, default: object = ...) -> object: ...


_METRICS_LOCK = threading.Lock()
_REGIONAL_HL = frozenset({"zh-tw", "zh-cn", "zh-hk", "pt-br", "pt-pt"})


@dataclass(frozen=True, slots=True)
class _PluginRuntime:
    config: SerpApiConfig
    key_ring: KeyRing
    client: SerpApiClient


class SXNGPlugin(Plugin):
    """SearXNG plugin that appends SerpAPI Google or Google Images results."""

    id = "serpapi"

    def __init__(self, plg_cfg: object) -> None:
        super().__init__(plg_cfg)
        self.info = PluginInfo(
            id=self.id,
            name="SerpAPI Google results",
            description=(
                "Fetches Google web or image results from SerpAPI and adds them to SearXNG results."
            ),
            preference_section="general",
        )
        if not hasattr(self, "log"):
            pkg_name = __package__ or "searxng_serpapi"
            self.log = logging.getLogger(f"{pkg_name}.{self.id}")
        self._runtime: _PluginRuntime | None = None

    @property
    def config(self) -> SerpApiConfig | None:
        """Return the active validated configuration, or ``None`` if unconfigured."""
        return None if self._runtime is None else self._runtime.config

    @property
    def configured(self) -> bool:
        """Whether the plugin holds a valid SerpAPI configuration."""
        return self._runtime is not None

    def init(self, app: object) -> bool:
        """Load top-level ``serpapi:`` settings and activate only when valid."""
        try:
            searx_mod = importlib.import_module("searx")
        except ImportError:
            self._runtime = None
            return False

        searx_settings = cast(_SettingsModule | None, getattr(searx_mod, "settings", None))
        raw_config: object = searx_settings.get("serpapi", {}) if searx_settings is not None else {}

        if not isinstance(raw_config, Mapping):
            self.log.warning("SerpAPI plugin disabled: settings['serpapi'] must be a mapping")
            self._runtime = None
            return False

        raw_map = cast(Mapping[object, object], raw_config)
        typed_config: dict[str, object] = {str(k): v for k, v in raw_map.items()}
        return self.configure(typed_config)

    def configure(
        self,
        config: Mapping[str, object],
        environ: Mapping[str, str] | None = None,
        *,
        http_get: HttpGet | None = None,
    ) -> bool:
        """Validate ``config`` and atomically activate or disable the plugin runtime."""
        parsed = load_config(config, environ=environ, logger=self.log)
        if parsed is None:
            self._runtime = None
            return False

        key_ring = KeyRing(parsed.api_keys, cooldown_s=parsed.key_cooldown_s)
        transport = _searx_http_get if http_get is None else http_get
        client = SerpApiClient(parsed, key_ring, transport, logger=self.log)
        self._runtime = _PluginRuntime(config=parsed, key_ring=key_ring, client=client)
        return True

    def post_search(self, request: object, search: object) -> list[object]:
        """Fetch SerpAPI results for the current SearXNG search query."""
        runtime = self._runtime
        if runtime is None:
            return []

        result_container = getattr(search, "result_container", None)
        if getattr(result_container, "redirect_url", None):
            return []

        search_request = _build_search_request(search, runtime.config)
        if search_request is None:
            return []

        results = runtime.client.search(search_request)
        if result_container is not None:
            result_container.paging = True

        if results:
            _ensure_plugin_score_metric(self.id)

        return _to_searx_results(results)


def _searx_http_get(
    url: str,
    *,
    params: Mapping[str, str | int],
    timeout: float,
) -> HttpResponse:
    network_mod = importlib.import_module("searx.network")
    network_get = cast(Callable[..., HttpResponse], network_mod.get)

    try:
        return network_get(
            url,
            params=dict(params),
            timeout=timeout,
            raise_for_httperror=False,
        )
    except TypeError:
        return network_get(
            url,
            params=dict(params),
            timeout=timeout,
        )


def _ensure_plugin_score_metric(plugin_id: str) -> None:
    """Register the score counter SearXNG expects for ``plugin: <id>`` results."""
    try:
        searx_mod = importlib.import_module("searx")
    except ImportError:
        return

    metrics = cast(_MetricsModule | None, getattr(searx_mod, "metrics", None))
    if metrics is None or metrics.counter_storage is None:
        return

    labels = ("engine", f"plugin: {plugin_id}", "score")
    with _METRICS_LOCK:
        try:
            metrics.counter(*labels)
        except KeyError:
            metrics.counter_storage.configure(*labels)


def _build_search_request(search: object, config: SerpApiConfig) -> SearchRequest | None:
    search_query = getattr(search, "search_query", None)
    if search_query is None:
        return None

    raw_query = getattr(search_query, "query", None)
    if not isinstance(raw_query, str) or not raw_query.strip():
        return None

    categories = _extract_categories(search_query)
    backend = config.backend.resolve(categories)
    pageno = _extract_pageno(search_query)
    safesearch = _extract_safesearch(search_query) if config.safe_search else None
    time_range = _extract_time_range(search_query)
    hl, gl = _extract_locale(search_query, config)

    return SearchRequest(
        query=raw_query.strip(),
        backend=backend,
        pageno=pageno,
        results_per_page=config.results_per_page,
        safesearch=safesearch,
        time_range=time_range,
        hl=hl,
        gl=gl,
    )


def _extract_categories(search_query: object) -> tuple[str, ...]:
    categories = getattr(search_query, "categories", ())
    if isinstance(categories, str):
        return (categories,)
    if isinstance(categories, Iterable):
        items = cast(Iterable[object], categories)
        return tuple(str(cat) for cat in items)
    return ()


def _extract_pageno(search_query: object) -> int:
    raw = getattr(search_query, "pageno", 1)
    if isinstance(raw, bool) or not isinstance(raw, (int, str)):
        return 1
    try:
        page = int(raw)
    except ValueError:
        return 1
    return max(page, 1)


def _extract_safesearch(search_query: object) -> SafeSearch | None:
    raw = getattr(search_query, "safesearch", None)
    if raw is None or isinstance(raw, bool) or not isinstance(raw, (int, str)):
        return None
    try:
        return SafeSearch(int(raw))
    except ValueError:
        return None


def _extract_time_range(search_query: object) -> TimeRange | None:
    raw = getattr(search_query, "time_range", None)
    if not isinstance(raw, str) or not raw:
        return None
    try:
        return TimeRange(raw)
    except ValueError:
        return None


def _extract_locale(search_query: object, config: SerpApiConfig) -> tuple[str, str]:
    raw_lang = getattr(search_query, "lang", "")
    lang = raw_lang.strip().lower().replace("_", "-") if isinstance(raw_lang, str) else ""

    if not lang or lang in {"all", "auto"}:
        return config.language, config.country

    parts = lang.split("-")
    hl = lang if lang in _REGIONAL_HL else parts[0]
    gl = config.country
    if len(parts) > 1 and len(parts[1]) == 2 and parts[1].isascii() and parts[1].isalpha():
        gl = parts[1]
    return hl, gl


def _to_searx_results(results: list[SearchResult]) -> list[object]:
    if not results:
        return []

    try:
        result_types = importlib.import_module("searx.result_types")
    except ImportError:
        return [_result_to_dict(item) for item in results]

    image_cls = cast(Callable[..., object], result_types.Image)
    main_cls = cast(Callable[..., object], result_types.MainResult)

    converted: list[object] = []
    for item in results:
        if isinstance(item, ImageResult):
            converted.append(
                image_cls(
                    url=item.url,
                    title=item.title,
                    img_src=item.img_src,
                    thumbnail_src=item.thumbnail_src,
                    source=item.source,
                    resolution=item.resolution,
                )
            )
        else:
            converted.append(
                main_cls(
                    url=item.url,
                    title=item.title,
                    content=item.content,
                )
            )
    return converted


def _result_to_dict(item: SearchResult) -> dict[str, str]:
    if isinstance(item, WebResult):
        return {
            "url": item.url,
            "title": item.title,
            "content": item.content,
        }
    result: dict[str, str] = {
        "template": "images.html",
        "url": item.url,
        "title": item.title,
        "img_src": item.img_src,
        "thumbnail_src": item.thumbnail_src,
        "source": item.source,
    }
    if item.resolution:
        result["resolution"] = item.resolution
    return result
