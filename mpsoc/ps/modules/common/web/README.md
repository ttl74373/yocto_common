# Common module web UI notes

The shared webserver shell lives in `ps/modules/webserver/`. Module-specific
pages/sections remain module-owned under `ps/modules/<name>/sw/web/` and are
declared in `contracts/<name>/module.json` `ui` metadata:

```json
"ui": {
  "title": "my_module Registers",
  "styles": ["style.css"],
  "scripts": ["app.js"],
  "pages": [
    {"id": "counter", "title": "Counter", "fragment": "pages/counter.html"}
  ]
}
```

Module scripts use the shared `window.MpsocUI.register({init, onRefresh,
onWrite})` API and the generic register API (`/api/modules/<name>/...`). No
copy/paste is needed for the module list, navigation, register table, or
connection status; those are provided by the webserver.
