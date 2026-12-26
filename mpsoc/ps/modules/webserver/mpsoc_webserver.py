#!/usr/bin/env python3
"""Small web server + GUI for MPSOC AXI-Lite register modules."""

from __future__ import annotations

import argparse
import html
import importlib
import importlib.util
import json
import mimetypes
import os
import posixpath
import re
import sys
import threading
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any
from urllib.parse import quote, unquote, urlsplit

from module_registry import discover_descriptors

_COMMON_PYTHON = Path(__file__).resolve().parent.parent / "common" / "python"
if _COMMON_PYTHON.is_dir() and str(_COMMON_PYTHON) not in sys.path:
    sys.path.insert(0, str(_COMMON_PYTHON))
try:
    import mpsoc_module as _common_module
except ImportError:  # installed flat alongside mpsoc_webserver.py
    _common_module = importlib.import_module("mpsoc_module")

STATIC_DIR = Path(__file__).resolve().with_name("static")
MAX_BODY_BYTES = 64 * 1024
DEFAULT_WEB_ROOTS = ("sw/web", "web")


def _resolve_under(root: Path, relative_path: str) -> Path | None:
    relative_path = unquote(relative_path).lstrip("/")
    normalized = posixpath.normpath(relative_path)
    if normalized in (".", "") or normalized.startswith("../") or normalized == "..":
        return None
    target = (root / normalized).resolve()
    try:
        target.relative_to(root.resolve())
    except ValueError:
        return None
    return target


def _string_list(value: object) -> list[str]:
    if not isinstance(value, list):
        return []
    return [item for item in value if isinstance(item, str) and item.strip()]




def _load_module_adapter(descriptor: dict, module_dir: Path, name: str):
    custom_path = module_dir / "sw" / "python" / f"{name}.py"
    if custom_path.is_file():
        spec = importlib.util.spec_from_file_location(f"_mpsoc_adapter_{name}", custom_path)
        if spec is None or spec.loader is None:
            raise ImportError(f"cannot load module adapter: {custom_path}")
        adapter = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(adapter)
        return adapter
    try:
        return importlib.import_module(name)
    except ModuleNotFoundError:
        return _common_module.build_module_adapter(descriptor)


def _resolve_module_source_dir(contract_dir: Path, name: str) -> Path:
    env_ps = os.environ.get("MPSOC_PS_MODULES_DIR")
    candidates: list[Path] = []
    if env_ps:
        candidates.append(Path(env_ps) / name)
    for parent in contract_dir.parents:
        candidates.append(parent / "ps" / "modules" / name)
        candidates.append(parent / "modules" / name)
    for candidate in candidates:
        if candidate.is_dir():
            return candidate
    return contract_dir

def _normalize_module_ui(meta: dict[str, Any], module_dir: Path) -> dict[str, Any]:
    ui = meta.get("ui") if isinstance(meta.get("ui"), dict) else {}
    module_name = str(meta.get("name") or module_dir.name)
    web_root: Path | None = None
    explicit_root = ui.get("web_root")
    candidates: list[Path] = []
    if isinstance(explicit_root, str) and explicit_root.strip():
        explicit = _resolve_under(module_dir, explicit_root)
        if explicit is not None:
            candidates.append(explicit)
    for relative in DEFAULT_WEB_ROOTS:
        candidates.append(module_dir / relative)
    for candidate in candidates:
        if candidate.is_dir():
            web_root = candidate
            break

    pages: list[dict[str, str]] = []
    raw_pages = ui.get("pages")
    if isinstance(raw_pages, list):
        for item in raw_pages:
            if not isinstance(item, dict):
                continue
            page_id = item.get("id")
            if not isinstance(page_id, str) or not re.fullmatch(r"[A-Za-z0-9_-]+", page_id):
                continue
            if page_id in ("registers", "index"):
                continue
            page = {
                "id": page_id,
                "title": str(item.get("title") or page_id),
            }
            fragment = item.get("fragment")
            if isinstance(fragment, str) and fragment.strip():
                page["fragment"] = fragment
            pages.append(page)

    page_ids = {page["id"] for page in pages}
    default_page = ui.get("default_page")
    if default_page not in page_ids and default_page != "registers":
        default_page = "registers"

    return {
        "title": str(ui.get("title") or module_name),
        "styles": _string_list(ui.get("styles")),
        "scripts": _string_list(ui.get("scripts")),
        "pages": pages,
        "default_page": str(default_page),
        "web_root": web_root,
    }


