#!/usr/bin/env python3
"""Small web server + GUI for the my_module AXI-Lite registers."""

from __future__ import annotations

import argparse
import json
import mimetypes
import os
import posixpath
import sys
import threading
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any
from urllib.parse import unquote, urlsplit

import importlib

from module_registry import select_module_descriptor

_MODULE_DESCRIPTOR = select_module_descriptor()
MODULE_NAME = _MODULE_DESCRIPTOR["name"]
_module_adapter = importlib.import_module(MODULE_NAME)
COUNTER_INDEX = _module_adapter.COUNTER_INDEX
DEFAULT_DT_ROOT = _module_adapter.DEFAULT_DT_ROOT
DEFAULT_REG_COUNT = _module_adapter.DEFAULT_REG_COUNT
MAGIC = _module_adapter.MAGIC
RegisterBank = _module_adapter.RegisterBank
RegisterError = _module_adapter.RegisterError
format_hex = _module_adapter.format_hex
make_register_bank = _module_adapter.make_register_bank
parse_register_value = _module_adapter.parse_register_value
register_kind = _module_adapter.register_kind
register_name = _module_adapter.register_name

STATIC_DIR = Path(__file__).resolve().with_name("static")
MAX_BODY_BYTES = 64 * 1024


class WebServerState:
    def __init__(
        self,
        bank: RegisterBank,
        base: int,
        *,
        source: str,
        dt_node: str | None,
    ):
        self.bank = bank
        self.base = base
        self.source = source
        self.dt_node = dt_node
        self.lock = threading.Lock()

    def register_json(self, index: int, value: int) -> dict[str, Any]:
        writable = index != 0
        return {
            "index": index,
            "offset": index * 4,
            "address": self.base + index * 4,
            "address_hex": format_hex(self.base + index * 4),
            "name": register_name(index),
            "kind": register_kind(index),
            "writable": writable,
            "value": value,
            "value_hex": format_hex(value),
        }

    def info_json(self) -> dict[str, Any]:
        magic = self.bank.read(0)
        return {
            "module": MODULE_NAME,
            "base": self.base,
            "base_hex": format_hex(self.base),
            "count": self.bank.count,
            "counter_index": COUNTER_INDEX,
            "magic": MAGIC,
            "magic_hex": format_hex(MAGIC),
            "magic_read": magic,
            "magic_read_hex": format_hex(magic),
            "magic_ok": magic == MAGIC,
            "source": self.source,
            "dt_node": self.dt_node,
        }

    def registers_json(self) -> dict[str, Any]:
        regs = [
            self.register_json(index, value)
            for index, value, _writable in self.bank.read_all()
        ]
        info = self.info_json()
        info["registers"] = regs
        return info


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
        relative_path = unquote(relative_path).lstrip("/")
        normalized = posixpath.normpath(relative_path)
        if normalized in (".", "") or normalized.startswith("../") or normalized == "..":
            self._send_error_json(HTTPStatus.NOT_FOUND, "not found")
            return
        target = (self.static_dir / normalized).resolve()
        try:
            target.relative_to(self.static_dir.resolve())
        except ValueError:
            self._send_error_json(HTTPStatus.NOT_FOUND, "not found")
            return
        if not target.is_file():
            self._send_error_json(HTTPStatus.NOT_FOUND, "not found")
            return
        content_type = mimetypes.guess_type(str(target))[0] or "application/octet-stream"
        if content_type.startswith("text/") or content_type in (
            "application/javascript",
            "application/json",
        ):
            content_type += "; charset=utf-8"
        self._send_bytes(HTTPStatus.OK, target.read_bytes(), content_type)

    def _handle_get(self) -> None:
        path = urlsplit(self.path).path
        if path in ("/", "/index.html"):
            self._serve_static("index.html")
            return
        if path.startswith("/static/"):
            self._serve_static(path[len("/static/"):])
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

    def _handle_write(self, index: int) -> None:
        try:
            body = self._read_json_body()
            if "value" not in body:
                raise ValueError("missing 'value' field")
            value = parse_register_value(body["value"])
        except ValueError as exc:
            self._send_error_json(HTTPStatus.BAD_REQUEST, str(exc))
            return

        if index == 0:
            self._send_error_json(HTTPStatus.BAD_REQUEST, "register 0 is read-only")
            return
        if not 0 <= index < self.state.bank.count:
            self._send_error_json(
                HTTPStatus.BAD_REQUEST,
                f"register index {index} out of range (0..{self.state.bank.count - 1})",
            )
            return

        try:
            with self.state.lock:
                readback = self.state.bank.write(index, value)
        except (RegisterError, OSError) as exc:
            self._send_error_json(HTTPStatus.INTERNAL_SERVER_ERROR, str(exc))
            return

        payload = self.state.register_json(index, readback)
        if index == COUNTER_INDEX:
            self._send_json(
                HTTPStatus.OK,
                {
                    "ok": True,
                    "loaded": value,
                    "loaded_hex": format_hex(value),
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
                        f"readback mismatch: wrote {format_hex(value)}, "
                        f"read {format_hex(readback)}"
                    ),
                    "requested": value,
                    "requested_hex": format_hex(value),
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
        if not path.startswith(prefix):
            self._send_error_json(HTTPStatus.NOT_FOUND, "not found")
            return
        index_text = path[len(prefix):].rstrip("/")
        if not index_text.isdigit():
            self._send_error_json(HTTPStatus.BAD_REQUEST, "invalid register index")
            return
        self._handle_write(int(index_text))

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
    return int(parse_register_value(text))


def make_server(
    host: str,
    port: int,
    *,
    base_override: int | None = None,
    dt_root: str | os.PathLike[str] = DEFAULT_DT_ROOT,
    count: int | None = None,
    simulate: bool = False,
    use_uio: bool = True,
    uio_device: str | os.PathLike[str] | None = None,
    static_dir: Path | None = None,
) -> tuple[ThreadingHTTPServer, WebServerState]:
    bank, info = make_register_bank(
        base_override=base_override,
        dt_root=dt_root,
        count=count,
        simulate=simulate,
        use_uio=use_uio,
        uio_device=uio_device,
    )
    if simulate:
        source = "simulated"
    else:
        dt_source = (
            f"device-tree:{info.node_path}" if info.node_path is not None else "override"
        )
        source = f"{bank.backend_name} ({dt_source})"
    state = WebServerState(
        bank,
        info.base,
        source=source,
        dt_node=str(info.node_path) if info.node_path else None,
    )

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
        bank.close()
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
        default=os.environ.get("MPSOC_DT_ROOT", DEFAULT_DT_ROOT),
        help=f"device tree root (default: {DEFAULT_DT_ROOT})",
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
        help=f"number of 32-bit registers (default: {DEFAULT_REG_COUNT})",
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
    except (RegisterError, OSError, ValueError) as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1

    host, port = server.server_address[:2]
    print(
        f"{MODULE_NAME} webserver on http://{host}:{port}/ "
        f"(base={format_hex(state.base)}, count={state.bank.count}, "
        f"source={state.source})",
        flush=True,
    )
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nShutting down...", flush=True)
    finally:
        server.server_close()
        with state.lock:
            state.bank.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
