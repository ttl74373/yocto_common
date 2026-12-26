import json
import os
import struct
import sys
import tempfile
import threading
import unittest
import urllib.error
import urllib.request
from pathlib import Path

WEBSERVER_DIR = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(WEBSERVER_DIR))
REPO_MPSOC_DIR = next(
    parent for parent in WEBSERVER_DIR.parents if (parent / "contracts").is_dir()
)
MODULE_PYTHON_DIR = (
    REPO_MPSOC_DIR / "ps" / "modules" / "my_module" / "sw" / "python"
)
sys.path.insert(0, str(MODULE_PYTHON_DIR))

from my_module import (  # noqa: E402
    DEFAULT_REG_COUNT,
    MAGIC,
    RegisterError,
    UioBackend,
    discover_register_block,
    find_uio_device,
    format_hex,
    make_register_bank,
    parse_register_value,
    selftest,
)
from mpsoc_webserver import make_server  # noqa: E402


def _write_prop(path: Path, data: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)


class MyModuleTests(unittest.TestCase):
    def test_parse_register_value(self):
        self.assertEqual(parse_register_value("0x1234abcd"), 0x1234ABCD)
        self.assertEqual(parse_register_value("42"), 42)
        self.assertEqual(parse_register_value(0xFFFFFFFF), 0xFFFFFFFF)
        with self.assertRaises(ValueError):
            parse_register_value("nope")
        with self.assertRaises(ValueError):
            parse_register_value("0x100000000")
        with self.assertRaises(ValueError):
            parse_register_value(True)

    def test_discover_register_block_from_device_tree(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            bus = root / "pl-bus"
            node = bus / "my_module@80020000"
            _write_prop(bus / "#address-cells", struct.pack(">I", 2))
            _write_prop(bus / "#size-cells", struct.pack(">I", 2))
            _write_prop(node / "compatible", b"xlnx,my-module-1.0\x00")
            _write_prop(
                node / "reg",
                struct.pack(">IIII", 0, 0x80020000, 0, 0x10000),
            )
            _write_prop(node / "xlnx,num-regs", struct.pack(">I", 6))

            info = discover_register_block(root)
            self.assertEqual(info.base, 0x80020000)
            self.assertEqual(info.size, 0x10000)
            self.assertEqual(info.count, 6)
            self.assertEqual(info.node_path, node)
            self.assertIn("xlnx,my-module-1.0", info.compatible)

    def test_discover_register_block_supports_legacy_node(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            bus = root / "pl-bus"
            node = bus / "mpsoc_axi_regs@80020000"
            _write_prop(bus / "#address-cells", struct.pack(">I", 1))
            _write_prop(bus / "#size-cells", struct.pack(">I", 1))
            _write_prop(node / "compatible", b"xlnx,mpsoc-axi-regs-1.0\x00")
            _write_prop(node / "reg", struct.pack(">II", 0x80020000, 0x10000))

            info = discover_register_block(root)
            self.assertEqual(info.base, 0x80020000)
            self.assertEqual(info.count, DEFAULT_REG_COUNT)

    def test_discover_register_block_fails_without_node(self):
        with tempfile.TemporaryDirectory() as tmp:
            with self.assertRaises(RegisterError):
                discover_register_block(tmp)

    def test_simulated_selftest(self):
        bank, _info = make_register_bank(simulate=True)
        failures = selftest(bank)
        self.assertEqual(failures, [])
        self.assertEqual(bank.read(0), MAGIC)
        self.assertEqual(format_hex(MAGIC), "0x4d50534f")

    def test_simulated_register_0_read_only(self):
        bank, _info = make_register_bank(simulate=True)
        with self.assertRaises(RegisterError):
            bank.write(0, 0x12345678)

    def test_find_uio_device(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            sysfs = root / "sys" / "uio"
            dev = root / "dev"
            dev.mkdir()
            uio = sysfs / "uio0"
            _write_prop(uio / "name", b"my_module\n")
            _write_prop(uio / "maps" / "map0" / "size", b"0x10000\n")
            (dev / "uio0").write_bytes(b"")

            found = find_uio_device(sysfs, dev)
            self.assertIsNotNone(found)
            self.assertEqual(found.name, "my_module")
            self.assertEqual(found.path, dev / "uio0")
            self.assertEqual(found.map_size, 0x10000)

    def test_generic_adapter_without_python_file(self):
        import mpsoc_module

        descriptor = json.loads(
            (REPO_MPSOC_DIR / "contracts" / "my_module" / "module.json").read_text()
        )
        adapter = mpsoc_module.build_module_adapter(descriptor)
        self.assertEqual(adapter.MODULE_NAME, "my_module")
        self.assertEqual(adapter.DEFAULT_REG_COUNT, DEFAULT_REG_COUNT)
        bank, info = adapter.make_register_bank(simulate=True)
        try:
            self.assertEqual(info.count, DEFAULT_REG_COUNT)
            self.assertEqual(adapter.selftest(bank), [])
        finally:
            bank.close()

    def test_uio_backend_mmap(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "uio0"
            path.write_bytes(b"\x00" * 8192)
            backend = UioBackend(path, 0x1000)
            try:
                backend.write(1, 0x12345678)
                self.assertEqual(backend.read(1), 0x12345678)
            finally:
                backend.close()


class WebserverTests(unittest.TestCase):
    def setUp(self):
        self.server, self.state = make_server("127.0.0.1", 0, simulate=True)
        self.port = self.server.server_address[1]
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()
        self.thread.join(timeout=5)
        self.state.bank.close()

    def _request(self, path, *, method="GET", body=None):
        data = None
        headers = {}
        if body is not None:
            data = json.dumps(body).encode()
            headers["Content-Type"] = "application/json"
        request = urllib.request.Request(
            f"http://127.0.0.1:{self.port}{path}",
            data=data,
            headers=headers,
            method=method,
        )
        try:
            with urllib.request.urlopen(request, timeout=5) as response:
                return response.status, response.headers, response.read()
        except urllib.error.HTTPError as exc:
            return exc.code, exc.headers, exc.read()

    def test_serves_gui_assets(self):
        status, headers, body = self._request("/")
        self.assertEqual(status, 200)
        self.assertIn("text/html", headers["Content-Type"])
        self.assertIn(b"my_module", body)
        self.assertIn(b"Counter register", body)

        status, headers, _body = self._request("/static/app.js")
        self.assertEqual(status, 200)
        self.assertIn("javascript", headers["Content-Type"])

        status, _headers, body = self._request("/static/style.css")
        self.assertEqual(status, 200)
        self.assertIn(b"--accent", body)

    def test_info_and_register_listing(self):
        status, _headers, body = self._request("/api/info")
        self.assertEqual(status, 200)
        info = json.loads(body)
        self.assertTrue(info["ok"])
        self.assertEqual(info["base_hex"], "0x80020000")
        self.assertEqual(info["count"], DEFAULT_REG_COUNT)
        self.assertTrue(info["magic_ok"])

        status, _headers, body = self._request("/api/registers")
        self.assertEqual(status, 200)
        payload = json.loads(body)
        self.assertEqual(len(payload["registers"]), DEFAULT_REG_COUNT)
        self.assertFalse(payload["registers"][0]["writable"])
        self.assertTrue(payload["registers"][1]["writable"])
        self.assertEqual(payload["registers"][0]["value_hex"], "0x4d50534f")
        counter = payload["registers"][8]
        self.assertEqual(counter["name"], "COUNTER")
        self.assertEqual(counter["kind"], "counter")
        self.assertTrue(counter["writable"])
        self.assertEqual(info["counter_index"], 8)

    def test_counter_load_and_increment(self):
        status, _headers, body = self._request(
            "/api/registers/8", method="POST", body={"value": "0x1000"}
        )
        self.assertEqual(status, 200)
        payload = json.loads(body)
        self.assertTrue(payload["ok"])
        self.assertEqual(payload["loaded_hex"], "0x00001000")
        first = payload["register"]["value"]

        status, _headers, body = self._request("/api/registers")
        second = json.loads(body)["registers"][8]["value"]
        self.assertGreater(second, first)

    def test_write_and_readback_register(self):
        status, _headers, body = self._request(
            "/api/registers/3", method="POST", body={"value": "0x1234abcd"}
        )
        self.assertEqual(status, 200)
        payload = json.loads(body)
        self.assertTrue(payload["ok"])
        self.assertEqual(payload["register"]["value_hex"], "0x1234abcd")

        status, _headers, body = self._request("/api/registers")
        regs = json.loads(body)["registers"]
        self.assertEqual(regs[3]["value_hex"], "0x1234abcd")

    def test_rejects_readonly_and_bad_input(self):
        status, _headers, body = self._request(
            "/api/registers/0", method="POST", body={"value": 1}
        )
        self.assertEqual(status, 400)
        self.assertFalse(json.loads(body)["ok"])

        status, _headers, body = self._request(
            "/api/registers/1", method="POST", body={"value": "not-a-number"}
        )
        self.assertEqual(status, 400)
        self.assertFalse(json.loads(body)["ok"])

        status, _headers, _body = self._request(
            "/api/registers/9", method="POST", body={"value": 1}
        )
        self.assertEqual(status, 400)

    def test_blocks_static_path_traversal(self):
        status, _headers, _body = self._request("/static/../mpsoc_webserver.py")
        self.assertEqual(status, 404)

    def test_module_list_and_per_module_page(self):
        status, headers, body = self._request("/modules/")
        self.assertEqual(status, 200)
        self.assertIn("text/html", headers["Content-Type"])
        self.assertIn(b"Modules", body)

        status, _headers, body = self._request("/api/modules")
        self.assertEqual(status, 200)
        payload = json.loads(body)
        self.assertTrue(payload["ok"])
        self.assertEqual(payload["default"], "my_module")
        modules = {item["name"]: item for item in payload["modules"]}
        self.assertIn("my_module", modules)
        module = modules["my_module"]
        self.assertTrue(module["available"])
        self.assertEqual(module["url"], "/modules/my_module/")
        self.assertEqual(module["ui"]["title"], "my_module Registers")
        page_ids = [page["id"] for page in module["ui"]["pages"]]
        self.assertIn("counter", page_ids)

        status, headers, body = self._request("/modules/my_module/")
        self.assertEqual(status, 200)
        self.assertIn("text/html", headers["Content-Type"])
        self.assertIn(b"my_module Registers", body)
        self.assertIn(b"Counter register", body)
        self.assertIn(b'data-page-target="counter"', body)
        self.assertIn(b"/modules/my_module/ui/app.js", body)
        self.assertIn(b"/modules/my_module/ui/style.css", body)

        for asset in (
            "/modules/my_module/ui/app.js",
            "/modules/my_module/ui/style.css",
            "/modules/my_module/ui/pages/counter.html",
        ):
            status, _headers, _body = self._request(asset)
            self.assertEqual(status, 200, asset)

        status, _headers, _body = self._request("/modules/unknown/")
        self.assertEqual(status, 404)

        for bad in (
            "/modules/my_module/ui/../module.json",
            "/modules/my_module/ui/%2e%2e/module.json",
            "/modules/my_module/ui/%2e%2e%2fmodule.json",
        ):
            status, _headers, _body = self._request(bad)
            self.assertEqual(status, 404, bad)

    def test_module_scoped_api(self):
        status, _headers, body = self._request("/api/modules/my_module/info")
        self.assertEqual(status, 200)
        info = json.loads(body)
        self.assertTrue(info["ok"])
        self.assertEqual(info["module"], "my_module")
        self.assertEqual(info["ui"]["title"], "my_module Registers")

        status, _headers, body = self._request("/api/modules/my_module/registers")
        self.assertEqual(status, 200)
        payload = json.loads(body)
        self.assertEqual(len(payload["registers"]), DEFAULT_REG_COUNT)

        status, _headers, body = self._request(
            "/api/modules/my_module/registers/3",
            method="POST",
            body={"value": "0xabcdef01"},
        )
        self.assertEqual(status, 200)
        self.assertEqual(json.loads(body)["register"]["value_hex"], "0xabcdef01")

        status, _headers, _body = self._request(
            "/api/modules/my_module/registers/0",
            method="POST",
            body={"value": 1},
        )
        self.assertEqual(status, 400)

        status, _headers, _body = self._request(
            "/api/modules/unknown/info"
        )
        self.assertEqual(status, 404)


if __name__ == "__main__":
    unittest.main()