def _ui_json(ui: dict[str, Any], module_name: str) -> dict[str, Any]:
    return {
        "title": ui["title"],
        "default_page": ui["default_page"],
        "pages": ui["pages"],
        "styles": ui["styles"],
        "scripts": ui["scripts"],
        "asset_base": f"/modules/{quote(module_name, safe='')}/ui/",
    }


class ModuleState:
    def __init__(
        self,
        descriptor: dict[str, Any],
        module_dir: Path,
        *,
        adapter: Any = None,
        bank: Any = None,
        base: int = 0,
        source: str = "",
        dt_node: str | None = None,
        error: str | None = None,
    ):
        self.descriptor = descriptor
        self.name = str(descriptor.get("name") or module_dir.name)
        self.module_dir = Path(module_dir)
        self.adapter = adapter
        self.bank = bank
        self.base = base
        self.source = source
        self.dt_node = dt_node
        self.error = error
        self.lock = threading.Lock()
        self.ui = _normalize_module_ui(descriptor, self.module_dir)

    def _require_bank(self) -> Any:
        if self.bank is None:
            raise RegisterError(self.error or f"module {self.name} is not available")
        return self.bank

    def register_json(self, index: int, value: int) -> dict[str, Any]:
        adapter = self.adapter
        fmt = getattr(adapter, "format_hex", lambda v: f"0x{v & 0xFFFFFFFF:08x}")
        register_name = getattr(adapter, "register_name", lambda i: f"REG{i}")
        register_kind = getattr(adapter, "register_kind", lambda _i: "register")
        return {
            "index": index,
            "offset": index * 4,
            "address": self.base + index * 4,
            "address_hex": fmt(self.base + index * 4),
            "name": register_name(index),
            "kind": register_kind(index),
            "writable": index != 0,
            "value": value,
            "value_hex": fmt(value),
        }

    def info_json(self) -> dict[str, Any]:
        bank = self._require_bank()
        adapter = self.adapter
        fmt = getattr(adapter, "format_hex", lambda v: f"0x{v & 0xFFFFFFFF:08x}")
        magic = bank.read(0)
        magic_expected = getattr(adapter, "MAGIC", 0)
        return {
            "module": self.name,
            "title": self.ui["title"],
            "version": self.descriptor.get("version", ""),
            "description": self.descriptor.get("description", ""),
            "base": self.base,
            "base_hex": fmt(self.base),
            "count": bank.count,
            "counter_index": getattr(adapter, "COUNTER_INDEX", None),
            "magic": magic_expected,
            "magic_hex": fmt(magic_expected),
            "magic_read": magic,
            "magic_read_hex": fmt(magic),
            "magic_ok": magic == magic_expected,
            "source": self.source,
            "dt_node": self.dt_node,
            "ui": _ui_json(self.ui, self.name),
        }

    def registers_json(self) -> dict[str, Any]:
        bank = self._require_bank()
        regs = [
            self.register_json(index, value)
            for index, value, _writable in bank.read_all()
        ]
        info = self.info_json()
        info["registers"] = regs
        return info

    def summary_json(self) -> dict[str, Any]:
        return {
            "name": self.name,
            "title": self.ui["title"],
            "version": self.descriptor.get("version", ""),
            "description": self.descriptor.get("description", ""),
            "available": self.bank is not None,
            "error": self.error,
            "url": f"/modules/{quote(self.name, safe='')}/",
            "ui": _ui_json(self.ui, self.name),
        }


