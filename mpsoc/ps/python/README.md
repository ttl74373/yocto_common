# PS Python (webserver and module registry)

Source-level notes for the shared register webserver. For the architecture,
front-end/back-end flow, device-tree/UIO access, and Yocto enablement, see
[`doc/webserver.md`](../../../doc/webserver.md).

```text
mpsoc/ps/python/
  mpsoc_webserver.py   HTTP server, JSON API, static file serving
  module_registry.py   discovers module.json descriptors and selects a module
  static/              browser GUI (index.html, app.js, style.css)
  tests/               host-side tests
```

- `mpsoc_webserver.py` starts a `ThreadingHTTPServer`, loads the selected
  module descriptor via `module_registry.py`, imports the module adapter
  (for example `my_module`), and serves `/`, `/static/...`, `/api/info`,
  `/api/registers`, and `POST /api/registers/<index>`. It is installed as
  `/usr/bin/mpsoc-webserver` by the `meta-mpsoc` recipe.
- `module_registry.py` searches `MPSOC_MODULE_DESCRIPTOR_DIRS`,
  `/usr/share/mpsoc/modules`, and the repo `mpsoc/modules` for `*/module.json`,
  then returns the descriptor selected by `MPSOC_MODULE_NAME` or the first one.
- `static/` is the browser GUI: `index.html` layout, `app.js` API calls and
  DOM updates, `style.css` styling.
- Module-specific register access lives in the module's `sw/python/` tree (for
  example `mpsoc/modules/my_module/sw/python/my_module.py`), which reads
  `module.json` and implements the UIO/`/dev/mem`/simulated backends.

Host-side testing without hardware:

```bash
PYTHONPATH=mpsoc/modules/my_module/sw/python \
  python3 mpsoc/ps/python/mpsoc_webserver.py --simulate --host 127.0.0.1 --port 8080
python3 mpsoc/modules/my_module/sw/tests/test_my_module.py --simulate
```