class WebServerState:
    def __init__(
        self,
        modules: dict[str, ModuleState],
        default_name: str | None,
    ):
        self.modules = modules
        self.default_name = default_name

    @property
    def default(self) -> ModuleState:
        if self.default_name is None or self.default_name not in self.modules:
            raise RegisterError("no default module is available")
        return self.modules[self.default_name]

    def get(self, name: str) -> ModuleState | None:
        return self.modules.get(name)

    @property
    def bank(self) -> Any:
        return self.default.bank

    @property
    def base(self) -> int:
        return self.default.base

    @property
    def source(self) -> str:
        return self.default.source

    @property
    def dt_node(self) -> str | None:
        return self.default.dt_node

    @property
    def lock(self) -> threading.Lock:
        return self.default.lock

    def info_json(self) -> dict[str, Any]:
        return self.default.info_json()

    def registers_json(self) -> dict[str, Any]:
        return self.default.registers_json()

    def register_json(self, index: int, value: int) -> dict[str, Any]:
        return self.default.register_json(index, value)

    def close(self) -> None:
        for module in self.modules.values():
            if module.bank is not None:
                module.bank.close()

    def summary_json(self) -> dict[str, Any]:
        return {
            "default": self.default_name,
            "modules": [module.summary_json() for module in self.modules.values()],
        }


class RegisterError(RuntimeError):
    """Raised when a module register block cannot be accessed."""


def _render_module_page(module: ModuleState) -> str:
    template = (STATIC_DIR / "index.html").read_text(encoding="utf-8")
    module_name = module.name
    quoted_name = quote(module_name, safe="")
    ui = module.ui
    web_root: Path | None = ui["web_root"]
    default_page = ui["default_page"]

    styles: list[str] = []
    for style in ui["styles"]:
        if web_root is None:
            continue
        target = _resolve_under(web_root, style)
        if target is None or not target.is_file():
            continue
        styles.append(
            f'<link rel="stylesheet" href="/modules/{quoted_name}/ui/'
            f'{quote(style, safe="/")}">'
        )

    nav_buttons = [
        f'<button class="btn secondary" type="button" data-page-target="registers">'
        f"Registers</button>"
    ]
    sections: list[str] = []
    registers_hidden = "" if default_page == "registers" else " hidden"
    sections.append(
        f'<div class="module-page" data-module-page="registers"{registers_hidden}>'
    )
    start_marker = "<!--REGISTERS-PAGE-->"
    end_marker = "<!--/REGISTERS-PAGE-->"
    registers_start = template.index(start_marker) + len(start_marker)
    registers_end = template.index(end_marker)
    sections.append(template[registers_start:registers_end].strip())
    sections.append("</div>")

    page_sections: list[str] = []
    for page in ui["pages"]:
        page_id = page["id"]
        escaped_id = html.escape(page_id, quote=True)
        nav_buttons.append(
            f'<button class="btn secondary" type="button" '
            f'data-page-target="{escaped_id}">'
            f'{html.escape(page["title"])}</button>'
        )
        hidden = "" if default_page == page_id else " hidden"
        fragment_html = ""
        fragment = page.get("fragment")
        if fragment and web_root is not None:
            target = _resolve_under(web_root, fragment)
            if target is not None and target.is_file():
                fragment_html = target.read_text(encoding="utf-8")
        if not fragment_html:
            fragment_html = (
                f'<section class="panel"><p class="hint">'
                f'{html.escape(page["title"])} page</p></section>'
            )
        page_sections.append(
            f'<div class="module-page" data-module-page="{escaped_id}"{hidden}>\n'
            f"{fragment_html}\n</div>"
        )
    sections.extend(page_sections)

    scripts: list[str] = []
    for script in ui["scripts"]:
        if web_root is None:
            continue
        target = _resolve_under(web_root, script)
        if target is None or not target.is_file():
            continue
        scripts.append(
            f'<script src="/modules/{quoted_name}/ui/'
            f'{quote(script, safe="/")}"></script>'
        )

    config = {
        "name": module_name,
        "title": ui["title"],
        "apiBase": f"/api/modules/{quoted_name}",
        "defaultPage": default_page,
    }
    config_json = json.dumps(config, sort_keys=True).replace("</", "<\\/")
    replacements = {
        "{{PAGE_TITLE}}": html.escape(f"{ui['title']} - MPSOC"),
        "{{MODULE_NAME}}": html.escape(module_name, quote=True),
        "{{MODULE_TITLE}}": html.escape(ui["title"]),
        "{{API_BASE}}": html.escape(f"/api/modules/{quoted_name}", quote=True),
        "{{MODULE_STYLES}}": "\n  ".join(styles),
        "{{MODULE_PAGE_NAV}}": "\n        ".join(nav_buttons),
        "{{MODULE_PAGES}}": "\n      ".join(sections),
        "{{MODULE_CONFIG_JSON}}": config_json,
        "{{MODULE_SCRIPTS}}": "\n  ".join(scripts),
    }
    rendered = template
    for marker, value in replacements.items():
        rendered = rendered.replace(marker, value)
    return rendered


class RegisterRequestHandler(BaseHTTPRequestHandler):
    server_version = "mpsoc-webserver/1.0"
    state: WebServerState
    static_dir = STATIC_DIR

    def log_message(self, fmt: str, *args: Any) -> None:
        sys.stderr.write(
            "[%s] %s\n" % (self.log_date_time_string(), fmt % args)
        )

    def _send_bytes(
        self,
        status: int,
        body: bytes,
        content_type: str,
        *,
        cache: str = "no-store",
    ) -> None:
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", cache)
        self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def _send_json(self, status: int, payload: dict[str, Any]) -> None:
        body = (json.dumps(payload, sort_keys=True) + "\n").encode("utf-8")
        self._send_bytes(status, body, "application/json; charset=utf-8")

    def _send_error_json(self, status: int, message: str) -> None:
        self._send_json(status, {"ok": False, "error": message})

    def _serve_static(self, relative_path: str) -> None:
        target = _resolve_under(self.static_dir, relative_path)
        if target is None or not target.is_file():
            self._send_error_json(HTTPStatus.NOT_FOUND, "not found")
            return
        content_type = mimetypes.guess_type(str(target))[0] or "application/octet-stream"
        if content_type.startswith("text/") or content_type in (
            "application/javascript",
            "application/json",
        ):
            content_type += "; charset=utf-8"
        self._send_bytes(HTTPStatus.OK, target.read_bytes(), content_type)

    def _serve_module_asset(self, module: ModuleState, relative_path: str) -> None:
        web_root = module.ui["web_root"]
        if web_root is None:
            self._send_error_json(HTTPStatus.NOT_FOUND, "not found")
            return
        target = _resolve_under(web_root, relative_path)
        if target is None or not target.is_file():
            self._send_error_json(HTTPStatus.NOT_FOUND, "not found")
            return
        content_type = mimetypes.guess_type(str(target))[0] or "application/octet-stream"
        if content_type.startswith("text/") or content_type in (
            "application/javascript",
            "application/json",
        ):
            content_type += "; charset=utf-8"
        self._send_bytes(HTTPStatus.OK, target.read_bytes(), content_type)

    def _serve_module_page(self, module: ModuleState) -> None:
        body = _render_module_page(module).encode("utf-8")
        self._send_bytes(
            HTTPStatus.OK, body, "text/html; charset=utf-8"
        )

    def _handle_api_get(self, path: str) -> bool:
        if path == "/api/modules":
            self._send_json(HTTPStatus.OK, {"ok": True, **self.state.summary_json()})
            return True
        prefix = "/api/modules/"
        if not path.startswith(prefix):
            return False
        rest = path[len(prefix):].strip("/")
        if not rest:
            return False
        parts = rest.split("/")
        name = unquote(parts[0])
        module = self.state.get(name)
        if module is None:
            self._send_error_json(
                HTTPStatus.NOT_FOUND, f"module not found: {name}"
            )
            return True
        if len(parts) == 1:
            self._send_json(HTTPStatus.OK, {"ok": True, **module.summary_json()})
            return True
        if len(parts) == 2 and parts[1] == "info":
            try:
                with module.lock:
                    payload = module.info_json()
            except (RegisterError, OSError) as exc:
                self._send_error_json(HTTPStatus.INTERNAL_SERVER_ERROR, str(exc))
                return True
            self._send_json(HTTPStatus.OK, {"ok": True, **payload})
            return True
        if len(parts) == 2 and parts[1] == "registers":
            try:
                with module.lock:
                    payload = module.registers_json()
            except (RegisterError, OSError) as exc:
                self._send_error_json(HTTPStatus.INTERNAL_SERVER_ERROR, str(exc))
                return True
            self._send_json(HTTPStatus.OK, {"ok": True, **payload})
            return True
        self._send_error_json(HTTPStatus.NOT_FOUND, "not found")
        return True

    def _handle_get(self) -> None:
        path = urlsplit(self.path).path
        if path in ("/", "/index.html"):
            try:
                module = self.state.default
            except RegisterError as exc:
                self._send_error_json(HTTPStatus.INTERNAL_SERVER_ERROR, str(exc))
                return
            self._serve_module_page(module)
            return
        if path in ("/modules", "/modules/"):
            self._serve_static("modules.html")
            return
        if path.startswith("/modules/"):
            match = re.fullmatch(r"/modules/([^/]+)/?", path)
            if match:
                name = unquote(match.group(1))
                module = self.state.get(name)
                if module is None:
                    self._send_error_json(HTTPStatus.NOT_FOUND, "not found")
                    return
                self._serve_module_page(module)
                return
            asset_match = re.fullmatch(r"/modules/([^/]+)/ui/(.*)", path)
            if asset_match:
                name = unquote(asset_match.group(1))
                module = self.state.get(name)
                if module is None:
                    self._send_error_json(HTTPStatus.NOT_FOUND, "not found")
                    return
                self._serve_module_asset(module, asset_match.group(2))
                return
            self._send_error_json(HTTPStatus.NOT_FOUND, "not found")
            return
        if path.startswith("/static/"):
            self._serve_static(path[len("/static/"):])
            return
        if self._handle_api_get(path):
            return
        if path == "/api/info":
            try:
                with self.state.lock:
                    payload = self.state.info_json()
            except (RegisterError, OSError) as exc:
                self._send_error_json(HTTPStatus.INTERNAL_SERVER_ERROR, str(exc))
                return
            self._send_json(HTTPStatus.OK, {"ok": True, **payload})
            return
        if path == "/api/registers":
            try:
                with self.state.lock:
                    payload = self.state.registers_json()
            except (RegisterError, OSError) as exc:
                self._send_error_json(HTTPStatus.INTERNAL_SERVER_ERROR, str(exc))
                return
            self._send_json(HTTPStatus.OK, {"ok": True, **payload})
            return
        if path == "/favicon.ico":
            self._send_bytes(HTTPStatus.NO_CONTENT, b"", "image/x-icon")
            return
        self._send_error_json(HTTPStatus.NOT_FOUND, "not found")

    def _read_json_body(self) -> dict[str, Any]:
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError as exc:
            raise ValueError("invalid Content-Length") from exc
        if length <= 0 or length > MAX_BODY_BYTES:
            raise ValueError("invalid request body size")
        raw = self.rfile.read(length)
        try:
            data = json.loads(raw.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError) as exc:
            raise ValueError("request body must be valid JSON") from exc
        if not isinstance(data, dict):
            raise ValueError("request body must be a JSON object")
        return data

    def _handle_write(self, module: ModuleState, index: int) -> None:
        try:
            body = self._read_json_body()
            if "value" not in body:
                raise ValueError("missing 'value' field")
            if module.adapter is None:
                raise RegisterError(module.error or f"module {module.name} is not available")
            value = module.adapter.parse_register_value(body["value"])
        except (ValueError, RegisterError) as exc:
            self._send_error_json(HTTPStatus.BAD_REQUEST, str(exc))
            return

        if module.bank is None:
            self._send_error_json(
                HTTPStatus.INTERNAL_SERVER_ERROR,
                module.error or f"module {module.name} is not available",
            )
            return
        if index == 0:
            self._send_error_json(HTTPStatus.BAD_REQUEST, "register 0 is read-only")
            return
        if not 0 <= index < module.bank.count:
            self._send_error_json(
                HTTPStatus.BAD_REQUEST,
                f"register index {index} out of range (0..{module.bank.count - 1})",
            )
            return

        try:
            with module.lock:
                readback = module.bank.write(index, value)
        except (RegisterError, OSError) as exc:
            self._send_error_json(HTTPStatus.INTERNAL_SERVER_ERROR, str(exc))
            return

        payload = module.register_json(index, readback)
        fmt = getattr(
            module.adapter, "format_hex", lambda v: f"0x{v & 0xFFFFFFFF:08x}"
        )
        if index == getattr(module.adapter, "COUNTER_INDEX", None):
            self._send_json(
                HTTPStatus.OK,
                {
                    "ok": True,
                    "loaded": value,
                    "loaded_hex": fmt(value),
                    "register": payload,
                },
            )
            return
        if readback != value:
            self._send_json(
                HTTPStatus.INTERNAL_SERVER_ERROR,
                {
                    "ok": False,
                    "error": (
                        f"readback mismatch: wrote {fmt(value)}, "
                        f"read {fmt(readback)}"
                    ),
                    "requested": value,
                    "requested_hex": fmt(value),
                    "register": payload,
                },
            )
            return
        self._send_json(
            HTTPStatus.OK,
            {"ok": True, "register": payload},
        )

    def _handle_post(self) -> None:
        path = urlsplit(self.path).path
        prefix = "/api/registers/"
        if path.startswith(prefix):
            index_text = path[len(prefix):].rstrip("/")
            if not index_text.isdigit():
                self._send_error_json(HTTPStatus.BAD_REQUEST, "invalid register index")
                return
            try:
                module = self.state.default
            except RegisterError as exc:
                self._send_error_json(HTTPStatus.INTERNAL_SERVER_ERROR, str(exc))
                return
            self._handle_write(module, int(index_text))
            return

        module_match = re.fullmatch(r"/api/modules/([^/]+)/registers/([^/]+)/?", path)
        if module_match:
            name = unquote(module_match.group(1))
            module = self.state.get(name)
            if module is None:
                self._send_error_json(
                    HTTPStatus.NOT_FOUND, f"module not found: {name}"
                )
                return
            index_text = module_match.group(2)
            if not index_text.isdigit():
                self._send_error_json(HTTPStatus.BAD_REQUEST, "invalid register index")
                return
            self._handle_write(module, int(index_text))
            return
        self._send_error_json(HTTPStatus.NOT_FOUND, "not found")

    def do_GET(self) -> None:  # noqa: N802 (stdlib handler API)
        try:
            self._handle_get()
        except (BrokenPipeError, ConnectionResetError):
            return
        except Exception as exc:  # noqa: BLE001 - keep the device UI alive
            self._send_error_json(HTTPStatus.INTERNAL_SERVER_ERROR, str(exc))

    def do_HEAD(self) -> None:  # noqa: N802 (stdlib handler API)
        self.do_GET()

    def do_POST(self) -> None:  # noqa: N802 (stdlib handler API)
        try:
            self._handle_post()
        except (BrokenPipeError, ConnectionResetError):
            return
        except Exception as exc:  # noqa: BLE001 - keep the device UI alive
            self._send_error_json(HTTPStatus.INTERNAL_SERVER_ERROR, str(exc))


def _parse_int(text: str) -> int:
    return int(text, 0)


def make_server(
    host: str,
    port: int,
    *,
    base_override: int | None = None,
    dt_root: str | os.PathLike[str] | None = None,
    count: int | None = None,
    simulate: bool = False,
    use_uio: bool = True,
    uio_device: str | os.PathLike[str] | None = None,
    static_dir: Path | None = None,
) -> tuple[ThreadingHTTPServer, WebServerState]:
    descriptors = discover_descriptors()
    if not descriptors:
        raise RuntimeError("no module descriptors found")

    modules: dict[str, ModuleState] = {}
    for descriptor, contract_dir in descriptors:
        name = str(descriptor.get("name") or contract_dir.name)
        module_dir = _resolve_module_source_dir(contract_dir, name)
        adapter = None
        bank = None
        base = 0
        source = ""
        dt_node: str | None = None
        error: str | None = None
        try:
            adapter = _load_module_adapter(descriptor, module_dir, name)
            effective_dt_root = (
                dt_root
                if dt_root is not None
                else getattr(adapter, "DEFAULT_DT_ROOT", "/proc/device-tree")
            )
            bank, info = adapter.make_register_bank(
                base_override=base_override,
                dt_root=effective_dt_root,
                count=count,
                simulate=simulate,
                use_uio=use_uio,
                uio_device=uio_device,
            )
            base = info.base
            if simulate:
                source = "simulated"
            else:
                dt_source = (
                    f"device-tree:{info.node_path}"
                    if info.node_path is not None
                    else "override"
                )
                source = f"{bank.backend_name} ({dt_source})"
            if info.node_path is not None:
                dt_node = str(info.node_path)
        except Exception as exc:  # noqa: BLE001 - keep other module pages alive
            error = str(exc)

        modules[name] = ModuleState(
            descriptor,
            module_dir,
            adapter=adapter,
            bank=bank,
            base=base,
            source=source,
            dt_node=dt_node,
            error=error,
        )

    env_target = os.environ.get("MPSOC_MODULE_NAME")
    if env_target in modules:
        default_name = env_target
    else:
        default_name = next(iter(modules), None)
    state = WebServerState(modules, default_name)

    handler = type(
        "BoundRegisterRequestHandler",
        (RegisterRequestHandler,),
        {
            "state": state,
            "static_dir": static_dir or STATIC_DIR,
        },
    )
    try:
        server = ThreadingHTTPServer((host, port), handler)
    except OSError:
        state.close()
        raise
    server.daemon_threads = True
    return server, state


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--host", default="0.0.0.0", help="bind address (default: 0.0.0.0)")
    parser.add_argument(
        "--port",
        type=int,
        default=int(os.environ.get("MPSOC_WEBSERVER_PORT", "8080")),
        help="TCP port (default: 8080 or $MPSOC_WEBSERVER_PORT)",
    )
    parser.add_argument(
        "--device-tree",
        default=os.environ.get("MPSOC_DT_ROOT"),
        help="device tree root (default: adapter DEFAULT_DT_ROOT)",
    )
    parser.add_argument(
        "--base",
        type=_parse_int,
        default=None,
        help="override AXI-Lite register base address (e.g. 0x80020000)",
    )
    parser.add_argument(
        "--count",
        type=int,
        default=None,
        help="number of 32-bit registers",
    )
    parser.add_argument(
        "--uio-dev",
        default=None,
        help="explicit UIO device path (e.g. /dev/uio0); default: find by name",
    )
    parser.add_argument(
        "--devmem",
        action="store_true",
        help="use /dev/mem instead of the UIO device (debug fallback)",
    )
    parser.add_argument(
        "--simulate",
        action="store_true",
        help="use an in-memory register block instead of hardware",
    )
    args = parser.parse_args(argv)

    try:
        server, state = make_server(
            args.host,
            args.port,
            base_override=args.base,
            dt_root=args.device_tree,
            count=args.count,
            simulate=args.simulate,
            use_uio=not args.devmem,
            uio_device=args.uio_dev,
        )
    except (RuntimeError, OSError, ValueError) as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1

    host, port = server.server_address[:2]
    available = 0
    for name, module in state.modules.items():
        if module.bank is None:
            print(f"ERROR: {name}: {module.error}", file=sys.stderr)
            continue
        available += 1
        fmt = getattr(
            module.adapter, "format_hex", lambda v: f"0x{v & 0xFFFFFFFF:08x}"
        )
        print(
            f"{name} page: http://{host}:{port}/modules/{quote(name, safe='')}/ "
            f"(base={fmt(module.base)}, count={module.bank.count}, "
            f"source={module.source})",
            flush=True,
        )
    if available == 0:
        server.server_close()
        state.close()
        print("ERROR: no modules could be initialized", file=sys.stderr)
        return 1
    print(
        f"MPSOC webserver on http://{host}:{port}/ "
        f"(modules: {', '.join(state.modules)})",
        flush=True,
    )
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nShutting down...", flush=True)
    finally:
        server.server_close()
        state.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
